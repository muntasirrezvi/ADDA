-- Carrom with coins at stake.
-- * Shots are worked out on the server (edge function carrom-shot): the phone only sends where the striker
--   stands and how fast it goes; the server runs the physics and saves the board. Phones replay the same shot.
-- * Both stakes are taken when the game starts and held until the end (escrow); the winner gets both minus a fee.
-- * Every turn has a timer. Miss 3 turns in a row and you lose. A table nobody plays is settled by carrom_tidy.
-- * Queen must be covered: pocket one of your own coins in the same shot or the next one, or the queen goes back.
-- * Admins see pairs of players who keep playing each other with one side always losing (coin passing).

insert into public.app_settings(key, value) values
  ('carrom_bets', '[0, 1000, 5000, 10000, 50000]'),
  ('carrom_fee_pct', '0.05'),
  ('carrom_daily_max', '200000'),
  ('carrom_turn_seconds', '20'),
  ('carrom_bets_enabled', 'true')
on conflict (key) do nothing;

alter table public.carrom_games add column if not exists bet bigint not null default 0;
alter table public.carrom_games add column if not exists settled boolean not null default false;
create index if not exists carrom_games_bets on public.carrom_games(created_at) where bet > 0;

-- when the current turn runs out (epoch seconds): after the last shot has finished playing on the phones, plus the turn time
create or replace function public._carrom_until(p_anim_ms numeric default 0)
returns numeric language sql stable security definer set search_path = public as $$
  select round((extract(epoch from now()) + least(15000, greatest(0, coalesce(p_anim_ms, 0))) / 1000.0 + setting_num('carrom_turn_seconds', 20))::numeric, 3)
$$;

create or replace function public._carrom_left(g carrom_games)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((g.state->>'until')::numeric, extract(epoch from g.updated_at) + setting_num('carrom_turn_seconds', 20)) - extract(epoch from now())
$$;

-- what the app shows before opening a table
create or replace function public.carrom_info()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); used bigint;
begin
  select coalesce(sum(bet), 0) into used from game_daily where user_id = me and game = 'carrom' and day = _game_day();
  return jsonb_build_object(
    'bets', case when coalesce(setting('carrom_bets_enabled'), 'true'::jsonb) = 'true'::jsonb then coalesce(setting('carrom_bets'), '[0]'::jsonb) else '[0]'::jsonb end,
    'fee', setting_num('carrom_fee_pct', 0.05),
    'daily_max', setting_num('carrom_daily_max', 200000),
    'daily_left', greatest(0, setting_num('carrom_daily_max', 200000) - used),
    'turn_seconds', setting_num('carrom_turn_seconds', 20));
end $$;

-- takes the stake for one player (checks: games allowed, 18+, allowed amount, daily limit, enough coins)
create or replace function public._carrom_stake(p_user uuid, p_bet bigint, p_game bigint)
returns void language plpgsql security definer set search_path = public as $$
declare used bigint;
begin
  if p_bet <= 0 then return; end if;
  perform _game_check(p_user);
  if coalesce(setting('carrom_bets_enabled'), 'true'::jsonb) <> 'true'::jsonb then raise exception 'carrom with coins is switched off right now'; end if;
  select coalesce(sum(bet), 0) into used from game_daily where user_id = p_user and game = 'carrom' and day = _game_day();
  if used + p_bet > setting_num('carrom_daily_max', 200000) then
    raise exception 'daily carrom limit reached (% coins a day)', setting_num('carrom_daily_max', 200000);
  end if;
  perform _take_bet(p_user, p_bet, 'carrom', jsonb_build_object('game', p_game));
end $$;

create or replace function public._carrom_refund(g carrom_games)
returns void language plpgsql security definer set search_path = public as $$
declare p uuid;
begin
  if g.bet <= 0 or g.settled then return; end if;
  foreach p in array g.players loop
    perform _wallet_add(p, g.bet, 0, 'game_refund', 'carrom', jsonb_build_object('game', g.id));
    perform _game_track(p, 'carrom', 0, g.bet);
  end loop;
  update carrom_games set settled = true where id = g.id;
