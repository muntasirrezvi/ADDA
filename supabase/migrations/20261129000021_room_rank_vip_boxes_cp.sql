-- Room ranking, VIP levels from purchases, room game boxes, lucky-bag events, CP/friend relationships,
-- gift categories (Gifts / Lucky / Friend / CP / VIP) and lucky gifts.

-- =====================================================================  settings
insert into public.app_settings(key, value) values
  ('vip_levels', '[5000000, 15000000, 30000000, 60000000, 100000000, 200000000, 400000000, 800000000, 1500000000, 3000000000]'),
  ('room_box_levels', '[2000000, 5000000, 10000000, 20000000, 50000000]'),
  ('room_box_pct', '[0.005, 0.01, 0.015, 0.02, 0.03]'),
  ('lucky_gift_table', '[[1, 0.06], [2, 0.04], [5, 0.02], [10, 0.01], [50, 0.004], [100, 0.001], [500, 0.0002]]'),
  ('event_bag_min', '100000'),
  ('vip_days', '[[1000000, 3], [5000000, 5], [15000000, 7], [50000000, 15], [150000000, 30]]')
on conflict (key) do nothing;

create or replace function public.setting_json(k text, fallback jsonb) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select value from app_settings where key = k), fallback)
$$;

-- =====================================================================  VIP (from bought coins)
alter table public.profiles add column if not exists vip_coins bigint not null default 0;
alter table public.profiles add column if not exists vip_level int not null default 0;

create or replace function public.vip_for(p_coins bigint) returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from jsonb_array_elements_text(setting_json('vip_levels', '[]')) t where p_coins >= t::bigint
$$;

create or replace function public._vip_days(p_coins bigint) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(max((t->>1)::int), 0) from jsonb_array_elements(setting_json('vip_days', '[]')) t where p_coins >= (t->>0)::bigint
$$;

create or replace function public.is_premium(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select vip_until > now() from profiles where id = p), false)
$$;

-- =====================================================================  profile visitors (premium to see who)
create table if not exists public.profile_visits (
  owner_id uuid not null references public.profiles(id) on delete cascade,
  viewer_id uuid not null references public.profiles(id) on delete cascade,
  last_at timestamptz not null default now(),
  visits int not null default 1,
  primary key (owner_id, viewer_id)
);
create index if not exists profile_visits_owner_idx on public.profile_visits(owner_id, last_at desc);
alter table public.profile_visits enable row level security;
revoke all on public.profile_visits from anon, authenticated;

