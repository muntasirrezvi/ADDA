-- Rang Cards played live by up to four people in a room (empty seats are played by the computer).
-- The deck and every hand stay on the server; each player only ever receives their own cards.
-- No coins are involved. Switched on by the Super Admin (feature_online_cards).

alter table public.room_games drop constraint if exists room_games_kind_check;
alter table public.room_games add constraint room_games_kind_check check (kind in ('luckybag','pk','ludo','ttt','rps','bottle','rang'));

create or replace function public._rc_deck() returns jsonb language sql volatile set search_path = public as $$
  select jsonb_agg(jsonb_build_object('c', c, 'v', v) order by gen_random_uuid()) from (
    select c, v from unnest(array['r','y','g','b']) c,
      unnest(array['0','1','1','2','2','3','3','4','4','5','5','6','6','7','7','8','8','9','9','s','s','r','r','d','d']) v
    union all select 'w', w from unnest(array['w','f','w','f','w','f','w','f']) w) d
$$;

create or replace function public._rc_mod(n int) returns int language sql immutable as $$ select ((n % 4) + 4) % 4 $$;

create or replace function public._rc_label(k jsonb) returns text language sql immutable as $$
  select case k->>'v' when 'w' then 'Wild' when 'f' then 'Wild +4' else
    case k->>'c' when 'r' then 'Red' when 'y' then 'Yellow' when 'g' then 'Green' else 'Blue' end || ' ' ||
    case k->>'v' when 's' then 'Skip' when 'r' then 'Reverse' when 'd' then '+2' else k->>'v' end end
$$;

create or replace function public._rc_ok(st jsonb, k jsonb) returns boolean language sql immutable as $$
  select k->>'c' = 'w' or k->>'c' = st->>'cur' or k->>'v' = (st->'disc'->-1)->>'v'
$$;

create or replace function public._rc_take(st jsonb, p int, n int) returns jsonb language plpgsql volatile set search_path = public as $$
declare i int; top jsonb; card jsonb;
begin
  for i in 1 .. n loop
    if jsonb_array_length(st->'draw') = 0 then
      top := st->'disc'->-1;
      st := jsonb_set(st, '{draw}', coalesce((select jsonb_agg(x order by gen_random_uuid())
              from jsonb_array_elements((st->'disc') - -1) x), '[]'));
      st := jsonb_set(st, '{disc}', jsonb_build_array(top));
    end if;
    exit when jsonb_array_length(st->'draw') = 0;
    card := st->'draw'->-1;
    st := jsonb_set(st, '{draw}', (st->'draw') - -1);
    st := jsonb_set(st, array['hands', p::text], (st->'hands'->p) || jsonb_build_array(card));
  end loop;
  return st;
end $$;

-- the most common colour in a hand
create or replace function public._rc_color(h jsonb) returns text language sql volatile set search_path = public as $$
  select c from unnest(array['r','y','g','b']) c
   order by (select count(*) from jsonb_array_elements(h) x where x->>'c' = c) desc, gen_random_uuid() limit 1
$$;

create or replace function public._rc_pick(st jsonb, p int) returns int language plpgsql volatile set search_path = public as $$
declare k jsonb; i int := 0; best int := -1; bs numeric := -1000000000; s numeric; nx int;
begin
  nx := jsonb_array_length(st->'hands'->_rc_mod(p + (st->>'dir')::int));
  for k in select x from jsonb_array_elements(st->'hands'->p) x loop
    if _rc_ok(st, k) then
      if k->>'c' = 'w' then s := case when k->>'v' = 'f' then -8 else -5 end;
      elsif k->>'v' in ('s','r','d') then s := case when nx <= 2 then 6 else 2 end;
      else s := 2 + (k->>'v')::numeric / 10; end if;
      if k->>'c' = st->>'cur' then s := s + .5; end if;
      if s > bs then bs := s; best := i; end if;
    end if;
    i := i + 1;
  end loop;
  return best;
end $$;

create or replace function public._rc_next(st jsonb, step int) returns jsonb language sql immutable as $$
  select st || jsonb_build_object('turn', _rc_mod((st->>'turn')::int + (st->>'dir')::int * step), 'state', 'turn')
$$;

