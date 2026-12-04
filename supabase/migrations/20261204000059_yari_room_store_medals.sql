-- Yari-style updates: store 3/7/15 days, clean room chat, Lucky Bag countdown + banner, Super Mic seat, medals.

-- ---------------------------------------------------------------- store: 3, 7 or 15 days (30 still works)
create or replace function public.store_buy(p_item text, p_days int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); i store_items; price bigint; w wallets; until timestamptz; p profiles;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into i from store_items where id = p_item and active;
  if not found then raise exception 'item not found'; end if;
  if p_days not in (3, 7, 15, 30) then raise exception 'pick 3, 7 or 15 days'; end if;
  select * into p from profiles where id = me;
  if i.min_vip > 0 and (p.vip_until is null or p.vip_until < now() or coalesce(p.vip_level, 0) < i.min_vip) then
    raise exception 'this item needs VIP %', i.min_vip;
  end if;
  price := case p_days when 3 then ceil(i.price_7 * 0.5) when 7 then i.price_7 when 15 then ceil(i.price_7 * 2) else i.price_30 end;
  select * into w from wallets where user_id = me for update;
  if i.currency = 'diamonds' then
    if w.diamonds < price then raise exception 'not enough diamonds — this is a premium item'; end if;
    w := _wallet_add(me, 0, -price, 'store', p_item, jsonb_build_object('days', p_days, 'currency', 'diamonds'));
  else
    if w.coins < price then raise exception 'insufficient coins'; end if;
    w := _wallet_add(me, -price, 0, 'store', p_item, jsonb_build_object('days', p_days));
  end if;
  insert into user_items(user_id, item_id, expires_at) values (me, p_item, now() + make_interval(days => p_days))
  on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now()) + make_interval(days => p_days), bought_at = now()
  returning expires_at into until;
  if i.kind = 'frame' then update profiles set frame_id = p_item, frame_until = until where id = me;
  elsif i.kind = 'entrance' then update profiles set entrance_id = p_item, entrance_until = until where id = me;
  else update profiles set crown_id = p_item, crown_until = until where id = me; end if;
  return jsonb_build_object('coins', w.coins, 'diamonds', w.diamonds, 'expires_at', until);
end $$;


-- ---------------------------------------------------------------- clean chat (host and room admins)
alter table public.rooms add column if not exists chat_cleared_at timestamptz;
create or replace function public.room_clear_chat(p_room bigint)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if not is_room_admin(p_room) then raise exception 'only the host or a room admin can clear the chat'; end if;
  update rooms set chat_cleared_at = now() where id = p_room;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'cleared the room messages');
end $$;
revoke all on function public.room_clear_chat(bigint) from public, anon;
grant execute on function public.room_clear_chat(bigint) to authenticated;

