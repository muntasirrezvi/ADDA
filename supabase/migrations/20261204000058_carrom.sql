-- Carrom: a 1 vs 1 party game inside a room. Free to play (no coins at stake).
-- The player whose turn it is runs the shot physics on their phone and sends the result; the server checks it,
-- applies the rules (own coin = shoot again, striker in a pocket = foul) and everyone replays the same shot.

create table if not exists public.carrom_games (
  id bigint generated always as identity primary key,
  room_id bigint not null references public.rooms(id) on delete cascade,
  host_id uuid not null references public.profiles(id) on delete cascade,
  players uuid[] not null default '{}',
  status text not null default 'waiting' check (status in ('waiting', 'playing', 'done', 'cancelled')),
  state jsonb not null default '{}',
  winner uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists carrom_games_room on public.carrom_games(room_id, id desc);
alter table public.carrom_games enable row level security;
revoke all on public.carrom_games from anon, authenticated;
grant select on public.carrom_games to authenticated;
do $$ begin
  create policy carrom_games_read on public.carrom_games for select to authenticated using (true);
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.carrom_games;
exception when others then null; end $$;

-- starting layout: queen in the middle, 6 coins around it, 12 in the outer ring (9 white, 9 black)
create or replace function public._carrom_rack() returns jsonb
language plpgsql immutable as $$
declare r numeric := 0.0225; c jsonb := jsonb_build_array(jsonb_build_object('i', 0, 'c', 'q', 'x', 0.5, 'y', 0.5)); n int := 1; a numeric;
begin
  for k in 0 .. 5 loop
    a := k * pi() / 3;
    c := c || jsonb_build_object('i', n, 'c', case when k % 2 = 0 then 'w' else 'b' end,
                                 'x', round((0.5 + 2.04 * r * cos(a))::numeric, 5), 'y', round((0.5 + 2.04 * r * sin(a))::numeric, 5));
    n := n + 1;
  end loop;
  for k in 0 .. 11 loop
    a := k * pi() / 6 + pi() / 12;
    c := c || jsonb_build_object('i', n, 'c', case when k % 2 = 0 then 'b' else 'w' end,
                                 'x', round((0.5 + 4.1 * r * cos(a))::numeric, 5), 'y', round((0.5 + 4.1 * r * sin(a))::numeric, 5));
    n := n + 1;
  end loop;
  return c;
end $$;

create or replace function public.carrom_create(p_room bigint)
returns public.carrom_games language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g carrom_games;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _room_member(p_room, me) then raise exception 'join the room first'; end if;
  if exists (select 1 from carrom_games where room_id = p_room and status in ('waiting', 'playing') and updated_at > now() - interval '10 minutes') then
    raise exception 'a carrom game is already open in this room';
  end if;
  insert into carrom_games(room_id, host_id, players) values (p_room, me, array[me]) returning * into g;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'opened Carrom 🎯 — tap to join');
  return g;
end $$;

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
  update carrom_games set players = players || me, status = 'playing', updated_at = now(),
         state = jsonb_build_object('coins', _carrom_rack(), 'score', jsonb_build_array(0, 0), 'queen', null,
                                    'turn', 0, 'seq', 0, 'last', null)
   where id = p_id returning * into g;
  return g;
end $$;

create or replace function public._carrom_win(g carrom_games, p_winner uuid, p_extra jsonb default '{}')
returns public.carrom_games language plpgsql security definer set search_path = public as $$
begin
  update carrom_games set status = 'done', winner = p_winner, updated_at = now(), state = state || p_extra
   where id = g.id returning * into g;
  insert into room_messages(room_id, user_id, kind, body) values (g.room_id, p_winner, 'system', 'won Carrom 🎯🏆');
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
    return g;
  end if;
  if g.status <> 'playing' then return g; end if;
  select p into other from unnest(g.players) p where p <> me limit 1;
  return _carrom_win(g, other, jsonb_build_object('forfeit', me));
end $$;

-- p_move: {action: 'shot', seq, sx, ang, pow, coins: [{i,x,y}...] (coins still on the board), potted: [ids], foul: bool}
--      or {action: 'timeout'}  (the other player has not shot for 40 s: their turn is skipped)
create or replace function public.carrom_move(p_id bigint, p_move jsonb)
returns public.carrom_games language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); g carrom_games; st jsonb; idx int; turn int; mine text; theirs text;
  prev jsonb; potted jsonb; foul boolean; own int := 0; opp int := 0; q boolean := false;
  score jsonb; queen jsonb; coins jsonb := '[]'; e jsonb; pc jsonb; x numeric; y numeric; back jsonb; again boolean;
