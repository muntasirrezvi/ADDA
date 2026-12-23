-- Chicken Road: hop lane by lane, cash out any time. Where the car waits is drawn on the server
-- when the bet is placed and is never sent to the player. Coins only, 94% return on every step.
create table if not exists public.chicken_games (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  bet bigint not null,
  level int not null,
  crash_at int not null,          -- the lane (from 0) with the car; = lanes means none
  pos int not null default -1,    -- last lane reached
  status text not null default 'playing' check (status in ('playing', 'cashed', 'hit')),
  win bigint not null default 0,
  created_at timestamptz not null default now()
);
create unique index if not exists chicken_games_one_live on public.chicken_games(user_id) where status = 'playing';
create index if not exists chicken_games_user on public.chicken_games(user_id, id desc);
alter table public.chicken_games enable row level security;
revoke all on public.chicken_games from anon, authenticated;

create or replace function public._chicken_lanes(p_level int) returns int language sql immutable as $$ select (array[20, 18, 15, 12])[p_level + 1] $$;
create or replace function public._chicken_chance(p_level int) returns numeric language sql immutable as $$ select (array[0.86, 0.76, 0.64, 0.48]::numeric[])[p_level + 1] $$;
create or replace function public._chicken_mult(p_level int, p_pos int) returns numeric language sql immutable as $$
  select floor(94 / power(_chicken_chance(p_level), p_pos + 1)) / 100
$$;

create or replace function public._chicken_view(g public.chicken_games) returns jsonb language sql stable set search_path = public as $$
  select jsonb_build_object('id', g.id, 'bet', g.bet, 'level', g.level, 'pos', g.pos, 'status', g.status, 'win', g.win,
    'mult', case when g.pos >= 0 and g.status <> 'hit' then _chicken_mult(g.level, g.pos) else 0 end)
$$;

create or replace function public._chicken_finish(g public.chicken_games, p_status text) returns public.chicken_games
language plpgsql security definer set search_path = public as $$
declare v_win bigint := case when p_status = 'cashed' then floor(g.bet * _chicken_mult(g.level, g.pos)) else 0 end;
begin
  update chicken_games set status = p_status, win = v_win, pos = g.pos where id = g.id returning * into g;
  if v_win > 0 then
    perform _wallet_add(g.user_id, v_win, 0, 'game_win', 'chicken', jsonb_build_object('game', g.id, 'mult', _chicken_mult(g.level, g.pos)));
    perform _game_track(g.user_id, 'chicken', 0, v_win);
  end if;
  insert into game_plays(user_id, game, bet, payout, result) values (g.user_id, 'chicken', g.bet, v_win, jsonb_build_object('level', g.level, 'lane', g.pos + 1, 'status', p_status));
  return g;
end $$;

create or replace function public.chicken_state() returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'game', (select _chicken_view(g) from chicken_games g where g.user_id = auth.uid() and g.status = 'playing'),
    'history', coalesce((select jsonb_agg(jsonb_build_object('mult', case when status = 'cashed' then _chicken_mult(level, pos) else 0 end) order by id desc)
       from (select * from chicken_games where user_id = auth.uid() and status <> 'playing' order by id desc limit 8) h), '[]'::jsonb))
$$;

create or replace function public.chicken_start(p_bet bigint, p_level int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g chicken_games; w wallets; hit int := 0;
begin
  perform _game_check(me);
  if p_level is null or p_level < 0 or p_level > 3 then raise exception 'choose a level'; end if;
  if p_bet > 1000000 then raise exception 'maximum bet is 1000000 coins'; end if;
  if exists (select 1 from chicken_games where user_id = me and status = 'playing') then raise exception 'finish your current game first'; end if;
  w := _take_bet(me, p_bet, 'chicken', jsonb_build_object('level', p_level));
  while hit < _chicken_lanes(p_level) and _rand() < _chicken_chance(p_level) loop hit := hit + 1; end loop;
  insert into chicken_games(user_id, bet, level, crash_at) values (me, p_bet, p_level, hit) returning * into g;
  return jsonb_build_object('game', _chicken_view(g), 'coins', w.coins);
end $$;

create or replace function public.chicken_step(p_game bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g chicken_games;
begin
  select * into g from chicken_games where id = p_game and user_id = me for update;
  if not found or g.status <> 'playing' then raise exception 'this game is over'; end if;
  if g.pos + 1 = g.crash_at and g.crash_at < _chicken_lanes(g.level) then
    g := _chicken_finish(g, 'hit');
  else
    update chicken_games set pos = pos + 1 where id = g.id returning * into g;
    if g.pos = _chicken_lanes(g.level) - 1 then g := _chicken_finish(g, 'cashed'); end if;   -- crossed the road
  end if;
  return jsonb_build_object('game', _chicken_view(g), 'coins', (select coins from wallets where user_id = me));
end $$;

create or replace function public.chicken_cashout(p_game bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g chicken_games;
begin
  select * into g from chicken_games where id = p_game and user_id = me for update;
  if not found or g.status <> 'playing' then raise exception 'this game is over'; end if;
  if g.pos < 0 then raise exception 'cross one lane first'; end if;
  g := _chicken_finish(g, 'cashed');
  return jsonb_build_object('game', _chicken_view(g), 'coins', (select coins from wallets where user_id = me));
end $$;

revoke all on function public._chicken_lanes(int), public._chicken_chance(int), public._chicken_mult(int, int), public._chicken_view(public.chicken_games),
  public._chicken_finish(public.chicken_games, text) from public, anon, authenticated;
revoke all on function public.chicken_state(), public.chicken_start(bigint, int), public.chicken_step(bigint), public.chicken_cashout(bigint) from public, anon;
grant execute on function public.chicken_state(), public.chicken_start(bigint, int), public.chicken_step(bigint), public.chicken_cashout(bigint) to authenticated;