create or replace function public.record_visit(p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or p_user = auth.uid() then return; end if;
  insert into profile_visits(owner_id, viewer_id) values (p_user, auth.uid())
  on conflict (owner_id, viewer_id) do update set last_at = now(), visits = profile_visits.visits + 1
   where profile_visits.last_at < now() - interval '10 minutes';
end $$;

-- everyone sees how many people visited; only premium members see who
create or replace function public.my_visitors()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare prem boolean := is_premium(auth.uid());
begin
  return jsonb_build_object(
    'premium', prem,
    'vip_until', (select vip_until from profiles where id = auth.uid()),
    'total', (select count(*) from profile_visits where owner_id = auth.uid()),
    'today', (select count(*) from profile_visits where owner_id = auth.uid() and last_at > now() - interval '24 hours'),
    'list', coalesce((select jsonb_agg(case when prem then jsonb_build_object('user_id', p.id, 'username', p.username, 'avatar_url', p.avatar_url,
                   'avatar_preset', p.avatar_preset, 'public_id', p.public_id, 'wealth_level', p.wealth_level, 'vip_level', p.vip_level,
                   'last_at', v.last_at, 'visits', v.visits)
               else jsonb_build_object('last_at', v.last_at, 'avatar_preset', p.avatar_preset) end order by v.last_at desc)
        from (select * from profile_visits where owner_id = auth.uid() order by last_at desc limit 100) v join profiles p on p.id = v.viewer_id), '[]'::jsonb));
end $$;

-- =====================================================================  room contribution (gifts + games, per day)
create table if not exists public.room_contrib (
  room_id bigint not null references public.rooms(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  gifts bigint not null default 0,
  games bigint not null default 0,
  primary key (room_id, day, user_id)
);
create index if not exists room_contrib_user_idx on public.room_contrib(user_id, day);
alter table public.room_contrib enable row level security;
revoke all on public.room_contrib from anon, authenticated;

create or replace function public._my_room(p_user uuid) returns bigint
language sql stable security definer set search_path = public as $$
  select room_id from room_presence where user_id = p_user and left_at is null and last_ping > now() - interval '3 minutes'
   order by last_ping desc limit 1
$$;

-- every wallet movement passes through transactions: count room spend and purchases here
create or replace function public._tx_hooks() returns trigger
language plpgsql security definer set search_path = public as $$
declare rid bigint; amt bigint := -new.coins; lvl int; days int;
begin
  if new.kind in ('gift_sent', 'game_bet', 'party_stake') and amt > 0 then
    rid := nullif(new.meta->>'room', '')::bigint;
    if rid is null and new.kind <> 'gift_sent' then rid := _my_room(new.user_id); end if;
    if rid is not null and exists (select 1 from rooms where id = rid) then
      insert into room_contrib(room_id, user_id, day, gifts, games)
      values (rid, new.user_id, _game_day(), case when new.kind = 'gift_sent' then amt else 0 end, case when new.kind = 'gift_sent' then 0 else amt end)
      on conflict (room_id, day, user_id) do update
        set gifts = room_contrib.gifts + excluded.gifts, games = room_contrib.games + excluded.games;
    end if;
  elsif new.coins > 0 and (new.kind in ('topup', 'agent_buy') or new.kind = 'store_transfer') then
    -- buying coins: VIP level grows with everything bought; premium days depend on this purchase and the buyer's level
    update profiles set vip_coins = vip_coins + new.coins, vip_level = vip_for(vip_coins + new.coins) where id = new.user_id
      returning vip_level into lvl;
    days := _vip_days(new.coins);
    if days > 0 then
      days := days + floor(coalesce(lvl, 0) / 2.0)::int;
      update profiles set vip_until = greatest(coalesce(vip_until, now()), now()) + make_interval(days => days) where id = new.user_id;
      perform _notify(new.user_id, 'VIP ' || greatest(lvl, 1) || ' premium active 👑',
        'You got ' || days || ' days of premium: see who visited your profile, VIP gifts and your VIP badge.', jsonb_build_object('type', 'vip'));
    end if;
  end if;
  return new;
end $$;

do $$ begin
  create trigger transactions_hooks after insert on public.transactions for each row execute function public._tx_hooks();
exception when duplicate_object then null; end $$;

-- back-fill VIP from what people already bought
update public.profiles p set vip_coins = x.c, vip_level = public.vip_for(x.c::bigint)
  from (select user_id, sum(coins) c from public.transactions
         where coins > 0 and (kind in ('topup', 'agent_buy') or kind = 'store_transfer')
         group by user_id) x
 where p.id = x.user_id;

-- top spenders of a room: today, last 7 days or all time
create or replace function public.room_top(p_room bigint, p_period text default 'day')
returns jsonb language sql stable security definer set search_path = public as $$
  with s as (
    select user_id, sum(gifts) gifts, sum(games) games, sum(gifts + games) total
      from room_contrib
     where room_id = p_room
       and (p_period = 'all' or day >= _game_day() - case when p_period = 'week' then 6 else 0 end)
     group by user_id
  )
  select jsonb_build_object(
    'total', coalesce((select sum(total) from s), 0),
    'games', coalesce((select sum(games) from s), 0),
    'gifts', coalesce((select sum(gifts) from s), 0),
    'list', coalesce((select jsonb_agg(jsonb_build_object('user_id', s.user_id, 'gifts', s.gifts, 'games', s.games, 'total', s.total,
                 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'public_id', p.public_id,
                 'wealth_level', p.wealth_level, 'vip_level', p.vip_level) order by s.total desc)
       from (select * from s order by total desc limit 50) s join profiles p on p.id = s.user_id), '[]'::jsonb))
$$;

-- =====================================================================  room game boxes (5 per day)
create table if not exists public.room_box_claims (
  room_id bigint not null references public.rooms(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  level int not null,
  reward bigint not null,
  created_at timestamptz not null default now(),
  primary key (room_id, day, level, user_id)
);
alter table public.room_box_claims enable row level security;
revoke all on public.room_box_claims from anon, authenticated;

create or replace function public.room_boxes(p_room bigint)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare lv jsonb := setting_json('room_box_levels', '[]'); pc jsonb := setting_json('room_box_pct', '[]');
        tot bigint; mine bigint; out jsonb := '[]'; i int;
begin
  select coalesce(sum(games), 0) into tot from room_contrib where room_id = p_room and day = _game_day();
  select coalesce(sum(games), 0) into mine from room_contrib where room_id = p_room and day = _game_day() and user_id = auth.uid();
  for i in 0 .. jsonb_array_length(lv) - 1 loop
    out := out || jsonb_build_array(jsonb_build_object(
      'level', i + 1,
      'need', (lv->>i)::bigint,
      'open', tot >= (lv->>i)::bigint,
      'pct', (pc->>i)::numeric,
      'claimed', (select reward from room_box_claims where room_id = p_room and day = _game_day() and level = i + 1 and user_id = auth.uid())));
  end loop;
  return jsonb_build_object('total', tot, 'mine', mine, 'boxes', out);
end $$;

create or replace function public.room_box_claim(p_room bigint, p_level int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); lv jsonb := setting_json('room_box_levels', '[]'); pc jsonb := setting_json('room_box_pct', '[]');
        tot bigint; mine bigint; base numeric; amt bigint; w wallets;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if p_level < 1 or p_level > jsonb_array_length(lv) then raise exception 'no such box'; end if;
  perform pg_advisory_xact_lock(hashtext('roombox' || p_room || me));
  select coalesce(sum(games), 0) into tot from room_contrib where room_id = p_room and day = _game_day();
  if tot < (lv->>(p_level - 1))::bigint then raise exception 'This box opens when the room has played % coins today', (lv->>(p_level - 1))::bigint; end if;
  select coalesce(sum(games), 0) into mine from room_contrib where room_id = p_room and day = _game_day() and user_id = me;
  if mine <= 0 then raise exception 'Play a game in this room today to get a share of the box'; end if;
  if exists (select 1 from room_box_claims where room_id = p_room and day = _game_day() and level = p_level and user_id = me) then
    raise exception 'You already opened this box today';
  end if;
  base := mine * coalesce((pc->>(p_level - 1))::numeric, 0.01);
  amt := greatest(100, floor(base * (0.5 + _rand())))::bigint;
  insert into room_box_claims(room_id, user_id, day, level, reward) values (p_room, me, _game_day(), p_level, amt);
  w := _wallet_add(me, amt, 0, 'room_box', p_room::text, jsonb_build_object('level', p_level));
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'opened room box ' || p_level || ' and won ' || amt || ' coins 🎁');
  return jsonb_build_object('amount', amt, 'coins', w.coins);
end $$;

-- =====================================================================  lucky-bag events (shown on the home screen)
create or replace function public.event_bag_create(p_room bigint, p_total bigint, p_count int, p_minutes int default 30, p_title text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); w wallets; g room_games; minb bigint := setting_num('event_bag_min', 100000);
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _room_member(p_room, me) then raise exception 'join the room first'; end if;
  if p_count < 1 or p_count > 500 then raise exception 'share it between 1 and 500 people'; end if;
  if p_total < greatest(minb, p_count * 100) then raise exception 'an event needs at least % coins', greatest(minb, p_count * 100); end if;
  if p_minutes not in (10, 30, 60, 180) then raise exception 'pick 10, 30, 60 or 180 minutes'; end if;
  select * into w from wallets where user_id = me for update;
  if w.coins < p_total then raise exception 'insufficient coins'; end if;
  perform _wallet_add(me, -p_total, 0, 'luckybag_send', p_room::text, jsonb_build_object('event', true));
  insert into room_games(room_id, kind, host_id, players, max_players, stake, status, state, ends_at)
    values (p_room, 'luckybag', me, '{}', p_count, 0, 'playing',
            jsonb_build_object('total', p_total, 'count', p_count, 'left', p_total, 'left_count', p_count, 'event', true,
                               'title', coalesce(nullif(trim(p_title), ''), 'Lucky Bag')),
            now() + make_interval(mins => p_minutes))
    returning * into g;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'started a ' || p_total || ' coins Lucky Bag event 🧧 everyone who joins can grab!');
  return to_jsonb(g);
end $$;

-- live bags everywhere (for the home screen and the banner strip in rooms)
create or replace function public.live_bags()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x->>'created_at' desc), '[]'::jsonb) from (
    select jsonb_build_object('id', g.id, 'room_id', g.room_id, 'room_name', r.name, 'total', (g.state->>'total')::bigint,
             'left_count', (g.state->>'left_count')::int, 'count', (g.state->>'count')::int, 'event', coalesce((g.state->>'event')::boolean, false),
             'title', coalesce(g.state->>'title', 'Lucky Bag'), 'ends_at', g.ends_at, 'created_at', g.created_at,
             'host', p.username, 'host_avatar', p.avatar_url, 'host_preset', p.avatar_preset,
             'grabbed', exists (select 1 from luckybag_grabs lg where lg.game_id = g.id and lg.user_id = auth.uid())) x
      from room_games g join rooms r on r.id = g.room_id join profiles p on p.id = g.host_id
     where g.kind = 'luckybag' and g.status = 'playing' and g.ends_at > now() and (g.state->>'left_count')::int > 0
       and r.status = 'open'
     order by g.id desc limit 20) t
