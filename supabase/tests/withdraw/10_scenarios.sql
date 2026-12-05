\set ON_ERROR_STOP 1
set client_min_messages = notice;
create table t_results (id serial, ok boolean, msg text);
create function t_ok(c boolean, m text) returns void language plpgsql as $$
begin insert into t_results(ok, msg) values (coalesce(c, false), m); raise notice '% %', case when coalesce(c,false) then 'PASS' else 'FAIL' end, m; end $$;
create function t_err(q text, expect text, m text) returns void language plpgsql as $$
begin
  begin execute q; perform t_ok(false, m || ' (no error raised)');
  exception when others then perform t_ok(sqlerrm ilike '%' || expect || '%', m || ' -> ' || sqlerrm); end;
end $$;
grant all on t_results, t_results_id_seq to authenticated;
grant select on wallets to authenticated;
create function as_user(u uuid) returns void language sql as $$ select set_config('test.uid', u::text, false) $$;
create function w(u uuid) returns wallets language sql as $$ select * from wallets where user_id = u $$;

-- people
insert into profiles(id, username, role, is_owner, verified, created_at) values
 ('00000000-0000-0000-0000-00000000000a', 'owner', 'admin', true, true, now() - interval '60 days'),
 ('00000000-0000-0000-0000-00000000000b', 'super', 'superintendent', false, true, now() - interval '60 days'),
 ('00000000-0000-0000-0000-00000000000c', 'agent', 'agent', false, true, now() - interval '60 days'),
 ('00000000-0000-0000-0000-0000000000a1', 'host', 'user', false, false, now() - interval '30 days'),
 ('00000000-0000-0000-0000-0000000000b1', 'buyer', 'user', false, false, now() - interval '30 days'),
 ('00000000-0000-0000-0000-0000000000b2', 'hostalt', 'user', false, false, now() - interval '30 days'),
 ('00000000-0000-0000-0000-0000000000f1', 'freeuser', 'user', false, false, now() - interval '30 days'),
 ('00000000-0000-0000-0000-0000000000e1', 'newbie', 'user', false, false, now() - interval '1 day'),
 ('00000000-0000-0000-0000-0000000000a2', 'host2', 'user', false, true, now() - interval '30 days');
insert into wallets(user_id) select id from profiles;
insert into user_devices values ('dev-host', '00000000-0000-0000-0000-0000000000a1'), ('dev-host', '00000000-0000-0000-0000-0000000000b2');
insert into gifts(id, name, price, category) values ('rose', 'Rose', 1000000, 'gift'), ('clover', 'Clover', 1000000, 'lucky');
insert into agent_stock(agent_id, coins) values ('00000000-0000-0000-0000-00000000000c', 5000000);   -- old free stock
insert into coin_packs values ('p10', 10, 1220, 5000000, true, 'coins_10');

\echo '--- 1. paid stock: only the owner can record it'
select as_user('00000000-0000-0000-0000-00000000000b');
select t_err($$select admin_stock_sale('00000000-0000-0000-0000-00000000000c', 100000000, 24400, 'bkash', 'TRX1')$$, 'only the owner', 'superintendent cannot create paid stock');
select as_user('00000000-0000-0000-0000-00000000000a');
select admin_stock_sale('00000000-0000-0000-0000-00000000000c', 100000000, 24400, 'bkash', 'TRX1');
select t_err($$select admin_stock_sale('00000000-0000-0000-0000-00000000000c', 1000000, 244, 'bkash', 'TRX1')$$, 'duplicate', 'same trx id cannot be recorded twice');
select t_ok((select coins = 105000000 and paid_coins = 100000000 from agent_stock where agent_id = '00000000-0000-0000-0000-00000000000c'), 'agent stock 105M, of which 100M paid');

\echo '--- 2. agent sells: old free stock goes first'
select as_user('00000000-0000-0000-0000-00000000000c');
select agent_sell((select public_id from profiles where username = 'buyer'), 45000000, 'bkash', 11000);
select t_ok((w('00000000-0000-0000-0000-0000000000b1')).coins = 45000000 and (w('00000000-0000-0000-0000-0000000000b1')).paid_coins = 40000000, 'buyer has 45M coins, 40M paid (5M was free stock)');
select agent_sell((select public_id from profiles where username = 'hostalt'), 10000000, 'bkash', 2440);
select agent_sell((select public_id from profiles where username = 'newbie'), 10000000, 'bkash', 2440);

