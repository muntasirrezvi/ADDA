-- Fixes from the full test run (2 Dec 2026)
-- 1. live wheel games: settling a round and placing a bet could deadlock
create or replace function public._wheel_settle(p_game text, rid bigint) returns void
language plpgsql security definer set search_path = public as $$
declare r greedy_rounds; res text; m numeric; g text; x record; np int := 0; tot bigint := 0;
begin
  -- "no key update" does not clash with the key-share lock a new bet takes, so bets and settling never deadlock
  select * into r from greedy_rounds where id = rid for no key update;
  if not found or r.settled or clock_timestamp() < r.bet_until then return; end if;
  select s.result into res from greedy_secret s where s.round_id = rid;
  if p_game <> 'sicbo' then
    select i.mult, 'g_' || i.grp into m, g from _wheel_items(p_game) i where i.item = res;
  end if;
  for x in
    select b.user_id, sum(b.amount) as bet,
           case when p_game = 'sicbo' then floor(sum(b.amount * _sicbo_mult(b.item, res)))::bigint
                else floor(coalesce(sum(b.amount) filter (where b.item = res), 0) * m
                         + coalesce(sum(b.amount) filter (where b.item = g), 0) * coalesce(_wheel_group_mult(g), 0))::bigint end as win
      from greedy_bets b where b.round_id = rid group by b.user_id
  loop
    np := np + 1; tot := tot + x.bet;
    insert into greedy_results(round_id, user_id, bet, win) values (rid, x.user_id, x.bet, x.win) on conflict do nothing;
    if x.win > 0 then
      perform _wallet_add(x.user_id, x.win, 0, 'game_win', p_game, jsonb_build_object('round', rid, 'result', res));
      perform _game_track(x.user_id, p_game, 0, x.win);
    end if;
    insert into game_plays(user_id, game, bet, payout, result) values (x.user_id, p_game, x.bet, x.win, jsonb_build_object('round', rid, 'winner', res));
  end loop;
  update greedy_rounds set settled = true, result = res, players = np, pool = tot where id = rid;
end $$;
create or replace function public.wheel_state(p_game text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); n bigint := floor(extract(epoch from now()) / 35); base bigint; rid bigint;
  r greedy_rounds; old bigint; phase text;
begin
  if me is null then raise exception 'not signed in'; end if;
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo') then raise exception 'unknown game'; end if;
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
    'all_bets', coalesce((select jsonb_object_agg(item, s) from (select item, sum(amount) s from greedy_bets where round_id = rid group by item) t), '{}'::jsonb),
    'players', (select count(distinct user_id) from greedy_bets where round_id = rid),
    'me', case when phase = 'show' then (select jsonb_build_object('bet', bet, 'win', win) from greedy_results where round_id = rid and user_id = me) end,
    'top', case when phase = 'show' then coalesce((
        select jsonb_agg(jsonb_build_object('id', p.id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'win', t.win) order by t.win desc)
          from (select * from greedy_results where round_id = rid and win > 0 order by win desc limit 3) t join profiles p on p.id = t.user_id), '[]'::jsonb) end,
    'history', coalesce((select jsonb_agg(result order by id desc) from (
        select id, result from greedy_rounds where settled and id <= rid and id >= base and id < base + 1000000000000 order by id desc limit 20) h), '[]'::jsonb),
    'chests', _chest_state(me, p_game),
    'coins', (select coins from wallets where user_id = me));
end $$;

-- 2. internal helpers (names starting with _) are only for the server's own functions: nobody calls them directly.
--    _can_dm stays callable because a message rule (RLS) uses it.
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname like '\_%' and p.proname <> '_can_dm' and p.prokind = 'f'
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', f.sig);
  end loop;
end $$;

-- 3. every function gets a fixed search_path
do $$
declare f record;
begin
  for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.prokind = 'f'
              and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%')
              and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
  loop
    execute format('alter function %s set search_path = public', f.sig);
  end loop;
end $$;
