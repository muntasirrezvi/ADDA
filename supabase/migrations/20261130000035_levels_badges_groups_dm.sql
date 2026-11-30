-- ID level from activity, level badges, weekly honour badges, room groups, game winners, message requests.

insert into public.app_settings(key, value) values
  ('dm_friends_from', to_jsonb(now()::text)),
  ('xp_rules', '{"gift_coins_per_xp": 10000, "received_diamonds_per_xp": 5000, "bet_coins_per_xp": 50000, "bet_daily_cap": 500,
                 "buy_coins_per_xp": 10000, "checkin": 20, "diamond_task": 10, "chat": 1, "chat_daily_cap": 30,
                 "join": 5, "join_daily_cap": 10, "mic": 5, "mic_daily_cap": 30, "reel": 20, "reel_daily_cap": 60,
                 "follower": 2, "follower_daily_cap": 40}')
on conflict (key) do nothing;

-- ===================================================================== ID level
alter table public.profiles add column if not exists user_xp bigint not null default 0;
alter table public.profiles add column if not exists user_level int not null default 1;
alter table public.profiles add column if not exists badges jsonb not null default '[]';

create table if not exists public.user_xp_daily (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  source text not null,
  xp int not null default 0,
  primary key (user_id, day, source)
);
alter table public.user_xp_daily enable row level security;
revoke all on public.user_xp_daily from anon, authenticated;

create table if not exists public.user_badges (
  user_id uuid not null references public.profiles(id) on delete cascade,
  badge text not null,          -- level_12, top_gifter, top_gamer ...
  period text not null default '',
  rank int not null default 0,
  awarded_at timestamptz not null default now(),
  expires_at timestamptz,
  primary key (user_id, badge, period)
);
create index if not exists user_badges_live on public.user_badges(expires_at) where expires_at is not null;
alter table public.user_badges enable row level security;
do $$ begin
  create policy user_badges_read on public.user_badges for select to authenticated using (true);
exception when duplicate_object then null; end $$;
revoke all on public.user_badges from anon, authenticated;
grant select on public.user_badges to authenticated;

-- Lv L needs 50 x (L-1)^2 XP: Lv2 = 50, Lv5 = 800, Lv10 = 4,050, Lv30 = 42,050, Lv100 = 490,050
create or replace function public.user_level_for(p_xp bigint) returns int
language sql immutable as $$ select least(100, greatest(1, floor(sqrt(greatest(p_xp, 0) / 50.0))::int + 1)) $$;

create or replace function public._xr(k text) returns numeric
language sql stable set search_path = public as $$ select (setting_json('xp_rules', '{}') ->> k)::numeric $$;

create or replace function public._xp_add(p_user uuid, p_source text, p_xp bigint, p_cap int default null)
returns void language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Dhaka')::date; got int; old_lv int; new_lv int; l int;
begin
  if p_user is null or p_xp is null or p_xp <= 0 then return; end if;
  if p_cap is not null then
    insert into user_xp_daily(user_id, day, source, xp) values (p_user, d, p_source, 0) on conflict do nothing;
    select xp into got from user_xp_daily where user_id = p_user and day = d and source = p_source for update;
    p_xp := least(p_xp, p_cap - got);
    if p_xp <= 0 then return; end if;
    update user_xp_daily set xp = xp + p_xp where user_id = p_user and day = d and source = p_source;
  end if;
  select user_level into old_lv from profiles where id = p_user;
  update profiles set user_xp = user_xp + p_xp, user_level = user_level_for(user_xp + p_xp) where id = p_user returning user_level into new_lv;
  if new_lv > old_lv then
    for l in old_lv + 1 .. new_lv loop
      insert into user_badges(user_id, badge) values (p_user, 'level_' || l) on conflict do nothing;
    end loop;
    perform _notify(p_user, 'Level up! You are now Lv ' || new_lv || ' 🎖️', 'You unlocked the Lv ' || new_lv || ' badge. Keep chatting, gifting and playing to go higher.',
                    jsonb_build_object('type', 'level', 'level', new_lv));
  end if;
end $$;
revoke all on function public._xp_add(uuid, text, bigint, int) from public, anon, authenticated;