\echo '--- 3. free coins never become withdrawable'
select _wallet_add('00000000-0000-0000-0000-0000000000f1', 50000000, 0, 'reward', 'daily');
select t_ok((w('00000000-0000-0000-0000-0000000000f1')).paid_coins = 0, 'reward coins are free');

\echo '--- 4. host application'
select as_user('00000000-0000-0000-0000-0000000000a1');
select host_apply('bkash', '01711000001', 'Host One');
select as_user('00000000-0000-0000-0000-0000000000a2');
select t_err($$select host_apply('bkash', '01711000001', 'Copycat')$$, 'already used', 'second host cannot use the same bKash number');
select host_apply('bkash', '01711000002', 'Host Two');
select as_user('00000000-0000-0000-0000-00000000000b');
select t_err($$select admin_host_decide('00000000-0000-0000-0000-0000000000a1', true)$$, 'verify', 'cannot approve a host without ID verification');
update profiles set verified = true where id = '00000000-0000-0000-0000-0000000000a1';
select t_err($$select admin_host_decide('00000000-0000-0000-0000-0000000000a1', true, 10000)$$, 'only the owner', 'superintendent cannot raise the weekly limit');

\echo '--- 5. gifts before approval give no withdrawable credit'
select as_user('00000000-0000-0000-0000-0000000000b1');
select send_gift(null, array['00000000-0000-0000-0000-0000000000a1']::uuid[], 'rose', 1);
select t_ok(not exists (select 1 from diamond_holds), 'no hold while host is pending');
select as_user('00000000-0000-0000-0000-00000000000b');
select admin_host_decide('00000000-0000-0000-0000-0000000000a1', true);
select admin_host_decide('00000000-0000-0000-0000-0000000000a2', true);

\echo '--- 6. free coins to an active host: diamonds yes, withdrawable no'
select as_user('00000000-0000-0000-0000-0000000000f1');
select send_gift(null, array['00000000-0000-0000-0000-0000000000a1']::uuid[], 'rose', 10);
select t_ok(not exists (select 1 from diamond_holds), 'free-coin gift creates no hold');

\echo '--- 7. buyer spends: free first (4M free left), then paid'
select as_user('00000000-0000-0000-0000-0000000000b1');
select send_gift(null, array['00000000-0000-0000-0000-0000000000a1']::uuid[], 'rose', 10);  -- 10M: 4M free + 6M paid
select t_ok((select diamonds = 3000000 and status = 'pending' from diamond_holds order by id desc limit 1), 'hold = 10M x 60% paid x 0.5 = 3M diamonds');
select t_ok((select bdt = 585.6 from diamond_holds order by id desc limit 1), 'hold worth ৳585.60');
select t_ok((w('00000000-0000-0000-0000-0000000000b1')).paid_coins = 34000000, 'buyer paid coins now 34M');

\echo '--- 8. hold is not withdrawable for 14 days'
select as_user('00000000-0000-0000-0000-0000000000a1');
select t_ok((host_wallet()->>'ready_bdt')::numeric = 0 and (host_wallet()->>'hold_bdt')::numeric = 585.6, 'ready ৳0, on hold ৳585.60');

\echo '--- 9. lucky gift: small withdrawable share, coin wins are free'
select as_user('00000000-0000-0000-0000-0000000000b1');
select set_config('test.rand', '0.0001', false);   -- forces a x500 win
select send_gift(null, array['00000000-0000-0000-0000-0000000000a1']::uuid[], 'clover', 10);
select t_ok((select diamonds = 1000000 from diamond_holds order by id desc limit 1), 'lucky gift hold = 10M x 100% paid x 0.10 = 1M');
select t_ok((w('00000000-0000-0000-0000-0000000000b1')).paid_coins = 24000000 and (w('00000000-0000-0000-0000-0000000000b1')).coins = 5024000000, 'x500 lucky win (5B coins) is all free; paid stays 24M');
select set_config('test.rand', '', false);