-- ---------------------------------------------------------------- Lucky Bag: countdown before it opens, banner everywhere
insert into public.app_settings(key, value) values ('luckybag_wait_seconds', '60') on conflict (key) do nothing;
alter table public.global_banners add column if not exists ends_at timestamptz;
create or replace function public.party_create(p_room bigint, p_kind text, p_opts jsonb default '{}')
returns public.room_games language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); g room_games; w wallets;
  stake bigint := coalesce((p_opts->>'stake')::bigint, 0);
  minb bigint := setting_num('min_bet', 10000)::bigint;
  maxb bigint := setting_num('max_bet', 50000000)::bigint;
  tot bigint; cnt int; a uuid; b uuid; mins int; seated uuid[]; target uuid; nplayers int;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _room_member(p_room, me) then raise exception 'join the room first'; end if;
  if p_kind not in ('luckybag','pk','ludo','ttt','rps','bottle') then raise exception 'unknown game'; end if;

  if p_kind in ('pk','ludo','ttt','rps') and exists (
       select 1 from room_games where room_id = p_room
          and (case when p_kind = 'pk' then kind = 'pk' else kind in ('ludo','ttt','rps') end)
          and status in ('waiting','playing') and (ends_at is null or ends_at > now() - interval '1 minute')
          and updated_at > now() - interval '15 minutes') then
    raise exception 'a game is already running in this room';
  end if;

  if p_kind = 'luckybag' then
    tot := coalesce((p_opts->>'total')::bigint, 0);
    cnt := coalesce((p_opts->>'count')::int, 0);
    if cnt < 1 or cnt > 50 then raise exception 'a lucky bag can be shared by 1 to 50 people'; end if;
    if tot < greatest(minb, cnt * 100) then raise exception 'a lucky bag needs at least % coins', greatest(minb, cnt * 100); end if;
    if maxb > 0 and tot > maxb then raise exception 'maximum is % coins', maxb; end if;
    select * into w from wallets where user_id = me for update;
    if w.coins < tot then raise exception 'insufficient coins'; end if;
    perform _wallet_add(me, -tot, 0, 'luckybag_send', p_room::text, '{}');
    -- like Yari: the bag opens after a countdown, so people from other rooms can tap Go and come to grab
    insert into room_games(room_id, kind, host_id, players, max_players, stake, status, state, ends_at)
      values (p_room, 'luckybag', me, '{}', cnt, 0, 'playing',
              jsonb_build_object('total', tot, 'count', cnt, 'left', tot, 'left_count', cnt,
                                 'opens_at', now() + make_interval(secs => setting_num('luckybag_wait_seconds', 60))),
              now() + make_interval(secs => setting_num('luckybag_wait_seconds', 60)) + interval '10 minutes')
      returning * into g;
    insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'sent a Lucky Bag 🧧 it opens soon — be here to grab!');
    insert into global_banners(kind, room_id, user_id, ends_at, title, body)
      values ('luckybag', p_room, me, (g.state->>'opens_at')::timestamptz, left(coalesce((select username from profiles where id = me), 'Someone') || ' sent a ' || tot || ' coins Lucky Bag', 80),
              left('in ' || coalesce((select name from rooms where id = p_room), 'a room') || ' · opens in ' || setting_num('luckybag_wait_seconds', 60)::int || 's', 120));
    return g;
  end if;

  if p_kind = 'pk' then
    if not _room_staff(p_room, me) then raise exception 'only the room owner or an admin can start a PK'; end if;
    a := (p_opts->>'a')::uuid; b := (p_opts->>'b')::uuid;
    mins := least(10, greatest(1, coalesce((p_opts->>'minutes')::int, 3)));
    if a is null or b is null or a = b then raise exception 'pick two different people on the mic'; end if;
    if (select count(*) from room_seats where room_id = p_room and user_id in (a, b)) < 2 then
      raise exception 'both people must be on the mic';
    end if;
    insert into room_games(room_id, kind, host_id, players, max_players, status, state, ends_at)
      values (p_room, 'pk', me, array[a, b], 2, 'playing', jsonb_build_object('minutes', mins),
              now() + make_interval(mins => mins))
      returning * into g;
    insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'started a PK battle ⚔️ send gifts to vote!');
    return g;
  end if;

  if p_kind = 'bottle' then
    if exists (select 1 from room_games where room_id = p_room and kind = 'bottle' and created_at > now() - interval '4 seconds') then
      raise exception 'the bottle is still spinning';
    end if;
    select array_agg(user_id) into seated from room_seats where room_id = p_room and user_id is not null;
    if coalesce(array_length(seated, 1), 0) < 2 then raise exception 'at least two people need to be on the mic'; end if;
    target := seated[floor(_rand() * array_length(seated, 1))::int + 1];
    insert into room_games(room_id, kind, host_id, players, status, state, winner)
      values (p_room, 'bottle', me, seated, 'done',
              jsonb_build_object('target', target, 'turns', 4 + floor(_rand() * 3)::int,
                                 'seat', (select seat from room_seats where room_id = p_room and user_id = target),
                                 'jitter', round((_rand() * 0.6 - 0.3)::numeric, 3)),
              target)
      returning * into g;
    return g;
  end if;

  -- ludo, ttt, rps: stake is held until the game ends
  if stake <> 0 and (stake < minb or (maxb > 0 and stake > maxb)) then raise exception 'stake must be 0 or at least % coins', minb; end if;
  if stake > 0 then
    if not exists (select 1 from profiles where id = me and games_ok_at is not null) then raise exception 'confirm you are 18 or older first'; end if;
    select * into w from wallets where user_id = me for update;
    if w.coins < stake then raise exception 'insufficient coins'; end if;
    perform _wallet_add(me, -stake, 0, 'party_stake', p_kind, jsonb_build_object('room', p_room));
  end if;
  nplayers := case when p_kind = 'ludo' then least(4, greatest(2, coalesce((p_opts->>'players')::int, 2))) else 2 end;
  insert into room_games(room_id, kind, host_id, players, max_players, stake, status)
    values (p_room, p_kind, me, array[me], nplayers, stake, 'waiting')
    returning * into g;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system',
    'opened ' || case p_kind when 'ttt' then 'Tic-Tac-Toe' when 'rps' then 'Rock Paper Scissors' else 'Ludo' end
    || case when stake > 0 then ' · stake ' || stake || ' coins' else '' end || ' — tap to join 🎮');
  return g;