-- money activity
create or replace function public._xp_tx() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'gift_sent' and new.coins < 0 then
    perform _xp_add(new.user_id, 'gift', greatest(1, floor(-new.coins / _xr('gift_coins_per_xp')))::bigint);
  elsif new.kind = 'gift_received' and new.diamonds > 0 then
    perform _xp_add(new.user_id, 'charm', greatest(1, floor(new.diamonds / _xr('received_diamonds_per_xp')))::bigint);
  elsif new.kind in ('game_bet', 'party_stake') and new.coins < 0 then
    perform _xp_add(new.user_id, 'game', greatest(1, floor(-new.coins / _xr('bet_coins_per_xp')))::bigint, _xr('bet_daily_cap')::int);
  elsif new.kind in ('topup', 'agent_buy', 'store_transfer') and new.coins > 0 then
    perform _xp_add(new.user_id, 'buy', greatest(1, floor(new.coins / _xr('buy_coins_per_xp')))::bigint);
  elsif new.kind = 'reward' and new.ref = 'checkin' then
    perform _xp_add(new.user_id, 'checkin', _xr('checkin')::bigint, _xr('checkin')::int);
  elsif new.kind = 'diamond_task' then
    perform _xp_add(new.user_id, 'task', _xr('diamond_task')::bigint);
  end if;
  return null;
exception when others then return null;  -- XP must never block money
end $$;
create or replace trigger xp_tx after insert on public.transactions for each row execute function public._xp_tx();

-- talking in rooms
create or replace function public._xp_msg() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind in ('text', 'voice') then perform _xp_add(new.user_id, 'chat', _xr('chat')::bigint, _xr('chat_daily_cap')::int);
  elsif new.kind = 'system' and new.body = 'joined the room' then perform _xp_add(new.user_id, 'join', _xr('join')::bigint, _xr('join_daily_cap')::int);
  end if;
  return null;
exception when others then return null;
end $$;
create or replace trigger xp_msg after insert on public.room_messages for each row execute function public._xp_msg();

create or replace function public._xp_seat() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.user_id is not null and new.user_id is distinct from old.user_id then
    perform _xp_add(new.user_id, 'mic', _xr('mic')::bigint, _xr('mic_daily_cap')::int);
  end if;
  return null;
exception when others then return null;
end $$;
create or replace trigger xp_seat after update of user_id on public.room_seats for each row execute function public._xp_seat();

create or replace function public._xp_reel() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform _xp_add(new.user_id, 'reel', _xr('reel')::bigint, _xr('reel_daily_cap')::int);
  return null;
exception when others then return null;
end $$;
create or replace trigger xp_reel after insert on public.reels for each row execute function public._xp_reel();

create or replace function public._xp_follow() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform _xp_add(new.followee_id, 'follower', _xr('follower')::bigint, _xr('follower_daily_cap')::int);
  return null;
exception when others then return null;
end $$;
create or replace trigger xp_follow after insert on public.user_follows for each row execute function public._xp_follow();

-- a fair start for people who were already active: XP from what they have done so far
update public.profiles p set user_xp = x.xp::bigint, user_level = public.user_level_for(x.xp::bigint)
  from (select user_id,
               floor(coalesce(sum(-coins) filter (where kind = 'gift_sent'), 0) / 10000.0)
             + floor(coalesce(sum(diamonds) filter (where kind = 'gift_received'), 0) / 5000.0)
             + least(floor(coalesce(sum(-coins) filter (where kind in ('game_bet', 'party_stake') and coins < 0), 0) / 50000.0), 5000)
             + floor(coalesce(sum(coins) filter (where kind in ('topup', 'agent_buy', 'store_transfer') and coins > 0), 0) / 10000.0)
             + 20 * count(*) filter (where kind = 'reward' and ref = 'checkin') as xp
          from public.transactions group by user_id) x
 where p.id = x.user_id and p.user_xp = 0 and x.xp > 0;
insert into public.user_badges(user_id, badge)
select p.id, 'level_' || l from public.profiles p, generate_series(2, 100) l where l <= p.user_level
on conflict do nothing;

-- ===================================================================== weekly honour badges
create table if not exists public.honor_runs (day date primary key, done_at timestamptz not null default now());
alter table public.honor_runs enable row level security;
revoke all on public.honor_runs from anon, authenticated;