\echo '--- 10. a 5B free-coin whale still creates zero withdrawable credit'
select send_gift(null, array['00000000-0000-0000-0000-0000000000a1']::uuid[], 'rose', 777);
select t_ok((select count(*) = 2 from diamond_holds), 'free-coin whale gift created no hold');

\echo '--- 11. games: winnings are free'
select _wallet_add('00000000-0000-0000-0000-0000000000b1', -(select coins from wallets where user_id = '00000000-0000-0000-0000-0000000000b1'), 0, 'game_bet', 'greedy');
select _wallet_add('00000000-0000-0000-0000-0000000000b1', 30000000, 0, 'game_win', 'greedy');
select t_ok((w('00000000-0000-0000-0000-0000000000b1')).paid_coins = 0, 'after losing everything, a 30M win is free coins');

\echo '--- 12. same phone as the host: frozen for review'
select as_user('00000000-0000-0000-0000-0000000000b2');
select send_gift(null, array['00000000-0000-0000-0000-0000000000a1']::uuid[], 'rose', 1);
select t_ok((select status = 'flagged' from diamond_holds order by id desc limit 1), 'gift from same-device account is flagged');
select t_ok((select 'same_device' = any(reasons) from fraud_flags where user_id = '00000000-0000-0000-0000-0000000000a1'), 'flag reason: same_device');

\echo '--- 13. new account with paid coins: flagged'
select as_user('00000000-0000-0000-0000-0000000000e1');
select send_gift(null, array['00000000-0000-0000-0000-0000000000a2']::uuid[], 'rose', 10);
select t_ok((select 'new_sender' = any(reasons) from fraud_flags where user_id = '00000000-0000-0000-0000-0000000000a2'), 'new account sending ৳200+ is flagged');

\echo '--- 14. time passes: holds unlock'
update diamond_holds set unlock_at = now() - interval '1 minute';
select as_user('00000000-0000-0000-0000-0000000000a1');
select t_ok((host_wallet()->>'ready_bdt')::numeric = 780.8 and (host_wallet()->>'under_review')::boolean, 'ready ৳780.80 (4M), flagged gift still frozen');
select t_ok((select diamonds_ok from (select (w('00000000-0000-0000-0000-0000000000a1')).wd_diamonds = 4000000 as diamonds_ok) x), 'host wd_diamonds = 4M');

\echo '--- 15. withdraw rules'
select t_err($$select host_withdraw(500)$$, 'Withdrawals are open', 'blocked while withdrawals are switched off');
update app_settings set value = 'true' where key = 'withdraw_enabled';
select t_err($$select host_withdraw(500)$$, 'under review', 'blocked while a flag is open');
select as_user('00000000-0000-0000-0000-0000000000b2');
select t_err($$select host_withdraw(500)$$, 'Approved host', 'normal user cannot withdraw');

select as_user('00000000-0000-0000-0000-00000000000b');
select admin_flag_resolve((select id from fraud_flags where user_id = '00000000-0000-0000-0000-0000000000a1'), false);
select t_ok((select status = 'cleared' from fraud_flags where user_id = '00000000-0000-0000-0000-0000000000a1'), 'flag cleared, gift continues its hold');
select t_ok((select status = 'pending' from diamond_holds where sender_id = '00000000-0000-0000-0000-0000000000b2'), 'cleared hold back to pending');

select as_user('00000000-0000-0000-0000-0000000000a1');
select t_err($$select host_withdraw(400)$$, 'minimum', 'request of ৳400 rejected');
-- top up the host's ready balance for limit tests
update diamond_holds set unlock_at = now() - interval '1 minute' where status = 'pending';
select host_wallet();
select t_err($$select host_withdraw(499)$$, 'minimum', 'request under ৳500 rejected');
select t_err($$select host_withdraw(3500)$$, 'weekly limit', 'request over weekly ৳3000 rejected');
select t_err($$select host_withdraw(2000)$$, 'ready to withdraw', 'request above ready balance rejected');