end $$;

create or replace function public.carrom_open(p_room bigint, p_bet bigint default 0)
returns public.carrom_games language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g carrom_games; bet bigint := coalesce(p_bet, 0);
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _room_member(p_room, me) then raise exception 'join the room first'; end if;
  if not ((carrom_info()->'bets') @> to_jsonb(bet)) then raise exception 'pick one of the stakes shown'; end if;
  perform carrom_tidy(p_room);
  if exists (select 1 from carrom_games where room_id = p_room and status in ('waiting', 'playing')) then
    raise exception 'a carrom game is already open in this room';
  end if;
  insert into carrom_games(room_id, host_id, players, bet) values (p_room, me, array[me], bet) returning * into g;
  perform _carrom_stake(me, bet, g.id);
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system',
    case when bet > 0 then format('opened Carrom 🎯 for %s coins — tap to join', bet) else 'opened Carrom 🎯 — tap to join' end);
  return g;
end $$;

-- the old way to open a table (older apps): always free
create or replace function public.carrom_create(p_room bigint)
returns public.carrom_games language sql security definer set search_path = public as $$
  select carrom_open(p_room, 0)
$$;

create or replace function public.carrom_join(p_id bigint)
returns public.carrom_games language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g carrom_games;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into g from carrom_games where id = p_id for update;
  if not found then raise exception 'game not found'; end if;
  if not _room_member(g.room_id, me) then raise exception 'join the room first'; end if;
  if me = any(g.players) then return g; end if;
  if g.status <> 'waiting' then raise exception 'this game has already started'; end if;
  perform _carrom_stake(me, g.bet, g.id);
  update carrom_games set players = players || me, status = 'playing', updated_at = now(),
         state = jsonb_build_object('coins', _carrom_rack(), 'score', jsonb_build_array(0, 0), 'queen', null, 'qpend', null,
                                    'misses', jsonb_build_array(0, 0), 'turn', 0, 'seq', 0, 'last', null, 'until', _carrom_until(0))
   where id = p_id returning * into g;
  insert into room_messages(room_id, user_id, kind, body) values (g.room_id, me, 'system',
    case when g.bet > 0 then format('joined Carrom 🎯 — %s coins each, winner takes the pot', g.bet) else 'joined Carrom 🎯' end);
  return g;
end $$;

-- ends a running game and pays the winner (both stakes minus the fee)
create or replace function public._carrom_win(g carrom_games, p_winner uuid, p_extra jsonb default '{}')
returns public.carrom_games language plpgsql security definer set search_path = public as $$
declare pot bigint;
begin
  update carrom_games set status = 'done', winner = p_winner, updated_at = now(), state = state || p_extra
   where id = g.id and status = 'playing' returning * into g;
  if not found then
    select * into g from carrom_games where id = g.id;
    return g;
  end if;
  if g.bet > 0 and not g.settled then
    pot := floor(g.bet * 2 * (1 - setting_num('carrom_fee_pct', 0.05)));
    perform _wallet_add(p_winner, pot, 0, 'game_win', 'carrom', jsonb_build_object('game', g.id, 'bet', g.bet));
    perform _game_track(p_winner, 'carrom', 0, pot);
    update carrom_games set settled = true, state = state || jsonb_build_object('pot', pot) where id = g.id returning * into g;
    insert into room_messages(room_id, user_id, kind, body) values (g.room_id, p_winner, 'system', format('won Carrom 🎯🏆 +%s coins', pot));
  else
    insert into room_messages(room_id, user_id, kind, body) values (g.room_id, p_winner, 'system', 'won Carrom 🎯🏆');
  end if;
  return g;
end $$;

