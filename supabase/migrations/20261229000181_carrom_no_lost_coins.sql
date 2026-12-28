-- Carrom: no coin may ever vanish. A striker foul used to return only one of the coins potted in that shot
-- (the others left the board without scoring) and returned coins could be put on top of other coins.
create or replace function public._carrom_put(coins jsonb, p_i int, p_c text)
returns jsonb language plpgsql immutable set search_path = public as $$
declare d numeric; a int; x numeric; y numeric;
begin
  for k in 0 .. 12 loop
    d := k * 0.028;
    for a in 0 .. 11 loop
      x := round((0.5 + d * cos(a * pi() / 6))::numeric, 5); y := round((0.5 + d * sin(a * pi() / 6))::numeric, 5);
      if not exists (select 1 from jsonb_array_elements(coins) c
                     where (((c->>'x')::numeric - x) ^ 2 + ((c->>'y')::numeric - y) ^ 2) < 0.055 ^ 2) then
        return coins || jsonb_build_object('i', p_i, 'c', p_c, 'x', x, 'y', y);
      end if;
      exit when k = 0;
    end loop;
  end loop;
  return coins || jsonb_build_object('i', p_i, 'c', p_c, 'x', 0.5, 'y', 0.5);
end $$;
revoke all on function public._carrom_put(jsonb, int, text) from public, anon, authenticated;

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
    -- striker in a pocket: nothing from this shot counts for the shooter. Every own coin potted in it
    -- comes back, the queen (if any) goes back, and one earlier coin goes back as the penalty.
    if q or qpend = to_jsonb(idx) then coins := _carrom_put(coins, 0, 'q'); qpend := null; end if;
    for back in select c from jsonb_array_elements(prev) c where c->>'c' = mine and potted @> to_jsonb((c->>'i')::int) loop
      coins := _carrom_put(coins, (back->>'i')::int, mine);
    end loop;
    if (score->>idx)::int > 0 then
      score := jsonb_set(score, array[idx::text], to_jsonb((score->>idx)::int - 1));
      coins := _carrom_put(coins, 1000 + seq, mine);
    end if;
    note := 'foul';
  else
    score := jsonb_set(score, array[idx::text], to_jsonb((score->>idx)::int + own));
    if q then
      if own > 0 then queen := to_jsonb(idx); note := 'queen covered';
      else qpend := to_jsonb(idx); note := 'cover the queen'; end if;
    elsif qpend = to_jsonb(idx) then
      if own > 0 then queen := to_jsonb(idx); note := 'queen covered';
      else coins := _carrom_put(coins, 0, 'q'); note := 'queen back'; end if;
      qpend := null;
    end if;
    again := own > 0 or q;
  end if;

  -- the last coin of a colour can only go in after the queen is covered; otherwise it comes back to the middle
  for k in 0 .. 1 loop
    if (score->>k)::int >= 9 and queen is null then
      score := jsonb_set(score, array[k::text], to_jsonb(8));
      coins := _carrom_put(coins, 2000 + seq * 2 + k, case k when 0 then 'w' else 'b' end);
      if k = idx then
        again := false;
        if qpend = to_jsonb(idx) then coins := _carrom_put(coins, 0, 'q'); qpend := null; end if;
      end if;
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
revoke all on function public._carrom_shot(bigint, uuid, jsonb) from public, anon, authenticated;
grant execute on function public._carrom_shot(bigint, uuid, jsonb) to service_role;