\echo '--- 16. spending diamonds in the store eats store diamonds first'
select (host_wallet()->>'ready_bdt')::numeric as ready_before \gset
select _wallet_add('00000000-0000-0000-0000-0000000000a1', 0, -1000000, 'store', 'frame');
select t_ok((host_wallet()->>'ready_bdt')::numeric = :ready_before, 'store purchase did not touch ready taka');

select host_withdraw(500);
select t_ok((select count(*) = 1 from payouts where status = 'pending'), 'withdrawal of ৳500 created');
select t_err($$select host_withdraw(500)$$, 'progress', 'second withdrawal the same week blocked');

\echo '--- 17. approval inside the pool'
select as_user('00000000-0000-0000-0000-00000000000b');
select t_err(format($$select admin_update_payout(%s, 'approved')$$, (select id from payouts limit 1)), 'pool', 'no revenue last week -> pool is empty, stays pending');
update agent_stock_purchases set created_at = created_at - interval '7 days';   -- the 24,400 tk came in last week
select t_ok((admin_payout_summary()->>'pool_bdt')::numeric = 9760, 'pool = 40% of ৳24,400 = ৳9,760');
select as_user('00000000-0000-0000-0000-0000000000a1');
select t_err(format($$select admin_update_payout(%s, 'approved')$$, (select id from payouts limit 1)), 'admin or superintendent', 'host cannot approve');
select as_user('00000000-0000-0000-0000-00000000000b');
select t_err(format($$select admin_update_payout(%s, 'paid')$$, (select id from payouts limit 1)), 'transaction ID', 'cannot mark paid without bKash trx id');
select admin_update_payout((select id from payouts limit 1), 'approved');
select admin_update_payout((select id from payouts limit 1), 'paid', null, 'BK123');
select t_ok((admin_payout_summary()->>'used_bdt')::numeric = 500, 'pool used ৳500');

\echo '--- 18. big payout needs the owner; reject returns diamonds'
update payouts set week_start = week_start - interval '7 days';   -- pretend last week's
select as_user('00000000-0000-0000-0000-0000000000a1');
update hosts set weekly_max_bdt = 5000 where user_id = '00000000-0000-0000-0000-0000000000a1';
select _wallet_add('00000000-0000-0000-0000-0000000000a1', 0, 20000000, 'gift_received', 'x');
update wallets set wd_diamonds = wd_diamonds + 15000000 where user_id = '00000000-0000-0000-0000-0000000000a1';
select host_withdraw(2500);
select as_user('00000000-0000-0000-0000-00000000000b');
select t_err(format($$select admin_update_payout(%s, 'approved')$$, (select max(id) from payouts)), 'need the owner', 'superintendent cannot approve ৳2,500');
select (w('00000000-0000-0000-0000-0000000000a1')).wd_diamonds as wd_before \gset
select admin_update_payout((select max(id) from payouts), 'rejected', 'test');
select t_ok((w('00000000-0000-0000-0000-0000000000a1')).wd_diamonds = :wd_before + (select diamonds from payouts where id = (select max(id) from payouts)), 'rejected payout returns withdrawable diamonds');

\echo '--- 19. pool cannot be overspent'
update app_settings set value = '0.01' where key = 'payout_pool_pct';  -- pool ৳244
select as_user('00000000-0000-0000-0000-0000000000a1');
update payouts set week_start = week_start - interval '7 days' where status = 'rejected';
select host_withdraw(500);
select as_user('00000000-0000-0000-0000-00000000000a');
select t_err(format($$select admin_update_payout(%s, 'approved')$$, (select max(id) from payouts)), 'pool', 'even the owner cannot approve above the pool');
update app_settings set value = '0.40' where key = 'payout_pool_pct';

\echo '--- 20. refund takes back coins and voids holds'
insert into payments(id, user_id, provider, pack_id, amount, currency, coins, provider_ref) values
 ('11111111-1111-1111-1111-111111111111', '00000000-0000-0000-0000-0000000000a2', 'google_play', 'p10', 10, 'USD', 5000000, 'tok1');