create or replace function public.carrom_leave(p_id bigint)
returns public.carrom_games language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g carrom_games; other uuid;
begin
  select * into g from carrom_games where id = p_id for update;
  if not found then raise exception 'game not found'; end if;
  if not (me = any(g.players)) then raise exception 'you are not in this game'; end if;
  if g.status = 'waiting' then
    update carrom_games set status = 'cancelled', updated_at = now() where id = p_id returning * into g;
    perform _carrom_refund(g);
    select * into g from carrom_games where id = p_id;
    return g;
  end if;
  if g.status <> 'playing' then return g; end if;
  select p into other from unnest(g.players) p where p <> me limit 1;
  return _carrom_win(g, other, jsonb_build_object('forfeit', me));
end $$;

-- the player whose turn it is has run out of time: the turn passes; 3 missed turns in a row lose the game
create or replace function public._carrom_timeout(g carrom_games)
returns public.carrom_games language plpgsql security definer set search_path = public as $$
declare st jsonb := g.state; turn int := (g.state->>'turn')::int; misses jsonb; n int; coins jsonb;
begin
  misses := coalesce(st->'misses', jsonb_build_array(0, 0));
  n := (misses->>turn)::int + 1;
  misses := jsonb_set(misses, array[turn::text], to_jsonb(n));
  if n >= 3 then
    update carrom_games set state = state || jsonb_build_object('misses', misses) where id = g.id returning * into g;
    return _carrom_win(g, g.players[2 - turn], jsonb_build_object('forfeit', g.players[turn + 1], 'why', 'time'));
  end if;
  coins := st->'coins';
  -- a queen waiting to be covered goes back to the middle
  if (st->>'qpend')::int = turn then coins := coins || jsonb_build_object('i', 0, 'c', 'q', 'x', 0.5, 'y', 0.5); end if;
  update carrom_games set updated_at = now(), state = state || jsonb_build_object(
           'coins', coins, 'qpend', case when (st->>'qpend')::int = turn then null else st->'qpend' end,
           'misses', misses, 'turn', 1 - turn, 'seq', (st->>'seq')::int + 1, 'last', null, 'until', _carrom_until(0))
   where id = g.id returning * into g;
  return g;
end $$;

-- p_move: {action: 'timeout'} — the other player's time is up (their app may be closed)
-- Shots go through the carrom-shot edge function; older apps are asked to update.
create or replace function public.carrom_move(p_id bigint, p_move jsonb)
returns public.carrom_games language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g carrom_games; idx int;
begin
  select * into g from carrom_games where id = p_id for update;
  if not found then raise exception 'game not found'; end if;
  if g.status <> 'playing' then raise exception 'this game is not running'; end if;
  idx := array_position(g.players, me) - 1;
  if idx is null then raise exception 'you are not playing in this game'; end if;
  if p_move->>'action' = 'timeout' then
    if (g.state->>'turn')::int = idx then raise exception 'it is your turn'; end if;
    if _carrom_left(g) > 0 then raise exception 'give them a moment'; end if;
    return _carrom_timeout(g);
  end if;
  raise exception 'please update the app to play Carrom';
end $$;

-- applies a shot the server has worked out (only the edge function can call this)
-- p_move: {seq, sx, vx, vy, ms (how long the shot plays), coins: [{i,x,y}] left on the board, potted: [ids], foul}
create or replace function public._carrom_shot(p_id bigint, p_user uuid, p_move jsonb)
returns public.carrom_games language plpgsql security definer set search_path = public as $$
declare
  g carrom_games; st jsonb; idx int; turn int; mine text; theirs text; seq int;
  prev jsonb; potted jsonb; foul boolean; own int := 0; opp int := 0; q boolean := false;
  score jsonb; queen jsonb; qpend jsonb; coins jsonb := '[]'; e jsonb; pc jsonb; back jsonb; again boolean := false;
  misses jsonb; note text := null;