end $$;

create or replace function public.luckybag_grab(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games; amt bigint; left_c int; left_t bigint; mx bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _reward_ok(me) then raise exception 'Free rewards are for the first % accounts on a phone', setting_num('device_reward_accounts', 2)::int; end if;
  select * into g from room_games where id = p_id and kind = 'luckybag' for update;
  if not found then raise exception 'lucky bag not found'; end if;
  if exists (select 1 from luckybag_grabs where game_id = p_id and user_id = me) then
    return jsonb_build_object('amount', (select amount from luckybag_grabs where game_id = p_id and user_id = me), 'again', true);
  end if;
  if g.status <> 'playing' or g.ends_at < now() then raise exception 'this lucky bag is empty'; end if;
  if (g.state->>'opens_at') is not null and (g.state->>'opens_at')::timestamptz > now() then
    raise exception 'the Lucky Bag opens in % seconds', ceil(extract(epoch from (g.state->>'opens_at')::timestamptz - now()))::int;
  end if;
  left_c := (g.state->>'left_count')::int; left_t := (g.state->>'left')::bigint;
  if left_c <= 1 then amt := left_t;
  else
    mx := greatest(1, floor(left_t::numeric / left_c * 2));
    amt := greatest(1, least(left_t - (left_c - 1), floor(_rand() * mx)::bigint + 1));
  end if;
  insert into luckybag_grabs(game_id, user_id, amount) values (p_id, me, amt);
  perform _wallet_add(me, amt, 0, 'luckybag_grab', p_id::text, jsonb_build_object('room', g.room_id));
  update room_games set updated_at = now(), status = case when left_c - 1 <= 0 then 'done' else status end,
         state = state || jsonb_build_object('left', left_t - amt, 'left_count', left_c - 1)
   where id = p_id;
  return jsonb_build_object('amount', amt, 'again', false);
end $$;


-- ---------------------------------------------------------------- Super Mic: seat 1, for room admins or people the host invites
create or replace function public.take_seat(p_room bigint, p_seat int)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if not exists (select 1 from room_members where room_id = p_room and user_id = me and role <> 'banned') then raise exception 'join the room first'; end if;
  if p_seat = 0 and not exists (select 1 from rooms where id = p_room and owner_id = me) then raise exception 'host seat'; end if;
  if p_seat = 1 and not is_room_admin(p_room) then raise exception 'Super Mic is for room admins — ask the host to invite you'; end if;
  if (select mic_mode from rooms where id = p_room) = 'apply' and not is_room_admin(p_room)
     and not exists (select 1 from room_seats where room_id = p_room and user_id = me) then
    raise exception 'This room uses mic requests. Tap "Apply for mic" and wait for the host.';
  end if;
  update room_seats set user_id = null where room_id = p_room and user_id = me;
  update room_seats set user_id = me, muted = false where room_id = p_room and seat = p_seat and user_id is null and not locked;
  if not found then raise exception 'seat is taken or locked'; end if;
end $$;


-- ---------------------------------------------------------------- medals
alter table public.profiles add column if not exists medals_worn text[] not null default '{}';

create or replace function public.user_medals(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare lv int; vip int; sent bigint; recv bigint; senders int; lucky bigint; games bigint; honours int; cp_days int; fam boolean; out jsonb := '[]';
  d record;
begin
  select coalesce(user_level, 1), case when vip_until > now() then coalesce(vip_level, 0) else 0 end, family_id is not null
    into lv, vip, fam from profiles where id = p_user;
  select coalesce(sum(-coins) filter (where kind = 'gift_sent'), 0),
         coalesce(sum(diamonds) filter (where kind = 'gift_received'), 0),
         coalesce(sum(coins) filter (where kind = 'game_win' and ref in ('slots777', 'fruit777')), 0),
         coalesce(sum(coins) filter (where kind = 'game_win'), 0)
    into sent, recv, lucky, games from transactions where user_id = p_user and kind in ('gift_sent', 'gift_received', 'game_win');
  select count(distinct sender_id) into senders from gift_events where receiver_id = p_user;
  select count(*) into honours from user_badges where user_id = p_user and badge like 'top\_%';
  select coalesce(max(extract(day from now() - coalesce(accepted_at, created_at)))::int, -1) into cp_days
    from relationships where kind = 'cp' and status = 'accepted' and (from_id = p_user or to_id = p_user);
  for d in select * from (values
      ('level',       'achievement', 'Level Medal',    lv::numeric,     10::numeric, 50::numeric, 100::numeric),
      ('lucky777',    'achievement', 'Lucky777 Star',  lucky,           1000000,     10000000,    100000000),
      ('game_master', 'achievement', 'Game Master',    games,           10000000,    100000000,   1000000000),
      ('gift_hero',   'gift',        'Gift Hero',      sent,            1000000,     10000000,    100000000),
      ('gift_star',   'gift',        'Gift Star',      recv,            1000000,     10000000,    100000000),
      ('charm_master','gift',        'Charm Master',   senders,         10,          50,          200),
      ('weekly_top',  'activity',    'Weekly Top',     honours,         1,           5,           20),
      ('cp_star',     'activity',    'CP Star',        cp_days,         0,           30,          100),
      ('vip_star',    'activity',    'VIP Star',       vip,             1,           4,           7),
      ('family',      'activity',    'Family Member',  case when fam then 1 else 0 end, 1, 1, 1)
    ) v(id, tab, name, val, t1, t2, t3) loop
    out := out || jsonb_build_object('id', d.id, 'tab', d.tab, 'name', d.name, 'value', d.val,
      'stars', case when d.val >= d.t3 then 3 when d.val >= d.t2 then 2 when d.val >= d.t1 then 1 else 0 end,
      'steps', jsonb_build_array(d.t1, d.t2, d.t3));
  end loop;
  return jsonb_build_object('medals', out, 'worn', (select to_jsonb(medals_worn) from profiles where id = p_user), 'level', lv);
end $$;

create or replace function public.wear_medals(p_ids text[])
returns text[] language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); m jsonb; ok text[] := '{}'; i text;
begin
  if coalesce(array_length(p_ids, 1), 0) > 5 then raise exception 'you can wear up to 5 medals'; end if;
  m := user_medals(me)->'medals';
  foreach i in array coalesce(p_ids, '{}') loop
    if exists (select 1 from jsonb_array_elements(m) e where e->>'id' = i and (e->>'stars')::int > 0) and not i = any(ok) then ok := ok || i;
    else raise exception 'you have not won that medal yet'; end if;
  end loop;
  update profiles set medals_worn = ok where id = me;
  return ok;
end $$;
revoke all on function public.user_medals(uuid), public.wear_medals(text[]) from public, anon;
grant execute on function public.user_medals(uuid), public.wear_medals(text[]) to authenticated;
