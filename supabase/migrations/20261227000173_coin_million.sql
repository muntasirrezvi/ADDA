-- New coin rate: 1,000,000 coins = $1 (was 100,000), and a new diamond rule: a gift of N coins gives the receiver
-- N diamonds, and changing them back gives 30% as coins.
-- Coins: every stored coin amount, price, limit and bet is multiplied by 10, so money values do not change.
-- Diamonds: they are now 1 per gifted coin (before: 0.25 per new coin), so diamond balances, prices and goals are
-- multiplied by 4. Free diamond rewards are multiplied by 2, so their value in coins stays the same.
-- Lucky gifts pay part of the coins back to the sender, so their receiver gets half (15% after exchange, as before);
-- with the full 30% the two together would return more than was spent.
set local statement_timeout = '900s';

do $mig$
declare
  t record; cols text; cond text; col text; d text; k text; v jsonb; f record; hits int;
begin
  if coalesce((select (value #>> '{}')::numeric from app_settings where key = 'coins_per_usd'), 100000) >= 1000000 then
    raise notice 'coin rate already converted'; return;
  end if;

  -- (test-time entries of a quadrillion or more stay as they are: ten times that does not fit in the column)
  create function pg_temp.c(x numeric) returns bigint language sql immutable as 'select (case when abs(x) >= 1000000000000000 then x else x * 10 end)::bigint';
  create function pg_temp.d(x numeric) returns bigint language sql immutable as 'select (case when abs(x) >= 1000000000000000 then x else x * 4 end)::bigint';
  create function pg_temp.r(x numeric) returns bigint language sql immutable as 'select (case when abs(x) >= 1000000000000000 then x else x * 2 end)::bigint';

  -- 1) balances, history, running totals and prices
  for t in select * from (values
    ('wallets', 'c', 'coins,paid_coins'), ('wallets', 'd', 'diamonds,wd_diamonds'),
    ('agent_stock', 'c', 'coins,paid_coins'), ('agent_stock', 'd', 'diamonds'), ('agent_stock_purchases', 'c', 'coins'),
    ('agent_stock_requests', 'c', 'coins'), ('agent_sales', 'c', 'coins'),
    ('coin_transfers', 'c', 'coins,fee_coins'), ('coin_transfers', 'd', 'diamonds'),
    ('transactions', 'c', 'coins'), ('transactions', 'd', 'diamonds'), ('payments', 'c', 'coins'),
    ('topup_orders', 'c', 'coins'), ('topup_orders', 'd', 'diamonds'), ('diamond_holds', 'd', 'diamonds'),
    ('diamond_rewards', 'r', 'amount'), ('payouts', 'd', 'diamonds'),
    ('recharge_claims', 'c', 'coins'), ('reels', 'c', 'coins_earned'), ('referral_earnings', 'c', 'coins'),
    ('daily_checkins', 'c', 'reward'), ('level_rewards', 'c', 'coins'), ('host_salaries', 'c', 'gifts,coins'),
    ('game_chests', 'c', 'reward'), ('game_daily', 'c', 'bet,win'), ('game_jackpot_claims', 'c', 'coins'),
    ('game_plays', 'c', 'bet,payout'), ('greedy_bet_log', 'c', 'amount'), ('greedy_bets', 'c', 'amount'),
    ('greedy_results', 'c', 'win,bet'), ('greedy_rounds', 'c', 'pool'), ('crash_bets', 'c', 'amount,win'),
    ('mines_games', 'c', 'bet,win'), ('chicken_games', 'c', 'bet,win'), ('carrom_games', 'c', 'bet'),
    ('room_games', 'c', 'stake'), ('luckybag_grabs', 'c', 'amount'), ('room_box_claims', 'c', 'reward'),
    ('room_support_claims', 'c', 'coins'), ('room_support_week', 'c', 'coins'), ('room_treasure', 'c', 'progress'),
    ('room_treasure_contrib', 'c', 'coins'), ('room_treasure_opens', 'c', 'top_coins'), ('room_rockets', 'c', 'fuel'),
    ('rocket_fuel', 'c', 'coins'), ('rocket_launches', 'c', 'pool'), ('lucky_jackpot', 'c', 'pool,last_amount'),
    ('room_contrib', 'c', 'games,gifts'), ('room_game_log', 'c', 'amount'), ('gift_events', 'c', 'total'),
    ('gala_prizes', 'c', 'score,coins'), ('rooms', 'c', 'score_today'), ('families', 'c', 'points_total,points_week'),
    ('family_members', 'c', 'points_total,points_week'), ('profiles', 'c', 'vip_coins,wealth_xp,charm_xp'),
    ('gifts', 'c', 'price'), ('room_themes', 'c', 'price'), ('room_cover_templates', 'c', 'price'),
    ('fancy_ids', 'c', 'price_30'), ('coin_packs', 'c', 'coins')
  ) as x(tbl, f, c) loop
    select string_agg(format('%I = pg_temp.%s(%I)', trim(c), t.f, trim(c)), ', '), string_agg(format('%I <> 0', trim(c)), ' or ') into cols, cond from unnest(string_to_array(t.c, ',')) c;
    execute format('alter table public.%I disable trigger user', t.tbl);
    execute format('update public.%I set %s where %s', t.tbl, cols, cond);
    execute format('alter table public.%I enable trigger user', t.tbl);
  end loop;
  for t in select * from (values ('store_items'), ('style_items')) as x(tbl) loop
    if exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = t.tbl and column_name = 'currency') then
      execute format($q$update public.%I set price_7 = case when currency = 'diamonds' then pg_temp.d(price_7) else pg_temp.c(price_7) end,
                       price_30 = case when currency = 'diamonds' then pg_temp.d(price_30) else pg_temp.c(price_30) end$q$, t.tbl);
    else
      execute format('update public.%I set price_7 = pg_temp.c(price_7), price_30 = pg_temp.c(price_30)', t.tbl);
    end if;
  end loop;

  -- 2) settings that are coin amounts (from whatever the admin has set now)
  foreach k in array array['banner_gift_min', 'daily_game_loss_cap', 'event_bag_min', 'family_create_cost', 'lucky_jackpot_min',
      'staff_transfer_monthly_max_coins', 'transfer_daily_max_coins', 'transfer_min_coins', 'welcome_bonus', 'checkin_base',
      'checkin_step', 'custom_min_coins', 'free_coin_daily_cap', 'carrom_daily_max', 'host_goal_gifts', 'host_goal_coins',
      'meme_premium_price', 'meme_nowm_price', 'daily_tasks_bonus', 'wheel_cost', 'max_bet'] loop
    update app_settings set value = to_jsonb(pg_temp.c((value #>> '{}')::numeric)) where key = k;
  end loop;
  update app_settings set value = to_jsonb(pg_temp.c((value #>> '{}')::numeric)) where key ~ '(^|_)min_bet$';
  insert into app_settings(key, value) values ('max_bet', '500000000') on conflict (key) do nothing;
  foreach k in array array['rocket_levels', 'room_box_levels', 'vip_levels', 'cp_levels', 'carrom_bets', 'luxcar_chips'] loop
    update app_settings set value = (select jsonb_agg(to_jsonb(pg_temp.c((e #>> '{}')::numeric)) order by n)
      from jsonb_array_elements(value) with ordinality a(e, n)) where key = k;
  end loop;
  update app_settings set value = (select jsonb_agg(jsonb_build_array(pg_temp.c((e ->> 0)::numeric), e -> 1) order by n)
    from jsonb_array_elements(value) with ordinality a(e, n)) where key = 'vip_days';
  update app_settings set value = (select jsonb_agg(jsonb_build_array(e -> 0, pg_temp.c((e ->> 1)::numeric)) order by n)
    from jsonb_array_elements(value) with ordinality a(e, n)) where key = 'points_chests';
  for t in select * from (values ('family_levels', 'points'), ('treasure_levels', 'need'), ('room_support_levels', 'coins,owner,partner'),
      ('host_salary_levels', 'coins,gifts'), ('wheel_prizes', 'coins'), ('daily_tasks', 'coins')) as x(key, f) loop
    select value into v from app_settings where key = t.key;
    continue when v is null;
    foreach col in array string_to_array(t.f, ',') loop
      select jsonb_agg(case when e ? col then jsonb_set(e, array[col], to_jsonb(pg_temp.c((e ->> col)::numeric))) else e end order by n)
        into v from jsonb_array_elements(v) with ordinality a(e, n);
    end loop;
    update app_settings set value = v where key = t.key;
  end loop;
  update app_settings set value = jsonb_set(value, '{daily}', (select jsonb_agg(
      e || jsonb_build_object('need', pg_temp.c((e ->> 'need')::numeric), 'coins', pg_temp.c((e ->> 'coins')::numeric)) order by n)
    from jsonb_array_elements(value -> 'daily') with ordinality a(e, n))) where key = 'recharge_event' and value ? 'daily';
  update app_settings set value = jsonb_set(value, '{prizes}', (select jsonb_agg(
      e || jsonb_build_object('coins', pg_temp.c(coalesce((e ->> 'coins')::numeric, 0))) order by n)
    from jsonb_array_elements(value -> 'prizes') with ordinality a(e, n))) where key = 'gala' and value ? 'prizes';
  foreach k in array array['bet_coins_per_xp', 'buy_coins_per_xp', 'gift_coins_per_xp'] loop
    update app_settings set value = jsonb_set(value, array[k], to_jsonb(pg_temp.c((value ->> k)::numeric))) where key = 'xp_rules' and value ? k;
  end loop;
  update app_settings set value = jsonb_set(value, '{received_diamonds_per_xp}', to_jsonb(pg_temp.d((value ->> 'received_diamonds_per_xp')::numeric)))
   where key = 'xp_rules' and value ? 'received_diamonds_per_xp';
  -- diamond rewards: coin goals x10, rewards x2 (counts such as reel_share_daily stay)
  update app_settings set value = (select jsonb_object_agg(key, case
      when key in ('room_week_coins', 'gifts_week_coins') then to_jsonb(pg_temp.c((val #>> '{}')::numeric))
      when key = 'reel_share_daily' then val
      else to_jsonb(pg_temp.r((val #>> '{}')::numeric)) end)
    from jsonb_each(value) e(key, val)) where key = 'diamond_tasks';

  -- 3) rates
  update app_settings set value = '1000000' where key = 'coins_per_usd';
  update app_settings set value = to_jsonb((value #>> '{}')::numeric / 10) where key in ('coin_bdt_rate', 'agent_bdt_per_million');
  update app_settings set value = to_jsonb(((value #>> '{}')::numeric * 10 / 4)::bigint) where key = 'coins_per_diamond';
  update app_settings set value = to_jsonb(pg_temp.d((value #>> '{}')::numeric))
   where key in ('diamonds_per_usd', 'min_payout_diamonds', 'withdraw_daily_max_diamonds', 'transfer_daily_max_diamonds', 'diamond_exchange_daily_max');
  insert into app_settings(key, value) values ('diamond_rate', '1'), ('diamond_to_coins', '0.3'), ('lucky_diamond_rate', '0.5'), ('lucky_wd_rate', '0.04')
    on conflict (key) do update set value = excluded.value;

  -- 4) amounts written inside functions. Each replacement must be found, or nothing is changed.
  for t in select * from (values
    ('send_gift', 'dia := floor(per * rate)::bigint;', 'dia := floor(per * case when g.category = ''lucky'' then setting_num(''lucky_diamond_rate'', 0.5) else rate end)::bigint;'),
    ('_chest_levels', '1000000, 10000000, 50000000, 100000000, 500000000', '10000000, 100000000, 500000000, 1000000000, 5000000000'),
    ('agent_sell', 'p_coins < 20000 or p_coins > 1000000000', 'p_coins < 200000 or p_coins > 10000000000'),
    ('chicken_start', 'if p_bet > 1000000 then raise exception ''maximum bet is 1000000 coins''', 'if p_bet > 10000000 then raise exception ''maximum bet is 10000000 coins'''),
    ('discount_for', 'spent >= 2000000 then 3 when spent >= 400000 then 2 when spent >= 100000', 'spent >= 20000000 then 3 when spent >= 4000000 then 2 when spent >= 1000000'),
    ('donate_reel', 'p_coins < 1000 then raise exception ''minimum donation is 1000 coins''', 'p_coins < 10000 then raise exception ''minimum donation is 10000 coins'''),
    ('event_bag_create', 'p_count * 100', 'p_count * 1000'),
    ('party_create', 'cnt * 100', 'cnt * 1000'),
    ('home_rooms', 'score_today / 20000.0', 'score_today / 200000.0'),
    ('level_for', '200000.0', '2000000.0'),
    ('wealth_needed', '* 200000)', '* 2000000)'),
    ('room_info', '/ 100000.0', '/ 1000000.0'),
    ('plus_claim_bonus', '100000', '1000000'),
    ('room_box_claim', 'greatest(100,', 'greatest(1000,'),
    ('treasure_spin', '(1000, 2000, 5000, 10000, 20000, 50000)', '(10000, 20000, 50000, 100000, 200000, 500000)'),
    ('custom_topup_quote', '100000000000', '1000000000000'),
    ('user_medals', 'worth 2,000,000 coins'', sent >= 2000000', 'worth 20,000,000 coins'', sent >= 20000000'),
    ('user_medals', 'worth 10,000,000 coins'', sent >= 10000000', 'worth 100,000,000 coins'', sent >= 100000000'),
    ('user_medals', 'worth 1,000,000 diamonds'', recv >= 1000000', 'worth 4,000,000 diamonds'', recv >= 4000000'),
    ('user_medals', 'worth 10,000,000 diamonds'', recv >= 10000000', 'worth 40,000,000 diamonds'', recv >= 40000000')
  ) as x(fn, old, new) loop
    hits := 0;
    for f in select oid from pg_proc where pronamespace = 'public'::regnamespace and proname = t.fn loop
      d := pg_get_functiondef(f.oid);
      if position(t.old in d) > 0 then execute replace(d, t.old, t.new); hits := hits + 1; end if;
    end loop;
    if hits = 0 then raise exception 'coin rate: "%" not found in %', t.old, t.fn; end if;
  end loop;
  for f in select oid from pg_proc where pronamespace = 'public'::regnamespace and proname in ('wheel_info', 'wheel_spin') loop
    d := pg_get_functiondef(f.oid);
    execute replace(replace(d, '>= 2000 order', '>= 20000 order'), '>= 20000 then', '>= 200000 then');
  end loop;
end $mig$;