begin
  select * into g from carrom_games where id = p_id for update;
  if not found then raise exception 'game not found'; end if;
  if g.status <> 'playing' then raise exception 'this game is not running'; end if;
  idx := array_position(g.players, p_user) - 1;
  if idx is null then raise exception 'you are not playing in this game'; end if;
  st := g.state; turn := (st->>'turn')::int; seq := (st->>'seq')::int;
  if turn <> idx then raise exception 'not your turn'; end if;
  if (p_move->>'seq')::int is distinct from seq then raise exception 'the board changed — try again'; end if;
  if _carrom_left(g) < -3 then raise exception 'time is up for this turn'; end if;

  mine := case idx when 0 then 'w' else 'b' end; theirs := case idx when 0 then 'b' else 'w' end;
  prev := st->'coins';
  potted := coalesce(p_move->'potted', '[]'::jsonb);
  foul := coalesce((p_move->>'foul')::boolean, false);
  for e in select * from jsonb_array_elements(prev) loop
    if potted @> to_jsonb((e->>'i')::int) then
      if e->>'c' = mine then own := own + 1; elsif e->>'c' = theirs then opp := opp + 1; else q := true; end if;
      continue;
    end if;
    select c into pc from jsonb_array_elements(coalesce(p_move->'coins', '[]'::jsonb)) c where (c->>'i')::int = (e->>'i')::int limit 1;
    if pc is null then raise exception 'bad shot'; end if;
    coins := coins || jsonb_build_object('i', (e->>'i')::int, 'c', e->>'c',
                                         'x', round(least(0.98, greatest(0.02, (pc->>'x')::numeric)), 5),
                                         'y', round(least(0.98, greatest(0.02, (pc->>'y')::numeric)), 5));
  end loop;

  score := st->'score'; queen := st->'queen'; qpend := st->'qpend';
  if jsonb_typeof(queen) = 'null' then queen := null; end if;
  if jsonb_typeof(qpend) = 'null' then qpend := null; end if;
  -- the other player's coins always count for them
  score := jsonb_set(score, array[(1 - idx)::text], to_jsonb((score->>(1 - idx))::int + opp));

  if foul then
    -- striker in a pocket: no points this shot, the queen (if any) goes back, and one of your coins goes back
    if q or qpend = to_jsonb(idx) then coins := coins || jsonb_build_object('i', 0, 'c', 'q', 'x', 0.5, 'y', 0.5); qpend := null; end if;
    select c into back from jsonb_array_elements(prev) c where c->>'c' = mine and potted @> to_jsonb((c->>'i')::int) limit 1;
    if back is not null then
      coins := coins || jsonb_build_object('i', (back->>'i')::int, 'c', mine, 'x', 0.5, 'y', 0.548);
    elsif (score->>idx)::int > 0 then
      score := jsonb_set(score, array[idx::text], to_jsonb((score->>idx)::int - 1));
      coins := coins || jsonb_build_object('i', 100 + seq, 'c', mine, 'x', 0.548, 'y', 0.5);
    end if;
    note := 'foul';
  else
    score := jsonb_set(score, array[idx::text], to_jsonb((score->>idx)::int + own));
    if q then
      if own > 0 then queen := to_jsonb(idx); note := 'queen covered';
      else qpend := to_jsonb(idx); note := 'cover the queen'; end if;
    elsif qpend = to_jsonb(idx) then
      if own > 0 then queen := to_jsonb(idx); note := 'queen covered';
      else coins := coins || jsonb_build_object('i', 0, 'c', 'q', 'x', 0.5, 'y', 0.5); note := 'queen back'; end if;
      qpend := null;
    end if;
    again := own > 0 or q;
  end if;

  -- the last coin of a colour can only go in after the queen is covered; otherwise it comes back to the middle
  for k in 0 .. 1 loop
    if (score->>k)::int >= 9 and queen is null then
      score := jsonb_set(score, array[k::text], to_jsonb(8));
      coins := coins || jsonb_build_object('i', 200 + seq * 2 + k, 'c', case k when 0 then 'w' else 'b' end, 'x', 0.5, 'y', 0.452);
      if k = idx then again := false; end if;
      note := 'cover the queen before your last coin';
    end if;
  end loop;

  misses := jsonb_set(coalesce(st->'misses', jsonb_build_array(0, 0)), array[idx::text], to_jsonb(0));
  update carrom_games set updated_at = now(), state = state || jsonb_build_object(
           'coins', coins, 'score', score, 'queen', queen, 'qpend', qpend, 'misses', misses, 'until', _carrom_until((p_move->>'ms')::numeric),
           'turn', case when again then idx else 1 - idx end, 'seq', seq + 1,
           'last', jsonb_build_object('seq', seq, 'by', idx, 'sx', (p_move->>'sx')::numeric, 'vx', (p_move->>'vx')::numeric,
                                      'vy', (p_move->>'vy')::numeric, 'from', prev, 'potted', potted, 'foul', foul, 'note', note))
   where id = p_id returning * into g;

  if (score->>idx)::int >= 9 then return _carrom_win(g, p_user); end if;
  if (score->>(1 - idx))::int >= 9 then return _carrom_win(g, g.players[2 - idx]); end if;
  return g;
