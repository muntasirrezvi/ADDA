-- New coin rate: 100,000 coins = $1 (was 500,000), as in the approved prototype.
-- Every stored coin amount is divided by 5, so each person's money value stays the same.
-- Diamonds are not touched: the diamond rates below are adjusted instead.
-- Game bet chips and bet limits keep their numbers, as in the prototype.
do $mig$
declare
  t record; cols text; col text; d text; k text; v jsonb;
begin
  if coalesce((select (value #>> '{}')::numeric from app_settings where key = 'coins_per_usd'), 500000) <= 100000 then
    raise notice 'coin rate already converted'; return;
  end if;

  -- one coin amount, old to new (never rounds a positive amount down to nothing)
  create function pg_temp.k(x numeric) returns bigint language sql immutable as
    'select case when x is null then null when x = 0 then 0 else (sign(x) * greatest(1, round(abs(x) / 5.0)))::bigint end';

  -- 1) balances, history and running totals
  for t in select * from (values
    ('wallets', 'coins,paid_coins'), ('agent_stock', 'coins,paid_coins'), ('agent_stock_purchases', 'coins'),
    ('agent_sales', 'coins'), ('coin_transfers', 'coins,fee_coins'), ('transactions', 'coins'), ('payments', 'coins'),
    ('topup_orders', 'coins'), ('recharge_claims', 'coins'), ('reels', 'coins_earned'), ('referral_earnings', 'coins'),
    ('daily_checkins', 'reward'), ('level_rewards', 'coins'), ('host_salaries', 'gifts,coins'), ('game_chests', 'reward'),
    ('game_daily', 'bet,win'), ('game_jackpot_claims', 'coins'), ('game_plays', 'bet,payout'), ('greedy_bet_log', 'amount'),
    ('greedy_bets', 'amount'), ('greedy_results', 'win,bet'), ('greedy_rounds', 'pool'), ('crash_bets', 'amount,win'),
    ('mines_games', 'bet,win'), ('carrom_games', 'bet'), ('room_games', 'stake'), ('luckybag_grabs', 'amount'),
    ('room_box_claims', 'reward'), ('room_support_claims', 'coins'), ('room_support_week', 'coins'),
    ('room_treasure', 'progress'), ('room_treasure_contrib', 'coins'), ('room_treasure_opens', 'top_coins'),
    ('room_rockets', 'fuel'), ('rocket_fuel', 'coins'), ('rocket_launches', 'pool'), ('lucky_jackpot', 'pool,last_amount'),
    ('room_contrib', 'games,gifts'), ('room_game_log', 'amount'), ('gift_events', 'total'), ('rooms', 'score_today'),
    ('families', 'points_total,points_week'), ('family_members', 'points_total,points_week'),
    ('profiles', 'vip_coins,wealth_xp,charm_xp'),
    -- prices
    ('gifts', 'price'), ('room_themes', 'price'), ('room_cover_templates', 'price')
  ) as x(tbl, c) loop
    select string_agg(format('%I = pg_temp.k(%I)', trim(c), trim(c)), ', ') into cols from unnest(string_to_array(t.c, ',')) c;
    execute format('alter table public.%I disable trigger user', t.tbl);
    execute format('update public.%I set %s', t.tbl, cols);
    execute format('alter table public.%I enable trigger user', t.tbl);
  end loop;
  -- store prices: only the ones paid in coins (diamond prices stay)
  for t in select * from (values ('store_items'), ('style_items'), ('fancy_ids')) as x(tbl) loop
    select string_agg(format('%I = pg_temp.k(%I)', column_name, column_name), ', ') into cols
      from information_schema.columns where table_schema = 'public' and table_name = t.tbl and column_name in ('price_7', 'price_30');
    execute format('update public.%I set %s %s', t.tbl, cols,
      case when exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = t.tbl and column_name = 'currency')
        then 'where currency = ''coins''' else '' end);
  end loop;

  -- 2) settings that are coin amounts (scaled from whatever the admin has set now)
  foreach k in array array['banner_gift_min', 'daily_game_loss_cap', 'event_bag_min', 'family_create_cost', 'lucky_jackpot_min',
      'staff_transfer_monthly_max_coins', 'transfer_daily_max_coins', 'transfer_min_coins', 'coins_per_diamond'] loop
    update app_settings set value = to_jsonb(pg_temp.k((value #>> '{}')::numeric)) where key = k;
  end loop;
  foreach k in array array['rocket_levels', 'room_box_levels', 'vip_levels', 'cp_levels'] loop
    update app_settings set value = (select jsonb_agg(to_jsonb(pg_temp.k((e #>> '{}')::numeric)) order by n)
      from jsonb_array_elements(value) with ordinality a(e, n)) where key = k;
  end loop;
  -- [[coins, days]] and [[points, coins]]
  update app_settings set value = (select jsonb_agg(jsonb_build_array(pg_temp.k((e ->> 0)::numeric), e -> 1) order by n)
    from jsonb_array_elements(value) with ordinality a(e, n)) where key = 'vip_days';
  update app_settings set value = (select jsonb_agg(jsonb_build_array(e -> 0, pg_temp.k((e ->> 1)::numeric)) order by n)
    from jsonb_array_elements(value) with ordinality a(e, n)) where key = 'points_chests';
  -- lists of objects: only the coin fields
  for t in select * from (values ('family_levels', 'points'), ('treasure_levels', 'need'), ('room_support_levels', 'coins,owner,partner'),
      ('host_salary_levels', 'coins,gifts'), ('wheel_prizes', 'coins')) as x(key, f) loop
    select value into v from app_settings where key = t.key;
    continue when v is null;
    foreach col in array string_to_array(t.f, ',') loop
      select jsonb_agg(case when e ? col then jsonb_set(e, array[col], to_jsonb(pg_temp.k((e ->> col)::numeric))) else e end order by n)
        into v from jsonb_array_elements(v) with ordinality a(e, n);
    end loop;
    update app_settings set value = v where key = t.key;
  end loop;
  update app_settings set value = jsonb_set(value, '{daily}', (select jsonb_agg(
      e || jsonb_build_object('need', pg_temp.k((e ->> 'need')::numeric), 'coins', pg_temp.k((e ->> 'coins')::numeric)) order by n)
    from jsonb_array_elements(value -> 'daily') with ordinality a(e, n))) where key = 'recharge_event' and value ? 'daily';
  update app_settings set value = (select jsonb_agg(case e ->> 'key'
      when 'gift_big' then e || jsonb_build_object('need', pg_temp.k((e ->> 'need')::numeric), 'title', 'Send gifts worth 20K coins')
      when 'games' then e || jsonb_build_object('need', pg_temp.k((e ->> 'need')::numeric), 'title', 'Play games with 10K coins')
      else e end order by n) from jsonb_array_elements(value) with ordinality a(e, n)) where key = 'daily_tasks';
  foreach k in array array['bet_coins_per_xp', 'buy_coins_per_xp', 'gift_coins_per_xp'] loop
    update app_settings set value = jsonb_set(value, array[k], to_jsonb(pg_temp.k((value ->> k)::numeric))) where key = 'xp_rules' and value ? k;
  end loop;
  foreach k in array array['room_week_coins', 'gifts_week_coins'] loop
    update app_settings set value = jsonb_set(value, array[k], to_jsonb(pg_temp.k((value ->> k)::numeric))) where key = 'diamond_tasks' and value ? k;
  end loop;

  -- 3) the rate itself, and what depends on it
  update app_settings set value = '100000' where key = 'coins_per_usd';
  update app_settings set value = to_jsonb((value #>> '{}')::numeric * 5) where key in ('coin_bdt_rate', 'agent_bdt_per_million', 'diamond_rate');
  update app_settings set value = to_jsonb((value #>> '{}')::numeric / 5) where key = 'diamond_to_coins';
  -- prototype rules: welcome 50,000, daily 500 then +250 a day, custom top-up from $2
  insert into app_settings(key, value) values ('welcome_bonus', '50000'), ('checkin_base', '500'), ('checkin_step', '250'), ('custom_min_coins', '200000')
    on conflict (key) do update set value = excluded.value;

  -- 4) packages: $1, $5 +5%, $10 +10%, $25 +15%, $50 +20%, $100 +25% (bonus in coins, so no price discount)
  update coin_packs set active = false where id <> 'custom';
  insert into coin_packs(id, usd, bdt, coins, discount_pct, play_product_id, active, sort)
    select p.id, p.usd, p.usd * setting_num('usd_to_bdt', 122), p.coins, 0, p.product, true, p.sort
    from (values ('p1', 1, 100000, 'coins_500k', 1), ('p5', 5, 525000, 'coins_2_5m', 2), ('p10', 10, 1100000, 'coins_5m', 3),
                 ('p25', 25, 2875000, 'coins_p25', 4), ('p50', 50, 6000000, 'coins_25m', 5), ('p100', 100, 12500000, 'coins_50m', 6))
         as p(id, usd, coins, product, sort)
  on conflict (id) do update set usd = excluded.usd, bdt = excluded.bdt, coins = excluded.coins, discount_pct = 0, active = true, sort = excluded.sort;

  -- 5) functions with coin amounts written inside them. Each replacement must be found, or nothing is changed.
  for t in select * from (values
    ('level_for', '1000000.0', '200000.0'), ('wealth_needed', '* 1000000)', '* 200000)'),
    ('agent_sell', '100000 or p_coins > 5000000000', '20000 or p_coins > 1000000000'),
    ('discount_for', 'spent >= 10000000 then 3 when spent >= 2000000 then 2 when spent >= 500000', 'spent >= 2000000 then 3 when spent >= 400000 then 2 when spent >= 100000'),
    ('_chest_levels', '5000000, 50000000, 250000000, 500000000, 2500000000', '1000000, 10000000, 50000000, 100000000, 500000000'),
    ('home_rooms', 'score_today / 100000.0', 'score_today / 20000.0'),
    ('wheel_info', '>= 10000 order', '>= 2000 order'), ('wheel_spin', '>= 100000 then', '>= 20000 then')
  ) as x(fn, old, new) loop
    select pg_get_functiondef(oid) into d from pg_proc where pronamespace = 'public'::regnamespace and proname = t.fn;
    if d is null or position(t.old in d) = 0 then raise exception 'coin rate: "%" not found in %', t.old, t.fn; end if;
    execute replace(d, t.old, t.new);
  end loop;
  -- medals are counted from coin history, which was just divided by 5
  select pg_get_functiondef(oid) into d from pg_proc where pronamespace = 'public'::regnamespace and proname = 'user_medals';
  execute replace(replace(replace(replace(d, '1000000000', '200000000'), '100000000', '20000000'), '10000000', '2000000'), '1000000,', '200000,');
  -- Gift Star counts diamonds received, which did not change
  select pg_get_functiondef(oid) into d from pg_proc where pronamespace = 'public'::regnamespace and proname = 'user_medals';
  execute regexp_replace(d, '(recv,\s+)200000,(\s+)2000000,(\s+)20000000', '\11000000,\210000000,\3100000000');
end $mig$;

-- daily check-in: day 1 = 500, then +250 each day
create or replace function public._checkin_amount(p_day int) returns bigint
language sql stable set search_path = public as $$
  select (setting_num('checkin_base', 500) + setting_num('checkin_step', 250) * (greatest(p_day, 1) - 1))::bigint
$$;
