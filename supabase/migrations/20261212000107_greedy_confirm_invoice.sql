-- Greedy: pick up to 6 foods, then Confirm Bet (all chips go in at once).
-- Each player sees only their own bets and wins (no other players' totals, winners or rankings in Greedy),
-- and a daily invoice of every round they played (days split at midnight, Bangladesh time).

create or replace function public.wheel_bet(p_game text, p_item text, p_amount bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); n bigint := floor(extract(epoch from now()) / 35); rid bigint; r greedy_rounds; w wallets;
begin
  perform _game_check(me);
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel', 'luxcar') then raise exception 'unknown game'; end if;
  if p_game = 'luxcar' then
    if coalesce(setting('luxcar_enabled'), 'true'::jsonb) <> 'true'::jsonb then raise exception 'Luxury Car is closed right now'; end if;
    if not exists (select 1 from _wheel_items('luxcar') where item = p_item) then raise exception 'pick a car first'; end if;
  end if;
  -- Greedy: at most 6 different foods per round (Fruit / Pizza group bets don't count)
  if p_game = 'greedy' and p_item not like 'g\_%' and (
       select count(distinct item) from (
         select item from greedy_bets where round_id = _wheel_base(p_game) + n and user_id = me and amount > 0 and item not like 'g\_%'
         union select p_item) x) > 6 then
    raise exception 'you can pick up to 6 foods in one round';
  end if;
  if p_game = 'sicbo' then
    if not _sicbo_ok(p_item) then raise exception 'pick a bet first'; end if;
  elsif not exists (select 1 from _wheel_items(p_game) where item = p_item)
     and p_item not in (select distinct 'g_' || grp from _wheel_items(p_game)) then raise exception 'pick an item first'; end if;
  rid := _wheel_base(p_game) + n;
  perform _wheel_round(p_game, n);
  select * into r from greedy_rounds where id = rid for share;
  if r.settled or clock_timestamp() >= r.bet_until then raise exception 'betting is closed, wait for the next round'; end if;
  w := _take_bet(me, p_amount, p_game, jsonb_build_object('round', rid, 'item', p_item));
  insert into greedy_bets(round_id, user_id, item, amount) values (rid, me, p_item, p_amount)
  on conflict (round_id, user_id, item) do update set amount = greedy_bets.amount + excluded.amount;
  insert into greedy_bet_log(round_id, user_id, item, amount) values (rid, me, p_item, p_amount);
  return jsonb_build_object('coins', w.coins,
    'my_bets', (select jsonb_object_agg(item, amount) from greedy_bets where round_id = rid and user_id = me),
    'chests', _chest_state(me, p_game));
end $$;

-- Confirm Bet: places every picked chip in one go (all or nothing)
create or replace function public.wheel_bet_many(p_game text, p_bets jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare e record; r jsonb; n int := 0;
begin
  if jsonb_typeof(p_bets) <> 'object' or p_bets = '{}'::jsonb then raise exception 'pick at least one food first'; end if;
  for e in select key, value from jsonb_each(p_bets) order by key loop
    if jsonb_typeof(e.value) <> 'number' or (e.value)::text::numeric <= 0 then raise exception 'bad bet amount'; end if;
    n := n + 1;
    if n > 10 then raise exception 'too many bets at once'; end if;
    r := wheel_bet(p_game, e.key, (e.value)::text::bigint);
  end loop;
  return r;
end $$;
grant execute on function public.wheel_bet_many(text, jsonb) to authenticated;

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
    'top', case when phase = 'show' and p_game <> 'greedy' then coalesce((
        select jsonb_agg(jsonb_build_object('id', p.id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'win', t.win) order by t.win desc)
          from (select * from greedy_results where round_id = rid and win > 0 order by win desc limit 3) t join profiles p on p.id = t.user_id), '[]'::jsonb) end,
    'history', coalesce((select jsonb_agg(result order by id desc) from (
        select id, result from greedy_rounds where settled and id <= rid and id >= base and id < base + 1000000000000 order by id desc limit 20) h), '[]'::jsonb),
    'chests', _chest_state(me, p_game),
    'coins', (select coins from wallets where user_id = me));
end $$;

create or replace function public.game_top_winners(p_game text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('user_id', x.user_id, 'username', p.username, 'avatar_url', p.avatar_url,
                                               'avatar_preset', p.avatar_preset, 'win', x.win) order by x.win desc), '[]'::jsonb)
    from (select user_id, max(coins) win from transactions
           where kind = 'game_win' and ref = p_game and p_game <> 'greedy' and created_at >= now() - interval '24 hours'
           group by user_id order by max(coins) desc limit 3) x
    join profiles p on p.id = x.user_id
$$;

create or replace function public.game_top30(p_game text, p_period text default 'today')
returns jsonb language sql stable security definer set search_path = public as $$
  with since as (
    select case when p_period = 'week'
                then date_trunc('week', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka'
                else (now() at time zone 'Asia/Dhaka')::date::timestamp at time zone 'Asia/Dhaka' end as t
  ), totals as (
    select user_id, sum(coins)::bigint as won, max(coins)::bigint as best, count(*)::int as wins
      from transactions, since
     where kind = 'game_win' and ref = p_game and p_game <> 'greedy' and created_at >= since.t
     group by user_id
  ), ranked as (
    select user_id, won, best, wins, row_number() over (order by won desc, best desc, user_id) as rank from totals
  )
  select jsonb_build_object(
    'top', coalesce((select jsonb_agg(jsonb_build_object('rank', r.rank, 'user_id', r.user_id, 'username', p.username, 'avatar_url', p.avatar_url,
                                                         'avatar_preset', p.avatar_preset, 'won', r.won, 'best', r.best, 'wins', r.wins) order by r.rank)
                       from ranked r join profiles p on p.id = r.user_id where r.rank <= 30), '[]'::jsonb),
    'me', (select jsonb_build_object('rank', r.rank, 'won', r.won) from ranked r where r.user_id = auth.uid()))
$$;

-- the Greedy round number within its day (round 1 starts at midnight Bangladesh time)
create or replace function public._greedy_day(n bigint) returns date language sql immutable as $$
  select (to_timestamp(n * 35) at time zone 'Asia/Dhaka')::date
$$;
create or replace function public._greedy_round_no(n bigint) returns int language sql immutable as $$
  select (n - floor(extract(epoch from (_greedy_day(n)::timestamp at time zone 'Asia/Dhaka')) / 35))::int + 1
$$;

-- rounds finished today so far (the counter at the top of the game)
create or replace function public.greedy_today()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'round_no', _greedy_round_no(floor(extract(epoch from now()) / 35)::bigint),
    'done', _greedy_round_no(floor(extract(epoch from now()) / 35)::bigint) - 1,
    'day', _game_day())
$$;
grant execute on function public.greedy_today() to authenticated;

-- my invoice for one day: every round I played, what I put on each food, what won and lost
create or replace function public.greedy_invoice(p_day date default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); d date := coalesce(p_day, _game_day()); lo bigint; hi bigint; rows jsonb;
begin
  if me is null then raise exception 'not signed in'; end if;
  lo := floor(extract(epoch from (d::timestamp at time zone 'Asia/Dhaka')) / 35)::bigint;
  hi := floor(extract(epoch from ((d + 1)::timestamp at time zone 'Asia/Dhaka')) / 35)::bigint;
  with mine as (
    select b.round_id, jsonb_object_agg(b.item, b.amount) bets, sum(b.amount)::bigint bet
      from greedy_bets b
     where b.user_id = me and b.round_id >= lo and b.round_id < hi and b.amount > 0
     group by b.round_id
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'round', m.round_id,
           'round_no', _greedy_round_no(m.round_id),
           'at_ms', m.round_id * 35000,
           'settled', coalesce(r.settled, false),
           'result', case when r.settled then r.result end,
           'mult', case when r.settled then (select i.mult from _wheel_items('greedy') i where i.item = r.result) end,
           'group', case when r.settled then (select 'g_' || i.grp from _wheel_items('greedy') i where i.item = r.result) end,
           'bets', m.bets,
           'bet', m.bet,
           'win', coalesce(gr.win, 0)) order by m.round_id desc), '[]'::jsonb)
    into rows
    from mine m
    left join greedy_rounds r on r.id = m.round_id
    left join greedy_results gr on gr.round_id = m.round_id and gr.user_id = me;
  return jsonb_build_object(
    'day', d,
    'rounds', rows,
    'summary', jsonb_build_object(
      'rounds', jsonb_array_length(rows),
      'bet', coalesce((select sum((x->>'bet')::bigint) from jsonb_array_elements(rows) x), 0),
      'win', coalesce((select sum((x->>'win')::bigint) from jsonb_array_elements(rows) x where (x->>'settled')::boolean), 0),
      'wins', coalesce((select count(*) from jsonb_array_elements(rows) x where (x->>'win')::bigint > 0), 0)),
    'groups', jsonb_build_object('g_fruit', _wheel_group_mult('g_fruit'), 'g_pizza', _wheel_group_mult('g_pizza')));
end $$;
grant execute on function public.greedy_invoice(date) to authenticated;

-- the days I played Greedy (last 60), newest first, with each day's totals
create or replace function public.greedy_invoice_days()
returns jsonb language sql stable security definer set search_path = public as $$
  with since as (select floor(extract(epoch from now() - interval '60 days') / 35)::bigint as lo),
  b as (
    select _greedy_day(round_id) as day, count(distinct round_id)::int as rounds, sum(amount)::bigint as bet
      from greedy_bets, since
     where user_id = auth.uid() and amount > 0 and round_id >= since.lo and round_id < 1000000000000
     group by 1
  ), w as (
    select _greedy_day(round_id) as day, sum(win)::bigint as win
      from greedy_results, since
     where user_id = auth.uid() and round_id >= since.lo and round_id < 1000000000000
     group by 1
  )
  select coalesce(jsonb_agg(jsonb_build_object('day', b.day, 'rounds', b.rounds, 'bet', b.bet, 'win', coalesce(w.win, 0)) order by b.day desc), '[]'::jsonb)
    from b left join w on w.day = b.day
$$;
grant execute on function public.greedy_invoice_days() to authenticated;

create index if not exists greedy_bets_user_round_idx on public.greedy_bets (user_id, round_id);