end $$;

-- clean up: tables nobody joined (stake back), and games where the player to shoot is gone
create or replace function public.carrom_tidy(p_room bigint)
returns void language plpgsql security definer set search_path = public as $$
declare g carrom_games; t numeric := setting_num('carrom_turn_seconds', 20);
begin
  for g in select * from carrom_games where room_id = p_room and status = 'waiting' and updated_at < now() - interval '10 minutes' for update skip locked loop
    update carrom_games set status = 'cancelled', updated_at = now() where id = g.id returning * into g;
    perform _carrom_refund(g);
  end loop;
  -- nobody pressed for the timeouts: the player who had to shoot has missed every turn since
  for g in select * from carrom_games where room_id = p_room and status = 'playing' and updated_at < now() - make_interval(secs => t + 5) for update skip locked loop
    continue when _carrom_left(g) > -(t * 2 + 10);
    perform _carrom_win(g, g.players[2 - (g.state->>'turn')::int], jsonb_build_object('forfeit', g.players[(g.state->>'turn')::int + 1], 'why', 'gone'));
  end loop;
end $$;

-- admin: pairs who keep playing each other for coins with one side nearly always winning (coin passing)
create or replace function public.admin_carrom_flags(p_days int default 7)
returns table (winner uuid, winner_name text, loser uuid, loser_name text, games int, won int, coins bigint)
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'admins only'; end if;
  return query
  with x as (
    select c.winner w, (select p from unnest(c.players) p where p <> c.winner limit 1) l, c.bet
      from carrom_games c
     where c.bet > 0 and c.status = 'done' and c.winner is not null and c.created_at > now() - make_interval(days => p_days)
  ), pairs as (
    select least(w, l) a, greatest(w, l) b, count(*) n from x group by 1, 2 having count(*) >= 5
  )
  select x.w, pw.username, x.l, pl.username, p.n::int, count(*)::int, sum(x.bet)::bigint
    from pairs p join x on least(x.w, x.l) = p.a and greatest(x.w, x.l) = p.b
    join profiles pw on pw.id = x.w join profiles pl on pl.id = x.l
   group by x.w, pw.username, x.l, pl.username, p.n
  having count(*)::numeric / p.n >= 0.8
   order by 7 desc;
end $$;

alter function public._carrom_rack() set search_path = public;
revoke all on function public._carrom_until(numeric), public._carrom_left(public.carrom_games), public._carrom_stake(uuid, bigint, bigint), public._carrom_refund(public.carrom_games),
                       public._carrom_timeout(public.carrom_games), public._carrom_win(public.carrom_games, uuid, jsonb),
                       public._carrom_shot(bigint, uuid, jsonb) from public, anon, authenticated;
grant execute on function public._carrom_shot(bigint, uuid, jsonb) to service_role;
revoke all on function public.carrom_info(), public.carrom_open(bigint, bigint), public.admin_carrom_flags(int) from public, anon;
grant execute on function public.carrom_info(), public.carrom_open(bigint, bigint), public.admin_carrom_flags(int) to authenticated;