$$;

-- =====================================================================  CP / friend relationships
create table if not exists public.relationships (
  id bigint generated always as identity primary key,
  from_id uuid not null references public.profiles(id) on delete cascade,
  to_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('cp', 'friend')),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'ended')),
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  check (from_id <> to_id)
);
create unique index if not exists relationships_live on public.relationships(least(from_id, to_id), greatest(from_id, to_id), kind)
  where status in ('pending', 'accepted');
alter table public.relationships enable row level security;
do $$ begin
  create policy relationships_read on public.relationships for select to authenticated using (true);
exception when duplicate_object then null; end $$;
revoke all on public.relationships from anon, authenticated;
grant select on public.relationships to authenticated;

create or replace function public._related(a uuid, b uuid, p_kind text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from relationships where status = 'accepted'
     and ((from_id = a and to_id = b) or (from_id = b and to_id = a))
     and (kind = p_kind or (p_kind = 'friend' and kind = 'cp')))
$$;

create or replace function public.rel_request(p_user uuid, p_kind text)
returns bigint language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); rid bigint; nm text;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if p_kind not in ('cp', 'friend') then raise exception 'bad relationship'; end if;
  if p_user = me then raise exception 'pick someone else'; end if;
  if exists (select 1 from blocks where (blocker_id = p_user and blocked_id = me) or (blocker_id = me and blocked_id = p_user)) then
    raise exception 'this person is unavailable';
  end if;
  if exists (select 1 from relationships where kind = p_kind and status in ('pending', 'accepted')
              and least(from_id, to_id) = least(me, p_user) and greatest(from_id, to_id) = greatest(me, p_user)) then
    raise exception 'You already have a request or a % with this person', case when p_kind = 'cp' then 'CP' else 'friendship' end;
  end if;
  if p_kind = 'cp' and exists (select 1 from relationships where kind = 'cp' and status = 'accepted' and me in (from_id, to_id)) then
    raise exception 'You already have a CP. End it first to choose someone new.';
  end if;
  if p_kind = 'cp' and exists (select 1 from relationships where kind = 'cp' and status = 'accepted' and p_user in (from_id, to_id)) then
    raise exception 'This person already has a CP';
  end if;
  if p_kind = 'friend' and (select count(*) from relationships where kind = 'friend' and status = 'accepted' and me in (from_id, to_id)) >= 50 then
    raise exception 'You can have up to 50 close friends';
  end if;
  insert into relationships(from_id, to_id, kind) values (me, p_user, p_kind) returning id into rid;
  select username into nm from profiles where id = me;
  perform _notify(p_user, case when p_kind = 'cp' then 'CP request 💞' else 'Friend request 🤝' end,
    nm || case when p_kind = 'cp' then ' wants to be your CP (couple)' else ' wants to be your close friend' end,
    jsonb_build_object('type', 'relationship', 'request', rid, 'kind', p_kind, 'user', me));
  return rid;