begin
  select * into g from carrom_games where id = p_id for update;
  if not found then raise exception 'game not found'; end if;
  if g.status <> 'playing' then raise exception 'this game is not running'; end if;
  idx := array_position(g.players, me) - 1;
  if idx is null then raise exception 'you are not playing in this game'; end if;
  st := g.state; turn := (st->>'turn')::int;

  if p_move->>'action' = 'timeout' then
    if turn = idx then raise exception 'it is your turn'; end if;
    if g.updated_at > now() - interval '40 seconds' then raise exception 'give them a moment'; end if;
    update carrom_games set updated_at = now(), state = state || jsonb_build_object('turn', idx, 'seq', (st->>'seq')::int + 1, 'last', null)
     where id = p_id returning * into g;
    return g;
  end if;

  if turn <> idx then raise exception 'not your turn'; end if;
  if (p_move->>'seq')::int is distinct from (st->>'seq')::int then raise exception 'the board changed — try again'; end if;
  mine := case idx when 0 then 'w' else 'b' end; theirs := case idx when 0 then 'b' else 'w' end;
  prev := st->'coins';
  potted := coalesce(p_move->'potted', '[]'::jsonb);
  foul := coalesce((p_move->>'foul')::boolean, false);

  -- every potted coin must have been on the board; every coin left must be a coin that was there
  for pc in select * from jsonb_array_elements(potted) loop
    if not exists (select 1 from jsonb_array_elements(prev) c where (c->>'i')::int = (pc #>> '{}')::int) then raise exception 'bad shot'; end if;
  end loop;
  for e in select * from jsonb_array_elements(prev) loop
    if potted @> to_jsonb((e->>'i')::int) then
      if e->>'c' = mine then own := own + 1; elsif e->>'c' = theirs then opp := opp + 1; else q := true; end if;
      continue;
    end if;
    select c into pc from jsonb_array_elements(coalesce(p_move->'coins', '[]'::jsonb)) c where (c->>'i')::int = (e->>'i')::int limit 1;
    if pc is null then raise exception 'bad shot'; end if;
    x := least(0.98, greatest(0.02, (pc->>'x')::numeric)); y := least(0.98, greatest(0.02, (pc->>'y')::numeric));
    coins := coins || jsonb_build_object('i', (e->>'i')::int, 'c', e->>'c', 'x', round(x, 5), 'y', round(y, 5));
  end loop;

  score := st->'score';
  queen := st->'queen';
  score := jsonb_set(score, array[(1 - idx)::text], to_jsonb((score->>(1 - idx))::int + opp));
  if foul then
    -- striker went in: no points this shot; one of your coins comes back to the middle
    if q then coins := coins || jsonb_build_object('i', 0, 'c', 'q', 'x', 0.5, 'y', 0.5); end if;
    select c into back from jsonb_array_elements(prev) c where c->>'c' = mine and potted @> to_jsonb((c->>'i')::int) limit 1;
    if back is not null then
      coins := coins || jsonb_build_object('i', (back->>'i')::int, 'c', mine, 'x', 0.5, 'y', case when q then 0.548 else 0.5 end);
    elsif (score->>idx)::int > 0 then
      score := jsonb_set(score, array[idx::text], to_jsonb((score->>idx)::int - 1));
      coins := coins || jsonb_build_object('i', 100 + (st->>'seq')::int, 'c', mine, 'x', 0.548, 'y', 0.5);
    end if;
    again := false;
  else
    score := jsonb_set(score, array[idx::text], to_jsonb((score->>idx)::int + own));
    if q then queen := to_jsonb(idx); end if;
    again := own > 0 or q;
  end if;

  update carrom_games set updated_at = now(), state = state || jsonb_build_object(
           'coins', coins, 'score', score, 'queen', queen,
           'turn', case when again then idx else 1 - idx end, 'seq', (st->>'seq')::int + 1,
           'last', jsonb_build_object('seq', (st->>'seq')::int, 'by', idx, 'sx', (p_move->>'sx')::numeric, 'ang', (p_move->>'ang')::numeric,
                                      'pow', (p_move->>'pow')::numeric, 'from', prev, 'potted', potted, 'foul', foul))
   where id = p_id returning * into g;

  -- all 9 of a colour in: that player wins (pocketing the queen breaks a tie of 9 each)
  if (score->>idx)::int >= 9 then return _carrom_win(g, me); end if;
  if (score->>(1 - idx))::int >= 9 then return _carrom_win(g, g.players[2 - idx]); end if;
  return g;
end $$;

create or replace function public.carrom_tidy(p_room bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  update carrom_games set status = 'cancelled', updated_at = now()
   where room_id = p_room and status = 'waiting' and updated_at < now() - interval '10 minutes';
  update carrom_games set status = 'cancelled', updated_at = now()
   where room_id = p_room and status = 'playing' and updated_at < now() - interval '15 minutes';
end $$;

revoke all on function public._carrom_rack(), public._carrom_win(public.carrom_games, uuid, jsonb) from public, anon, authenticated;
revoke all on function public.carrom_create(bigint), public.carrom_join(bigint), public.carrom_leave(bigint),
                       public.carrom_move(bigint, jsonb), public.carrom_tidy(bigint) from public, anon;
grant execute on function public.carrom_create(bigint), public.carrom_join(bigint), public.carrom_leave(bigint),
                          public.carrom_move(bigint, jsonb), public.carrom_tidy(bigint) to authenticated;