-- top 3 of the last 7 days in each category; runs once a day, the first time anyone opens the app
create or replace function public.honor_refresh() returns boolean
language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Dhaka')::date; t0 timestamptz; t1 timestamptz; c text; r record; n int;
begin
  if exists (select 1 from honor_runs where day = d) then return false; end if;
  if not pg_try_advisory_xact_lock(hashtext('honor_refresh')) then return false; end if;
  insert into honor_runs(day) values (d) on conflict do nothing;
  if not found then return false; end if;
  t1 := d::timestamp at time zone 'Asia/Dhaka';
  t0 := t1 - interval '7 days';
  foreach c in array array['top_gifter', 'top_charm', 'top_gamer', 'top_winner', 'top_sender'] loop
    n := 0;
    for r in
      select user_id, score from (
        select t.user_id,
          case c when 'top_gifter' then sum(-t.coins) filter (where t.kind = 'gift_sent')
                 when 'top_charm'  then sum(t.diamonds) filter (where t.kind = 'gift_received')
                 when 'top_gamer'  then sum(-t.coins) filter (where t.kind in ('game_bet', 'party_stake') and t.coins < 0)
                 when 'top_winner' then sum(t.coins) filter (where t.kind = 'game_win')
                 when 'top_sender' then sum(-t.coins) filter (where t.kind = 'transfer_out' and t.coins < 0) end as score
          from transactions t
         where t.created_at >= t0 and t.created_at < t1
           and t.kind in ('gift_sent', 'gift_received', 'game_bet', 'party_stake', 'game_win', 'transfer_out')
         group by t.user_id) s
       join profiles p on p.id = s.user_id
      where s.score > 0 and p.deleted_at is null and p.role not in ('admin')
      order by s.score desc limit 3
    loop
      n := n + 1;
      insert into user_badges(user_id, badge, period, rank, expires_at)
      values (r.user_id, c, d::text, n, t1 + interval '8 days') on conflict do nothing;
    end loop;
  end loop;
  -- what each person shows next to their name: live honours, best rank first
  update profiles p set badges = coalesce((
      select jsonb_agg(jsonb_build_object('b', b.badge, 'r', b.rank) order by b.rank, b.awarded_at desc)
        from (select distinct on (badge) badge, rank, awarded_at from user_badges
               where user_id = p.id and expires_at > now() order by badge, rank, awarded_at desc) b), '[]'::jsonb)
   where p.badges <> '[]'::jsonb or exists (select 1 from user_badges u where u.user_id = p.id and u.expires_at > now());
  return true;
end $$;
revoke all on function public.honor_refresh() from public, anon;
grant execute on function public.honor_refresh() to authenticated;

-- badge wall for a profile
create or replace function public.user_badge_wall(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'level', (select user_level from profiles where id = p_user),
    'xp', (select user_xp from profiles where id = p_user),
    'next_xp', (select 50 * power(user_level, 2)::bigint from profiles where id = p_user),
    'this_xp', (select 50 * power(user_level - 1, 2)::bigint from profiles where id = p_user),
    'live', coalesce((select jsonb_agg(jsonb_build_object('b', badge, 'r', rank, 'until', expires_at) order by rank, awarded_at desc)
                        from user_badges where user_id = p_user and expires_at > now()), '[]'::jsonb),
    'won', coalesce((select jsonb_object_agg(badge, n) from (select badge, count(*) n from user_badges
                        where user_id = p_user and badge like 'top\_%' group by badge) z), '{}'::jsonb),
    'levels', coalesce((select jsonb_agg(substr(badge, 7)::int order by substr(badge, 7)::int) from user_badges
                        where user_id = p_user and badge like 'level\_%'), '[]'::jsonb))
$$;
grant execute on function public.user_badge_wall(uuid) to authenticated;

-- ===================================================================== room groups
alter table public.rooms add column if not exists group_mode boolean not null default false;
alter table public.rooms add column if not exists group_a text not null default 'Red';
alter table public.rooms add column if not exists group_b text not null default 'Blue';
grant select (group_mode, group_a, group_b) on public.rooms to authenticated;

create or replace function public.set_room_groups(p_room bigint, p_on boolean, p_a text default null, p_b text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r rooms;
begin
  if not is_room_admin(p_room) and not is_admin() then raise exception 'room admins only'; end if;
  update rooms set group_mode = p_on,
         group_a = coalesce(nullif(left(trim(p_a), 12), ''), group_a),
         group_b = coalesce(nullif(left(trim(p_b), 12), ''), group_b)
   where id = p_room returning * into r;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, auth.uid(), 'system',
    case when p_on then 'split the room into two groups: ' || r.group_a || ' vs ' || r.group_b else 'joined the two groups back into one' end);
  return jsonb_build_object('group_mode', r.group_mode, 'group_a', r.group_a, 'group_b', r.group_b);