end $$;

create or replace function public.rel_answer(p_id bigint, p_accept boolean)
returns void language plpgsql security definer set search_path = public as $$
declare r relationships; nm text;
begin
  select * into r from relationships where id = p_id for update;
  if not found or r.to_id <> auth.uid() then raise exception 'request not found'; end if;
  if r.status <> 'pending' then raise exception 'This request was already answered'; end if;
  if p_accept and r.kind = 'cp' and exists (select 1 from relationships where kind = 'cp' and status = 'accepted'
                                            and (r.from_id in (from_id, to_id) or r.to_id in (from_id, to_id))) then
    raise exception 'One of you already has a CP';
  end if;
  update relationships set status = case when p_accept then 'accepted' else 'declined' end,
         accepted_at = case when p_accept then now() end where id = p_id;
  select username into nm from profiles where id = r.to_id;
  perform _notify(r.from_id, case when p_accept then 'Request accepted' else 'Request declined' end,
    nm || case when p_accept then case when r.kind = 'cp' then ' is now your CP 💞' else ' is now your close friend 🤝' end
               else ' declined your request' end,
    jsonb_build_object('type', 'relationship', 'user', r.to_id));
end $$;

create or replace function public.rel_end(p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  update relationships set status = 'ended' where id = p_id and auth.uid() in (from_id, to_id) and status in ('pending', 'accepted');
  if not found then raise exception 'not found'; end if;
end $$;

-- a profile's CP and close friends, and what is waiting for me
create or replace function public.rel_list(p_user uuid default null)
returns jsonb language sql stable security definer set search_path = public as $$
  with u as (select coalesce(p_user, auth.uid()) id)
  select jsonb_build_object(
    'cp', (select jsonb_build_object('id', r.id, 'since', r.accepted_at, 'user_id', p.id, 'username', p.username, 'avatar_url', p.avatar_url,
                  'avatar_preset', p.avatar_preset, 'public_id', p.public_id)
             from relationships r join profiles p on p.id = case when r.from_id = (select id from u) then r.to_id else r.from_id end
            where r.kind = 'cp' and r.status = 'accepted' and (select id from u) in (r.from_id, r.to_id) limit 1),
    'friends', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'since', r.accepted_at, 'user_id', p.id, 'username', p.username,
                  'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'public_id', p.public_id) order by r.accepted_at)
             from relationships r join profiles p on p.id = case when r.from_id = (select id from u) then r.to_id else r.from_id end
            where r.kind = 'friend' and r.status = 'accepted' and (select id from u) in (r.from_id, r.to_id)), '[]'::jsonb),
    'incoming', case when p_user is null or p_user = auth.uid() then coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'kind', r.kind,
                  'user_id', p.id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'created_at', r.created_at)
                  order by r.id desc)
             from relationships r join profiles p on p.id = r.from_id
            where r.to_id = auth.uid() and r.status = 'pending'), '[]'::jsonb) else '[]'::jsonb end,
    'outgoing', case when p_user is not null and p_user <> auth.uid() then
             (select jsonb_agg(jsonb_build_object('id', r.id, 'kind', r.kind, 'status', r.status, 'mine', r.from_id = auth.uid()))
                from relationships r
               where r.status in ('pending', 'accepted')
                 and least(r.from_id, r.to_id) = least(auth.uid(), p_user) and greatest(r.from_id, r.to_id) = greatest(auth.uid(), p_user))
             else null end)