-- play card number idx of seat p
create or replace function public._rc_play(st jsonb, p int, idx int, color text) returns jsonb language plpgsql volatile set search_path = public as $$
declare k jsonb := st->'hands'->p->idx; n int; skip int := 0; who text := st->'names'->>p; msg text; col text;
begin
  st := jsonb_set(st, array['hands', p::text], (st->'hands'->p) - idx);
  st := jsonb_set(st, '{disc}', (st->'disc') || jsonb_build_array(k));
  st := jsonb_set(st, array['last', p::text], k);
  col := case when k->>'c' = 'w' then coalesce(color, _rc_color(st->'hands'->p)) else k->>'c' end;
  st := st || jsonb_build_object('cur', col, 'pop', p, 'drew', null);
  if k->>'v' = 'r' then st := st || jsonb_build_object('dir', -(st->>'dir')::int); end if;
  if k->>'v' = 's' then skip := 1; end if;
  n := _rc_mod(p + (st->>'dir')::int);
  if k->>'v' = 'd' then st := _rc_take(st, n, 2); skip := 1; end if;
  if k->>'v' = 'f' then st := _rc_take(st, n, 4); skip := 1; end if;
  msg := who || ' played ' || _rc_label(k)
      || case when k->>'c' = 'w' then ' → ' || case col when 'r' then 'Red' when 'y' then 'Yellow' when 'g' then 'Green' else 'Blue' end else '' end
      || case when k->>'v' in ('d','f') then ' · ' || (st->'names'->>n) || ' draws ' || case when k->>'v' = 'd' then 2 else 4 end
              when k->>'v' = 's' then ' · ' || (st->'names'->>n) || ' is skipped' else '' end;
  st := st || jsonb_build_object('msg', msg);
  if jsonb_array_length(st->'hands'->p) = 0 then return st || jsonb_build_object('winner', p, 'state', 'done'); end if;
  return _rc_next(st, 1 + skip);
end $$;

-- draw one card; the computer (or the clock) plays it at once if it fits, a person may choose
create or replace function public._rc_draw(st jsonb, p int, auto boolean) returns jsonb language plpgsql volatile set search_path = public as $$
declare k jsonb; n int; who text := st->'names'->>p;
begin
  st := _rc_take(st, p, 1) || jsonb_build_object('pop', null);
  n := jsonb_array_length(st->'hands'->p);
  k := st->'hands'->p->(n - 1);
  if k is not null and _rc_ok(st, k) then
    if auto then return _rc_play(st, p, n - 1, null); end if;
    return st || jsonb_build_object('state', 'drewplay', 'drew', k, 'msg', who || ' drew a card');
  end if;
  return _rc_next(st || jsonb_build_object('msg', who || ' drew a card · passes', 'drew', null), 1);
end $$;

-- what the computer does, also used when a person runs out of time
create or replace function public._rc_auto(st jsonb, p int) returns jsonb language plpgsql volatile set search_path = public as $$
declare i int;
begin
  if st->>'state' = 'drewplay' then
    return _rc_next(st || jsonb_build_object('msg', (st->'names'->>p) || ' passes', 'drew', null, 'pop', null), 1);
  end if;
  i := _rc_pick(st, p);
  if i < 0 then return _rc_draw(st, p, true); end if;
  return _rc_play(st, p, i, null);
end $$;

create or replace function public._rc_save(g public.room_games, st jsonb) returns public.room_games
language plpgsql security definer set search_path = public as $$
declare w int := (st->>'winner')::int; r public.room_games;
begin
  st := st || jsonb_build_object('seq', coalesce((st->>'seq')::int, 0) + 1);
  update room_game_secrets set data = st where game_id = g.id and user_id = g.host_id and round = 0;
  update room_games set updated_at = now(), state = jsonb_build_object('seq', (st->>'seq')::int),
         status = case when w is null then status else 'done' end,
         winner = case when w is null then winner when w < array_length(players, 1) then players[w + 1] else null end
   where id = g.id returning * into r;
  return r;
end $$;

create or replace function public._rc_start(g public.room_games) returns public.room_games
language plpgsql security definer set search_path = public as $$
declare d jsonb := _rc_deck(); hands jsonb := '[]'; names jsonb := '[]'; i int; f jsonb; st jsonb;
        bots text[] := array['AI Rex','AI Nova','AI Zed']; nh int := array_length(g.players, 1); r public.room_games;
begin
  for i in 0 .. 3 loop
    hands := hands || jsonb_build_array((select jsonb_agg(d->n) from generate_series(i * 7, i * 7 + 6) n));
    names := names || to_jsonb(case when i < nh then coalesce((select username from profiles where id = g.players[i + 1]), 'Player') else bots[i] end);
  end loop;
  d := (select jsonb_agg(d->n order by n) from generate_series(28, jsonb_array_length(d) - 1) n);
  -- the first card on the table is a plain number
  loop
    f := d->0; d := d - 0;
    exit when f->>'c' <> 'w' and f->>'v' not in ('s','r','d');
    d := d || jsonb_build_array(f);
  end loop;
  st := jsonb_build_object('hands', hands, 'draw', d, 'disc', jsonb_build_array(f), 'cur', f->>'c', 'dir', 1, 'turn', 0,
                           'state', 'turn', 'names', names, 'last', jsonb_build_array(null, null, null, null),
                           'gone', '[]'::jsonb, 'seq', 1, 'msg', 'Game started');
  insert into room_game_secrets(game_id, user_id, round, data) values (g.id, g.host_id, 0, st)
    on conflict (game_id, user_id, round) do update set data = excluded.data;
  update room_games set status = 'playing', state = '{"seq":1}', updated_at = now() where id = g.id returning * into r;
  return r;