end $$;
revoke all on function public.set_room_groups(bigint, boolean, text, text) from public, anon;
grant execute on function public.set_room_groups(bigint, boolean, text, text) to authenticated;

-- ===================================================================== game winners
create index if not exists transactions_gamewin_idx on public.transactions(ref, created_at desc) where kind = 'game_win';

create or replace function public.game_top_winners(p_game text)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('user_id', x.user_id, 'username', p.username, 'avatar_url', p.avatar_url,
                                               'avatar_preset', p.avatar_preset, 'win', x.win) order by x.win desc), '[]'::jsonb)
    from (select user_id, max(coins) win from transactions
           where kind = 'game_win' and ref = p_game
             and created_at >= (now() at time zone 'Asia/Dhaka')::date::timestamp at time zone 'Asia/Dhaka'
           group by user_id order by max(coins) desc limit 3) x
    join profiles p on p.id = x.user_id
$$;
grant execute on function public.game_top_winners(text) to authenticated;

-- ===================================================================== inbox: friends chat, others ask first
create table if not exists public.dm_requests (
  id bigint generated always as identity primary key,
  from_id uuid not null references public.profiles(id) on delete cascade,
  to_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 300),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  check (from_id <> to_id)
);
create unique index if not exists dm_requests_open on public.dm_requests(from_id, to_id) where status = 'pending';
create index if not exists dm_requests_to on public.dm_requests(to_id, status);
alter table public.dm_requests enable row level security;
do $$ begin
  create policy dm_requests_read on public.dm_requests for select to authenticated using (auth.uid() in (from_id, to_id));
exception when duplicate_object then null; end $$;
revoke all on public.dm_requests from anon, authenticated;
grant select on public.dm_requests to authenticated;

