-- 1. Game reward chests open by themselves: reach the target (5M, 50M …) and the coins are added at once.
-- 2. Lucky bags are worldwide: any active user can grab from anywhere, no need to be in the room.
-- 3. PK battles: team PK (left seats red vs right seats blue) or 1 vs 1, with a live state for the PK bar.

-- ---------------------------------------------------------------- 1. auto-collected game chests
create or replace function public._game_track(p_user uuid, p_game text, p_bet bigint, p_win bigint)
returns void language plpgsql security definer set search_path = public as $$
declare total bigint; lv bigint[] := _chest_levels(); i int; reward bigint;
begin
  insert into game_daily(user_id, game, day, bet, win) values (p_user, p_game, _game_day(), p_bet, p_win)
  on conflict (user_id, game, day) do update set bet = game_daily.bet + excluded.bet, win = game_daily.win + excluded.win
  returning bet into total;
  if p_bet <= 0 then return; end if;
  for i in 1..array_length(lv, 1) loop
    exit when total < lv[i];
    reward := floor(lv[i] * setting_num('chest_reward_pct', 0.01));
    insert into game_chests(user_id, game, day, level, reward) values (p_user, p_game, _game_day(), i, reward)
    on conflict do nothing;
    if found then
      perform _wallet_add(p_user, reward, 0, 'game_chest', p_game, jsonb_build_object('level', i, 'auto', true));
    end if;
  end loop;
end $$;
revoke all on function public._game_track(uuid, text, bigint, bigint) from public, anon, authenticated;

-- the wallet returned after a bet already includes any chest that just opened
create or replace function public._take_bet(p_user uuid, p_amount bigint, p_game text, p_meta jsonb default '{}')
returns wallets language plpgsql security definer set search_path = public as $$
declare w wallets;
begin
  if p_amount is null or p_amount < setting_num('min_bet', 1000) then raise exception 'minimum bet is % coins', setting_num('min_bet', 1000); end if;
  select * into w from wallets where user_id = p_user for update;
  if w.coins < p_amount then raise exception 'insufficient coins'; end if;
  perform _wallet_add(p_user, -p_amount, 0, 'game_bet', p_game, p_meta);
  perform _game_track(p_user, p_game, p_amount, 0);
  select * into w from wallets where user_id = p_user;
  return w;