end $$;

create or replace function public.rang_open(p_room bigint)
returns public.room_games language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not feature_on('online_cards') then raise exception 'online cards are not open yet'; end if;
  if not _room_member(p_room, me) then raise exception 'join the room first'; end if;
  perform 1 from rooms where id = p_room for update;
  update room_games set status = 'cancelled' where room_id = p_room and kind = 'rang'
     and ((status = 'waiting' and updated_at < now() - interval '10 minutes') or (status = 'playing' and updated_at < now() - interval '3 minutes'));
  select * into g from room_games where room_id = p_room and kind = 'rang' and status in ('waiting','playing') order by id desc limit 1;
  if found then raise exception 'a Rang Cards table is already open in this room'; end if;
  insert into room_games(room_id, kind, host_id, players, max_players, status)
    values (p_room, 'rang', me, array[me], 4, 'waiting') returning * into g;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'opened Rang Cards — tap to join 🎮');
  return g;
end $$;

create or replace function public.rang_join(p_id bigint)
returns public.room_games language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into g from room_games where id = p_id and kind = 'rang' for update;
  if not found then raise exception 'game not found'; end if;
  if not _room_member(g.room_id, me) then raise exception 'join the room first'; end if;
  if me = any(g.players) then return g; end if;
  if g.status <> 'waiting' then raise exception 'this game has already started'; end if;
  if array_length(g.players, 1) >= 4 then raise exception 'this game is full'; end if;
  update room_games set players = players || me, updated_at = now() where id = p_id returning * into g;
  if array_length(g.players, 1) = 4 then g := _rc_start(g); end if;
  return g;
end $$;

create or replace function public.rang_start(p_id bigint)
returns public.room_games language plpgsql security definer set search_path = public as $$
declare g room_games;
begin
  select * into g from room_games where id = p_id and kind = 'rang' for update;
  if not found or g.host_id <> auth.uid() then raise exception 'only the host can start'; end if;
  if g.status <> 'waiting' then return g; end if;
  return _rc_start(g);
end $$;