-- friends = follow each other, or close friend / CP, or an accepted message request; staff and coin agents can always be messaged
create or replace function public._can_dm(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select a is not null and b is not null and (
       exists (select 1 from profiles where id in (a, b) and role in ('admin', 'superintendent', 'moderator', 'agent'))
    or (exists (select 1 from user_follows where follower_id = a and followee_id = b)
        and exists (select 1 from user_follows where follower_id = b and followee_id = a))
    or exists (select 1 from relationships where status = 'accepted' and ((from_id = a and to_id = b) or (from_id = b and to_id = a)))
    or exists (select 1 from dm_requests where status = 'accepted' and ((from_id = a and to_id = b) or (from_id = b and to_id = a)))
    or exists (select 1 from direct_messages where kind in ('text', 'voice')
                 and least(sender_id, receiver_id) = least(a, b) and greatest(sender_id, receiver_id) = greatest(a, b)
                 and created_at < coalesce((setting('dm_friends_from') #>> '{}')::timestamptz, now())))
$$;
grant execute on function public._can_dm(uuid, uuid) to authenticated;

alter policy dm_send on public.direct_messages with check (
  sender_id = auth.uid() and kind in ('text','voice') and public.active_user(auth.uid())
  and public._can_dm(auth.uid(), receiver_id)
  and not exists (select 1 from public.blocks b where (b.blocker_id = receiver_id and b.blocked_id = auth.uid())
                                                 or (b.blocker_id = auth.uid() and b.blocked_id = receiver_id)));

create or replace function public.dm_status(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'can', _can_dm(auth.uid(), p_user),
    'sent', (select jsonb_build_object('id', id, 'body', body, 'status', status, 'at', created_at) from dm_requests
              where from_id = auth.uid() and to_id = p_user order by id desc limit 1),
    'got', (select jsonb_build_object('id', id, 'body', body, 'at', created_at) from dm_requests
              where from_id = p_user and to_id = auth.uid() and status = 'pending' order by id desc limit 1))
$$;
grant execute on function public.dm_status(uuid) to authenticated;

create or replace function public.dm_request(p_to uuid, p_body text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); nm text; rid bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if p_to = me then raise exception 'that is you'; end if;
  if _can_dm(me, p_to) then raise exception 'You are already friends — just send your message'; end if;
  if exists (select 1 from blocks where (blocker_id = p_to and blocked_id = me) or (blocker_id = me and blocked_id = p_to)) then
    raise exception 'this person is unavailable';
  end if;
  if exists (select 1 from dm_requests where from_id = me and to_id = p_to and status = 'declined' and decided_at > now() - interval '3 days') then
    raise exception 'They said no to your last request. You can ask again in a few days.';
  end if;
  if (select count(*) from dm_requests where from_id = me and created_at > now() - interval '1 day') >= 20 then
    raise exception 'You sent too many message requests today';
  end if;
  p_body := left(trim(coalesce(p_body, '')), 300);
  if p_body = '' then raise exception 'write a message'; end if;
  insert into dm_requests(from_id, to_id, body) values (me, p_to, p_body)
  on conflict (from_id, to_id) where status = 'pending' do update set body = excluded.body, created_at = now()
  returning id into rid;
  select username into nm from profiles where id = me;
  perform _notify(p_to, nm || ' wants to message you 💌', p_body, jsonb_build_object('type', 'dm_request', 'from', me, 'request', rid));
  return jsonb_build_object('id', rid);
end $$;

create or replace function public.dm_requests_in()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'from_id', r.from_id, 'body', r.body, 'at', r.created_at) order by r.id desc), '[]'::jsonb)
    from dm_requests r where r.to_id = auth.uid() and r.status = 'pending'
$$;

create or replace function public.dm_request_answer(p_id bigint, p_accept boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); r dm_requests; nm text;
begin
  update dm_requests set status = case when p_accept then 'accepted' else 'declined' end, decided_at = now()
   where id = p_id and to_id = me and status = 'pending' returning * into r;
  if not found then raise exception 'this request is no longer waiting'; end if;
  if p_accept then
    insert into direct_messages(sender_id, receiver_id, kind, body) values (r.from_id, me, 'text', r.body);
    select username into nm from profiles where id = me;
    perform _notify(r.from_id, nm || ' accepted your message request 💬', 'You can chat now.', jsonb_build_object('type', 'dm', 'from', me));
  end if;
  return jsonb_build_object('ok', true, 'from', r.from_id);
end $$;

revoke all on function public.dm_request(uuid, text), public.dm_requests_in(), public.dm_request_answer(bigint, boolean), public.dm_status(uuid) from public, anon;
grant execute on function public.dm_request(uuid, text), public.dm_requests_in(), public.dm_request_answer(bigint, boolean), public.dm_status(uuid) to authenticated;

-- ===================================================================== room admins: at most 5 per room
insert into public.app_settings(key, value) values ('room_admin_max', '5') on conflict (key) do nothing;

create or replace function public.set_room_admin(p_room bigint, p_user uuid, p_admin boolean)
returns void language plpgsql security definer set search_path = public as $$
declare mx int := setting_num('room_admin_max', 5)::int;
begin
  if not exists (select 1 from rooms where id = p_room and owner_id = auth.uid()) and not is_admin() then raise exception 'only the room owner can choose admins'; end if;
  if exists (select 1 from rooms where id = p_room and owner_id = p_user) then raise exception 'the owner is already in charge'; end if;
  perform 1 from rooms where id = p_room for update;
  if p_admin and not exists (select 1 from room_members where room_id = p_room and user_id = p_user and role = 'admin')
     and (select count(*) from room_members where room_id = p_room and role = 'admin') >= mx then
    raise exception 'A room can have up to % admins. Remove one first.', mx;
  end if;
  insert into room_members(room_id, user_id, role) values (p_room, p_user, case when p_admin then 'admin' else 'member' end)
    on conflict (room_id, user_id) do update set role = case when p_admin then 'admin' else 'member' end;
  insert into room_messages(room_id, user_id, kind, body)
    values (p_room, p_user, 'system', case when p_admin then 'is now a room admin 🛡️' else 'is no longer a room admin' end);
end $$;

create or replace function public.room_admin_ids(p_room bigint)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('max', setting_num('room_admin_max', 5)::int,
    'ids', coalesce((select jsonb_agg(user_id) from room_members where room_id = p_room and role = 'admin'), '[]'::jsonb))
$$;
grant execute on function public.room_admin_ids(bigint) to authenticated;