$$;

-- =====================================================================  gift categories, lucky gifts
alter table public.gifts add column if not exists category text not null default 'gift';
alter table public.gifts add column if not exists min_vip int not null default 0;
do $$ begin
  alter table public.gifts add constraint gifts_category_check check (category in ('gift', 'lucky', 'friend', 'cp', 'vip', 'country'));
exception when duplicate_object then null; end $$;

create or replace function public.send_gift(p_room bigint, p_receivers uuid[], p_gift text, p_qty int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); g gifts; n int := coalesce(array_length(p_receivers, 1), 0);
  total bigint; per bigint; r uuid; w wallets; rate numeric := setting_num('diamond_rate', 0.5);
  old_lv int; new_lv int; sender_name text; my_vip int; mult int := 0; won bigint := 0; roll double precision; acc numeric := 0; x jsonb;
begin
  if me is null then raise exception 'not signed in'; end if;
  if not active_user(me) then raise exception 'account restricted'; end if;
  select * into g from gifts where id = p_gift and active
     and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now());
  if not found then raise exception 'gift unavailable'; end if;
  if p_qty not in (1, 10, 99) or (g.tier = 'exclusive' and p_qty <> 1) then raise exception 'invalid quantity'; end if;
  if n < 1 or n > 17 then raise exception 'invalid receivers'; end if;
  if me = any(p_receivers) then raise exception 'you cannot gift yourself'; end if;
  if g.category = 'vip' then
    select case when vip_until > now() then vip_level else 0 end into my_vip from profiles where id = me;
    if coalesce(my_vip, 0) < greatest(g.min_vip, 1) then raise exception 'This gift needs an active VIP % — buy coins to get VIP premium', greatest(g.min_vip, 1); end if;
  end if;
  if g.category in ('cp', 'friend') then
    foreach r in array p_receivers loop
      if not _related(me, r, g.category) then
        raise exception '% gifts can only be sent to your %', case when g.category = 'cp' then 'CP' else 'Friend' end,
          case when g.category = 'cp' then 'CP partner' else 'close friends or CP' end;
      end if;
    end loop;
  end if;
  per := g.price * p_qty; total := per * n;
  select * into w from wallets where user_id = me for update;
  if w.coins < total then raise exception 'insufficient coins'; end if;
  perform _wallet_add(me, -total, 0, 'gift_sent', p_gift, jsonb_build_object('room', p_room, 'qty', p_qty, 'receivers', p_receivers));
  select username into sender_name from profiles where id = me;
  foreach r in array p_receivers loop
    if exists (select 1 from blocks where blocker_id = r and blocked_id = me) then raise exception 'a receiver is unavailable'; end if;
    perform _wallet_add(r, 0, floor(per * rate)::bigint, 'gift_received', p_gift, jsonb_build_object('from', me, 'room', p_room, 'qty', p_qty));
    update profiles set charm_xp = charm_xp + per where id = r;
    insert into gift_events(room_id, sender_id, receiver_id, gift_id, qty, total) values (p_room, me, r, p_gift, p_qty, per);
    perform _notify(r, sender_name || ' sent you ' || g.name || ' x' || p_qty, 'You earned ' || floor(per * rate) || ' diamonds', jsonb_build_object('type', 'gift', 'room', p_room));
  end loop;
  -- lucky gifts: the sender may win a multiple of what they spent
  if g.category = 'lucky' then
    roll := _rand();
    for x in select * from jsonb_array_elements(setting_json('lucky_gift_table', '[]')) order by (value->>0)::numeric desc loop
      acc := acc + (x->>1)::numeric;
      if roll < acc then mult := (x->>0)::int; exit; end if;
    end loop;
    if mult > 0 then
      won := total * mult;
      perform _wallet_add(me, won, 0, 'lucky_gift_win', p_gift, jsonb_build_object('room', p_room, 'mult', mult));
      if p_room is not null and mult >= 10 then
        insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'won x' || mult || ' (' || won || ' coins) with a lucky gift 🍀');
      end if;
    end if;
  end if;
  select wealth_level into old_lv from profiles where id = me;
  update profiles set wealth_xp = wealth_xp + total, wealth_level = level_for(wealth_xp + total) where id = me
   returning wealth_level into new_lv;
  if p_room is not null then update rooms set score_today = score_today + total where id = p_room; end if;
  return jsonb_build_object('coins', w.coins - total + won, 'total', total, 'level', new_lv, 'level_up', new_lv > old_lv,
                            'lucky_mult', mult, 'lucky_win', won);