create or replace function public.rang_leave(p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games; st jsonb; idx int;
begin
  select * into g from room_games where id = p_id and kind = 'rang' for update;
  if not found or not (me = any(g.players)) then return; end if;
  if g.status = 'waiting' then
    if g.host_id = me then update room_games set status = 'cancelled', updated_at = now() where id = p_id;
    else update room_games set players = array_remove(players, me), updated_at = now() where id = p_id; end if;
  elsif g.status = 'playing' then
    -- the computer takes over the seat
    idx := array_position(g.players, me) - 1;
    select data into st from room_game_secrets where game_id = g.id and user_id = g.host_id and round = 0;
    if not (st->'gone') @> to_jsonb(idx) then st := jsonb_set(st, '{gone}', (st->'gone') || to_jsonb(idx)); end if;
    if jsonb_array_length(st->'gone') >= array_length(g.players, 1) then
      update room_games set status = 'cancelled', updated_at = now() where id = p_id;
    else perform _rc_save(g, st); end if;
  end if;
end $$;

-- one move by a player: {"t":"play","card":{c,v},"color":"r"} | {"t":"draw"} | {"t":"pass"}
create or replace function public.rang_act(p_id bigint, p_move jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games; st jsonb; p int; i int; k jsonb := p_move->'card'; t text := p_move->>'t';
begin
  select * into g from room_games where id = p_id and kind = 'rang' for update;
  if not found or not (me = any(g.players)) then raise exception 'you are not in this game'; end if;
  if g.status <> 'playing' then return rang_sync(p_id); end if;
  p := array_position(g.players, me) - 1;
  select data into st from room_game_secrets where game_id = g.id and user_id = g.host_id and round = 0;
  if (st->>'turn')::int <> p then raise exception 'not your turn'; end if;
  if t = 'play' then
    select n - 1 into i from jsonb_array_elements(st->'hands'->p) with ordinality as h(x, n)
     where x->>'c' = k->>'c' and x->>'v' = k->>'v' order by n desc limit 1;
    if i is null then raise exception 'you do not hold that card'; end if;
    if not _rc_ok(st, st->'hands'->p->i) then raise exception 'that card does not match'; end if;
    if st->>'state' = 'drewplay' and st->'drew' <> st->'hands'->p->i then raise exception 'play the new card or pass'; end if;
    if k->>'c' = 'w' and coalesce(p_move->>'color', '') not in ('r','y','g','b') then raise exception 'pick a colour'; end if;
    st := _rc_play(st, p, i, case when k->>'c' = 'w' then p_move->>'color' end);
  elsif t = 'draw' and st->>'state' = 'turn' then st := _rc_draw(st, p, false);
  elsif t = 'pass' and st->>'state' = 'drewplay' then st := _rc_auto(st, p);
  else raise exception 'that move is not possible now';
  end if;
  g := _rc_save(g, st);
  return rang_sync(p_id);
end $$;

-- what this person may see; also moves the computer and anyone who ran out of time
create or replace function public.rang_sync(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games; st jsonb; p int; turn int; bot boolean; wait interval;
begin
  select * into g from room_games where id = p_id and kind = 'rang';
  if not found or not (me = any(g.players)) then raise exception 'you are not in this game'; end if;
  p := array_position(g.players, me) - 1;
  if g.status = 'waiting' then
    return jsonb_build_object('status', 'waiting', 'seat', p, 'host', g.host_id = me,
      'names', (select jsonb_agg(coalesce(pr.username, 'Player') order by t.n) from unnest(g.players) with ordinality t(u, n) left join profiles pr on pr.id = t.u));
  end if;
  select data into st from room_game_secrets where game_id = g.id and user_id = g.host_id and round = 0;
  if st is null then return jsonb_build_object('status', g.status, 'seat', p); end if;
  if g.status = 'playing' then
    turn := (st->>'turn')::int;
    bot := turn >= array_length(g.players, 1) or (st->'gone') @> to_jsonb(turn);
    wait := case when bot then interval '1.3 seconds' else interval '12 seconds' end;
    if now() - g.updated_at >= wait then
      select * into g from room_games where id = p_id for update;
      if g.status = 'playing' and now() - g.updated_at >= wait then
        select data into st from room_game_secrets where game_id = g.id and user_id = g.host_id and round = 0;
        st := _rc_auto(st, (st->>'turn')::int);
        g := _rc_save(g, st);
        select data into st from room_game_secrets where game_id = g.id and user_id = g.host_id and round = 0;
      end if;
    end if;
  end if;
  return jsonb_build_object(
    'status', g.status, 'seat', p, 'host', g.host_id = me, 'seq', (st->>'seq')::int, 'names', st->'names',
    'hand', st->'hands'->p,
    'counts', (select jsonb_agg(jsonb_array_length(h) order by n) from jsonb_array_elements(st->'hands') with ordinality x(h, n)),
    'turn', (st->>'turn')::int, 'state', st->>'state', 'cur', st->>'cur', 'dir', (st->>'dir')::int,
    'top', st->'disc'->-1, 'disc', jsonb_array_length(st->'disc'), 'draw', jsonb_array_length(st->'draw'),
    'last', st->'last', 'pop', st->'pop', 'msg', st->>'msg', 'winner', st->'winner',
    'drew', case when (st->>'turn')::int = p and st->>'state' = 'drewplay' then st->'drew' end,
    'points', case when st->>'winner' is not null then (select jsonb_agg((select coalesce(sum(
        case when c->>'c' = 'w' then 50 when c->>'v' in ('s','r','d') then 20 else (c->>'v')::int end), 0) from jsonb_array_elements(h) c) order by n)
        from jsonb_array_elements(st->'hands') with ordinality x(h, n)) end);
end $$;

revoke execute on function public._rc_deck(), public._rc_take(jsonb,int,int), public._rc_color(jsonb), public._rc_pick(jsonb,int),
  public._rc_play(jsonb,int,int,text), public._rc_draw(jsonb,int,boolean), public._rc_auto(jsonb,int),
  public._rc_save(public.room_games,jsonb), public._rc_start(public.room_games) from public, anon, authenticated;
revoke execute on function public.rang_open(bigint), public.rang_join(bigint), public.rang_start(bigint), public.rang_leave(bigint),
  public.rang_act(bigint,jsonb), public.rang_sync(bigint) from public, anon;
grant execute on function public.rang_open(bigint), public.rang_join(bigint), public.rang_start(bigint), public.rang_leave(bigint),
  public.rang_act(bigint,jsonb), public.rang_sync(bigint) to authenticated;
