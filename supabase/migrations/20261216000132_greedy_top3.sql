-- Greedy "You won!" popup: show the round's top 3 winners (photo + name only)
create or replace function public.wheel_state(p_game text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); n bigint := floor(extract(epoch from now()) / 35); base bigint; rid bigint;
  r greedy_rounds; old bigint; phase text;
begin
  if me is null then raise exception 'not signed in'; end if;
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel', 'luxcar') then raise exception 'unknown game'; end if;
  base := _wheel_base(p_game); rid := base + n;
  perform _wheel_round(p_game, n);
  for old in select id from greedy_rounds where not settled and bet_until <= now() and id >= base and id < base + 1000000000000 order by id limit 30 loop
    begin
      perform _wheel_settle(p_game, old);
    exception when lock_not_available or deadlock_detected or serialization_failure then
      null;  -- someone else is settling it right now; the next refresh picks it up
    end;
  end loop;
  select * into r from greedy_rounds where id = rid;
  phase := case when now() < r.bet_until then 'bet' else 'show' end;
  return jsonb_build_object(
    'round', n,
    'phase', phase,
    'now_ms', floor(extract(epoch from clock_timestamp()) * 1000),
    'bet_until_ms', floor(extract(epoch from r.bet_until) * 1000),
    'ends_ms', floor(extract(epoch from r.ends_at) * 1000),
    'result', case when phase = 'show' then r.result end,
    'my_bets', coalesce((select jsonb_object_agg(item, amount) from greedy_bets where round_id = rid and user_id = me), '{}'::jsonb),
    -- Greedy: nobody sees other players' bets
    'all_bets', case when p_game = 'greedy' then '{}'::jsonb else coalesce((select jsonb_object_agg(item, s) from (select item, sum(amount) s from greedy_bets where round_id = rid group by item) t), '{}'::jsonb) end,
    'players', (select count(distinct user_id) from greedy_bets where round_id = rid),
    'me', case when phase = 'show' then (select jsonb_build_object('bet', bet, 'win', win) from greedy_results where round_id = rid and user_id = me) end,
    -- the round's top 3 winners. Greedy shows only their photo and name (Rezvi: no amounts, no IDs)
    'top', case when phase = 'show' then coalesce((
        select jsonb_agg(case when p_game = 'greedy'
                              then jsonb_build_object('username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset)
                              else jsonb_build_object('id', p.id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'win', t.win) end
                         order by t.win desc)
          from (select * from greedy_results where round_id = rid and win > 0 order by win desc limit 3) t join profiles p on p.id = t.user_id), '[]'::jsonb) end,
    'history', coalesce((select jsonb_agg(result order by id desc) from (
        select id, result from greedy_rounds where settled and id <= rid and id >= base and id < base + 1000000000000 order by id desc limit 20) h), '[]'::jsonb),
    'chests', _chest_state(me, p_game),
    'coins', (select coins from wallets where user_id = me));
end $$;