end $$;
revoke all on function public._take_bet(uuid, bigint, text, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------- 2. worldwide lucky bags
create or replace function public.luckybag_grab(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games; amt bigint; left_c int; left_t bigint; mx bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into g from room_games where id = p_id and kind = 'luckybag' for update;
  if not found then raise exception 'lucky bag not found'; end if;
  if exists (select 1 from luckybag_grabs where game_id = p_id and user_id = me) then
    return jsonb_build_object('amount', (select amount from luckybag_grabs where game_id = p_id and user_id = me), 'again', true);
  end if;
  if g.status <> 'playing' or g.ends_at < now() then raise exception 'this lucky bag is empty'; end if;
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

-- ---------------------------------------------------------------- 3. PK
-- team PK: seats in the left two columns are red, right two columns blue (host seat not in a team)
create or replace function public.pk_start(p_room bigint, p_mode text, p_minutes int, p_a uuid default null, p_b uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); red uuid[]; blue uuid[]; g room_games; mins int := least(15, greatest(1, coalesce(p_minutes, 3)));
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _room_staff(p_room, me) then raise exception 'only the room owner or an admin can start a PK'; end if;
  if exists (select 1 from room_games where room_id = p_room and kind = 'pk' and status = 'playing' and ends_at > now()) then
    raise exception 'a PK is already running';
  end if;
  if p_mode = 'team' then
    select array_agg(user_id) filter (where (seat - 1) % 4 < 2), array_agg(user_id) filter (where (seat - 1) % 4 >= 2)
      into red, blue from room_seats where room_id = p_room and seat > 0 and user_id is not null;
    if coalesce(array_length(red, 1), 0) = 0 or coalesce(array_length(blue, 1), 0) = 0 then
      raise exception 'both sides need at least one person on the mic (left seats red, right seats blue)';
    end if;
  elsif p_mode = 'solo' then
    if p_a is null or p_b is null or p_a = p_b then raise exception 'pick two different people on the mic'; end if;
    if (select count(*) from room_seats where room_id = p_room and user_id in (p_a, p_b)) < 2 then raise exception 'both people must be on the mic'; end if;
    red := array[p_a]; blue := array[p_b];
  else
    raise exception 'unknown PK mode';
  end if;
  insert into room_games(room_id, kind, host_id, players, max_players, status, state, ends_at)
    values (p_room, 'pk', me, red || blue, coalesce(array_length(red || blue, 1), 2), 'playing',
            jsonb_build_object('mode', p_mode, 'minutes', mins, 'red', to_jsonb(red), 'blue', to_jsonb(blue)),
            now() + make_interval(mins => mins))
    returning * into g;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system',
    case when p_mode = 'team' then 'started a team PK ⚔️ red vs blue — send gifts to your team!' else 'started a PK battle ⚔️ send gifts to vote!' end);
  return to_jsonb(g);
end $$;

-- live PK for the room: scores per side, top gifters, time left; finishes the battle when time is up
create or replace function public.pk_state(p_room bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare g room_games; red uuid[]; blue uuid[]; rs bigint; bs bigint; win text; t1 timestamptz;
begin
  select * into g from room_games where room_id = p_room and kind = 'pk'
     and (status = 'playing' or (status = 'done' and coalesce(ends_at, updated_at) > now() - interval '12 seconds'))
   order by id desc limit 1;
  if not found then return null; end if;
  if g.state ? 'red' then
    select array_agg(x::uuid) into red from jsonb_array_elements_text(g.state->'red') x;
    select array_agg(x::uuid) into blue from jsonb_array_elements_text(g.state->'blue') x;
  else
    red := g.players[1:1]; blue := g.players[2:2];
  end if;
  t1 := least(now(), g.ends_at);
  select coalesce(sum(total) filter (where receiver_id = any(red)), 0), coalesce(sum(total) filter (where receiver_id = any(blue)), 0)
    into rs, bs from gift_events where room_id = p_room and created_at between g.created_at and t1;
  win := case when rs > bs then 'red' when bs > rs then 'blue' else 'draw' end;
  if g.status = 'playing' and g.ends_at <= now() then
    update room_games set status = 'done', updated_at = now(),
           winner = case when win = 'red' and array_length(red, 1) = 1 then red[1] when win = 'blue' and array_length(blue, 1) = 1 then blue[1] end,
           state = state || jsonb_build_object('winner_team', win, 'red_score', rs, 'blue_score', bs)
     where id = g.id and status = 'playing' returning * into g;
    if found then
      insert into room_messages(room_id, user_id, kind, body) values (p_room, g.host_id, 'system',
        case win when 'draw' then 'PK ended in a draw 🤝' when 'red' then 'PK over — RED side wins 🏆 ' || rs || ' vs ' || bs
                 else 'PK over — BLUE side wins 🏆 ' || bs || ' vs ' || rs end);
    end if;
  end if;
  return jsonb_build_object(
    'id', g.id, 'mode', coalesce(g.state->>'mode', 'solo'), 'status', g.status, 'ends_at', g.ends_at, 'now', now(),
    'red', jsonb_build_object('score', rs, 'users', to_jsonb(red)),
    'blue', jsonb_build_object('score', bs, 'users', to_jsonb(blue)),
    'winner', case when g.status = 'done' then win end,
    'top', coalesce((select jsonb_agg(jsonb_build_object('user_id', s.sender_id, 'side', s.side, 'total', s.t) order by s.t desc)
       from (select sender_id, case when receiver_id = any(red) then 'red' else 'blue' end side, sum(total) t
               from gift_events where room_id = p_room and created_at between g.created_at and t1
                and (receiver_id = any(red) or receiver_id = any(blue))
              group by 1, 2 order by 3 desc limit 6) s), '[]'::jsonb));
end $$;

create or replace function public.pk_stop(p_room bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not _room_staff(p_room, auth.uid()) then raise exception 'only the room owner or an admin can stop a PK'; end if;
  update room_games set ends_at = now() where room_id = p_room and kind = 'pk' and status = 'playing';
  perform pk_state(p_room);
end $$;

revoke all on function public.pk_start(bigint, text, int, uuid, uuid), public.pk_state(bigint), public.pk_stop(bigint) from public, anon;
grant execute on function public.pk_start(bigint, text, int, uuid, uuid), public.pk_state(bigint), public.pk_stop(bigint) to authenticated;