end $$;

-- =====================================================================  permissions
revoke all on function public._tx_hooks(), public._my_room(uuid), public._related(uuid, uuid, text), public._vip_days(bigint) from public, anon, authenticated;
revoke all on function public.record_visit(uuid), public.my_visitors(), public.is_premium(uuid) from public, anon;
grant execute on function public.record_visit(uuid), public.my_visitors(), public.is_premium(uuid) to authenticated;
revoke all on function public.room_top(bigint, text), public.room_boxes(bigint), public.room_box_claim(bigint, int),
  public.event_bag_create(bigint, bigint, int, int, text), public.live_bags(), public.rel_request(uuid, text), public.rel_answer(bigint, boolean),
  public.rel_end(bigint), public.rel_list(uuid), public.vip_for(bigint), public.setting_json(text, jsonb) from public, anon;
grant execute on function public.room_top(bigint, text), public.room_boxes(bigint), public.room_box_claim(bigint, int),
  public.event_bag_create(bigint, bigint, int, int, text), public.live_bags(), public.rel_request(uuid, text), public.rel_answer(bigint, boolean),
  public.rel_end(bigint), public.rel_list(uuid), public.vip_for(bigint) to authenticated;

do $$ begin
  alter publication supabase_realtime add table public.relationships;
exception when duplicate_object then null; end $$;