update profiles set role = 'user' where id = '00000000-0000-0000-0000-0000000000a2';
select complete_payment('11111111-1111-1111-1111-111111111111', 'tok1', '{}');
select t_ok((w('00000000-0000-0000-0000-0000000000a2')).paid_coins = 5000000, 'Google Play purchase is paid coins');
select as_user('00000000-0000-0000-0000-0000000000a2');
select send_gift(null, array['00000000-0000-0000-0000-0000000000a1']::uuid[], 'rose', 1);
select as_user('00000000-0000-0000-0000-00000000000a');
select admin_refund_payment('11111111-1111-1111-1111-111111111111', 'chargeback');
select t_ok((select status = 'void' from diamond_holds where sender_id = '00000000-0000-0000-0000-0000000000a2' order by id desc limit 1), 'refund voids the hold from that buyer');
select t_ok((w('00000000-0000-0000-0000-0000000000a2')).paid_coins = 0, 'refund removed paid coins');

\echo '--- 21. app users cannot touch money directly'
select as_user('00000000-0000-0000-0000-0000000000a1');
set role authenticated;
select t_err($$update wallets set wd_diamonds = 999999999$$, 'permission denied', 'cannot edit wallet');
select t_err($$select _wallet_add(auth.uid(), 1000, 1000, 'payout', 'x')$$, 'permission denied', 'cannot call internal wallet writer');
select t_err($$select _release_holds(auth.uid())$$, 'permission denied', 'cannot call release directly');
select t_err($$select pay_account from hosts$$, 'permission denied', 'cannot read other hosts'' bKash numbers');
select t_err($$update hosts set pay_account = '01999999999'$$, 'permission denied', 'cannot change own payout number');
select t_err($$insert into diamond_holds(host_id, sender_id, diamonds, unlock_at) values (auth.uid(), auth.uid(), 1, now())$$, 'permission denied', 'cannot insert holds');
reset role;

\echo '--- 22. pair daily limit flags heavy gifting between two people'
select _wallet_add('00000000-0000-0000-0000-0000000000b1', 100000000, 0, 'agent_buy', 'x'); select _mark_paid('00000000-0000-0000-0000-0000000000b1', 100000000);
select as_user('00000000-0000-0000-0000-0000000000b1');
select send_gift(null, array['00000000-0000-0000-0000-0000000000a2']::uuid[], 'rose', 99);
select t_ok((select 'pair_daily_high' = any(reasons) from fraud_flags where user_id = '00000000-0000-0000-0000-0000000000a2' and other_id = '00000000-0000-0000-0000-0000000000b1'), '৳9,662 in one day between one pair is flagged');

\echo '--- 23. staff sender is flagged'
select _wallet_add('00000000-0000-0000-0000-00000000000c', 10000000, 0, 'agent_buy', 'x'); select _mark_paid('00000000-0000-0000-0000-00000000000c', 10000000);
select as_user('00000000-0000-0000-0000-00000000000c');
select send_gift(null, array['00000000-0000-0000-0000-0000000000a1']::uuid[], 'rose', 1);
select t_ok((select 'staff_sender' = any(reasons) from fraud_flags where other_id = '00000000-0000-0000-0000-00000000000c'), 'agent gifting a host is flagged');

\echo '--- 24. admin-made coins are never paid'
select as_user('00000000-0000-0000-0000-00000000000a');
select store_transfer((select public_id from profiles where username = 'freeuser'), 1000000, 0);
select t_ok((w('00000000-0000-0000-0000-0000000000f1')).paid_coins = 0, 'coins sent by admin are free');

\echo '--- 25. invariants'
select t_ok(not exists (select 1 from wallets where paid_coins > coins or wd_diamonds > diamonds or paid_coins < 0 or wd_diamonds < 0), 'paid <= coins and wd <= diamonds everywhere');
select t_ok((select coalesce(sum(amount_bdt + agency_bdt), 0) from payouts where status in ('approved','paid')) <= floor(24400 * 0.4), 'total approved never above pool');

\echo '=== SUMMARY ==='
select count(*) filter (where ok) as passed, count(*) filter (where not ok) as failed from t_results;
select msg from t_results where not ok;