-- =====================================================================  more gifts
insert into public.gifts(id, name, price, tier, category, min_vip, sort) values
  ('lipstick',     'Lipstick',           30000,     'classic',   'gift',   0, 20),
  ('chocolate',    'Rose Chocolate',     60000,     'classic',   'gift',   0, 21),
  ('cake',         'Party Cake',         80000,     'classic',   'gift',   0, 22),
  ('champagne',    'Champagne',          150000,    'classic',   'gift',   0, 23),
  ('handbag',      'Designer Bag',       300000,    'luxury',    'gift',   0, 24),
  ('watch',        'Luxury Watch',       800000,    'luxury',    'gift',   0, 25),
  ('briefcase',    'CEO Briefcase',      1200000,   'luxury',    'gift',   0, 26),
  ('gold_bars',    'Gold Bars',          1500000,   'luxury',    'gift',   0, 27),
  ('diamond',      'Blue Diamond',       3000000,   'luxury',    'gift',   0, 28),
  ('ferris',       'Ferris Wheel',       4000000,   'luxury',    'gift',   0, 29),
  ('treasure',     'Treasure Chest',     6000000,   'luxury',    'gift',   0, 30),
  ('throne',       'Royal Throne',       8000000,   'luxury',    'gift',   0, 31),
  ('helicopter',   'Helicopter',         15000000,  'luxury',    'gift',   0, 32),
  ('castle',       'Fairy Castle',       30000000,  'exclusive', 'gift',   0, 33),
  ('cruise',       'Royal Cruise',       60000000,  'exclusive', 'gift',   0, 34),
  ('galaxy_rocket','Galaxy Rocket',      150000000, 'exclusive', 'gift',   0, 35),
  ('lucky_coin',   'Lucky Coin',         500,       'classic',   'lucky',  0, 40),
  ('lucky_clover', 'Lucky Clover',       2000,      'classic',   'lucky',  0, 41),
  ('lucky_box',    'Lucky Box',          10000,     'classic',   'lucky',  0, 42),
  ('lucky_star',   'Lucky Star',         50000,     'classic',   'lucky',  0, 43),
  ('friend_cheers',   'Cheers',             20000,   'classic', 'friend', 0, 50),
  ('friend_band',     'Friendship Band',    100000,  'classic', 'friend', 0, 51),
  ('friend_trophy',   'Best Friend Trophy', 1000000, 'luxury',  'friend', 0, 52),
  ('friend_boombox',  'Party Boombox',      3000000, 'luxury',  'friend', 0, 53),
  ('cp_letter',    'Love Letter',        50000,     'classic',   'cp',     0, 60),
  ('cp_lock',      'Love Lock',          300000,    'classic',   'cp',     0, 61),
  ('cp_rings',     'Couple Rings',       1500000,   'luxury',    'cp',     0, 62),
  ('cp_swans',     'Swan Lovers',        5000000,   'luxury',    'cp',     0, 63),
  ('cp_cake',      'Wedding Cake',       10000000,  'luxury',    'cp',     0, 64),
  ('cp_castle',    'Heart Castle',       50000000,  'exclusive', 'cp',     0, 65),
  ('vip_crown',    'VIP Crown',          2000000,   'luxury',    'vip',    1, 70),
  ('vip_car',      'VIP Supercar',       10000000,  'luxury',    'vip',    3, 71),
  ('vip_sceptre',  'Royal Sceptre',      30000000,  'exclusive', 'vip',    5, 72),
  ('vip_palace',   'VIP Palace',         100000000, 'exclusive', 'vip',    7, 73)
on conflict (id) do nothing;
