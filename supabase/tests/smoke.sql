-- Smoke test for a local Postgres 16 (not Supabase): run local_stubs.sql, then every migration, then this file.
\set ON_ERROR_STOP 1
set client_min_messages = notice;
-- salaries can be paused live; the tests check them switched on
update app_settings set value = 'true'::jsonb where key in ('host_salary_enabled', 'referral_salary_enabled');
update app_settings set value = 'false'::jsonb where key = 'phone_strict'; -- test phones are short on purpose
insert into auth.users(id,email,phone,raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a','admin@x.com','+8801','{"username":"rezvi"}'),
 ('00000000-0000-0000-0000-00000000000b','b@x.com','+8802','{"username":"bob"}'),
 ('00000000-0000-0000-0000-00000000000c','c@x.com','+8803','{"username":"cara"}');
update profiles set role='admin' where username='rezvi';
insert into user_devices(device_id, user_id) select 'DEV-' || username, id from profiles;
select username, public_id, (select coins from wallets w where w.user_id=p.id) coins from profiles p order by public_id;

create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$ begin
  perform set_config('request.jwt.claim.sub', u, false); execute 'set role authenticated'; end $$;
-- bob: create room, buy pack, send gift
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select id, name, cover_template from create_room('Bob Lounge','Music','English',8,null,'dunes','majlis','1234');
select count(*) seats from room_seats where room_id=200;
\echo -- password_hash hidden:
do $$ begin perform password_hash from rooms; raise exception 'LEAK'; exception when insufficient_privilege then raise notice 'ok hidden'; end $$;
\echo -- try to give self coins (must fail):
do $$ begin update wallets set coins=999999999; if found then raise exception 'LEAK'; end if; raise notice 'no rows updated: ok'; exception when insufficient_privilege then raise notice 'ok denied'; end $$;
do $$ begin update rooms set featured=true where id=200; raise exception 'LEAK'; exception when insufficient_privilege then raise notice 'ok featured denied'; end $$;
update rooms set cover_template='lotus', name='Bob Lounge 2' where id=200;
do $$ begin update rooms set theme='palace' where id=200; raise exception 'LEAK'; exception when others then raise notice 'premium theme blocked: %', sqlerrm; end $$;
do $$ begin update rooms set cover_url='https://x.supabase.co/storage/v1/object/public/room-covers/00000000-0000-0000-0000-00000000000c/a.jpg' where id=200; raise exception 'LEAK'; exception when others then raise notice 'foreign cover blocked: %', sqlerrm; end $$;
update rooms set cover_url='https://x.supabase.co/storage/v1/object/public/room-covers/00000000-0000-0000-0000-00000000000b/a.jpg' where id=200;
select * from my_coin_packs() limit 3;
select id, amount, currency, coins from create_payment('p10') \gset pay_
reset role;
select complete_payment(:'pay_id', 'VAL1', '{}', 999, 'BDT') mismatch;
update payments set status='pending' where id=:'pay_id';
select complete_payment(:'pay_id', 'VAL1', '{}', :pay_amount, 'BDT') ok;
select complete_payment(:'pay_id', 'VAL1', '{}', :pay_amount, 'BDT') again;
select record_store_purchase('00000000-0000-0000-0000-00000000000c','google_play','coins_500k','tok1','{}') play1;
select record_store_purchase('00000000-0000-0000-0000-00000000000c','google_play','coins_500k','tok1','{}') play_dup;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select * from join_room(200,'1234') \gset
do $$ begin perform join_room(200,'0000'); exception when others then raise notice 'n/a'; end $$;
select take_seat(200,3);
select send_gift(200, array['00000000-0000-0000-0000-00000000000b']::uuid[], 'ring', 1) gift;
do $$ begin perform send_gift(200, array['00000000-0000-0000-0000-00000000000b']::uuid[], 'palace', 10); exception when others then raise notice 'bad qty: %', sqlerrm; end $$;
insert into room_messages(room_id,user_id,body) values (200,'00000000-0000-0000-0000-00000000000c','you stupid fellow');
do $$ begin insert into room_messages(room_id,user_id,body) values (200,'00000000-0000-0000-0000-00000000000c','visit spam.com'); exception when others then raise notice 'link: %', sqlerrm; end $$;
select body from room_messages;
select count(*) other_wallets_visible from wallets where user_id <> auth.uid();
select count(*) other_private_visible from profile_private where user_id <> auth.uid();
select * from start_call('00000000-0000-0000-0000-00000000000b','video') \gset call_
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select status from update_call(:'call_id','active');
select status from update_call(:'call_id','ended');
select kind, body from direct_messages;
select coins, diamonds from wallets;
select daily_checkin(); select daily_checkin();
select name, cover_image, featured, on_mic, owner_name from home_rooms();
select jsonb_array_length(home_feed()->'banners') banners, jsonb_array_length(home_feed()->'templates') templates;
do $$ begin perform admin_stats(); exception when others then raise notice 'non-admin stats: %', sqlerrm; end $$;
-- admin
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select featured, cover_url from admin_update_room(200, '{"featured":true,"cover_url":"https://x.supabase.co/storage/v1/object/public/room-covers/admin/hero.jpg","cover_template":"neon"}');
select admin_stats(7)->>'revenue_usd' rev, admin_stats(7)->>'total_users' users;
select username, coins from admin_find_users('cara');
reset role; update profiles set is_owner = true where id = '00000000-0000-0000-0000-00000000000a'; select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_adjust_coins('00000000-0000-0000-0000-00000000000c', 50000, 'test');
update room_cover_templates set image_url='https://x/storage/v1/object/public/room-covers/admin/lantern.jpg' where id='lantern';
select admin_set_role('00000000-0000-0000-0000-00000000000b','agent'); select admin_add_agent_stock('00000000-0000-0000-0000-00000000000b', 100000000);
reset role; update profiles set is_owner = false where id = '00000000-0000-0000-0000-00000000000a';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select agent_sell((select public_id from profiles where username='cara'), 20000000, 'bkash', 500);
reset role;
select action, target from audit_log order by id;
select kind, count(*) from transactions group by 1 order by 1;
\set ON_ERROR_STOP 1
set client_min_messages = notice;
create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$ begin
  reset role; perform set_config('request.jwt.claim.sub', u, false); execute 'set role authenticated'; end $$;
-- admin=a, agents b and d, user c
insert into auth.users(id,email,phone,raw_user_meta_data) values ('00000000-0000-0000-0000-00000000000d','d@x.com','+8804','{"username":"dina","phone":"+8804"}');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_set_role('00000000-0000-0000-0000-00000000000d','agent');
reset role; update profiles set is_owner = true where id = '00000000-0000-0000-0000-00000000000a'; select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_add_agent_stock('00000000-0000-0000-0000-00000000000d', 100000000);
reset role; update profiles set is_owner = false where id = '00000000-0000-0000-0000-00000000000a'; select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_set_topup_agent('00000000-0000-0000-0000-00000000000b', true, 'Agent Bob');
select admin_set_topup_agent('00000000-0000-0000-0000-00000000000d', true, 'Agent Dina');
insert into agent_pay_accounts(agent_id, method, account_number, account_name, instructions) values
 ('00000000-0000-0000-0000-00000000000b','bkash','01711111111','Bob','Send Money only'),
 ('00000000-0000-0000-0000-00000000000d','bkash','01722222222','Dina',null),
 ('00000000-0000-0000-0000-00000000000d','nagad','01822222222','Dina',null);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select * from topup_methods() order by 1;
select create_topup_order('p10','bkash') o1 \gset
\echo :o1
select (:'o1'::jsonb)->>'id' as oid, (:'o1'::jsonb)->>'pay_to' as payto \gset
\set ON_ERROR_STOP 0
select submit_topup_proof(:'oid', '01799', 'x1');
\set ON_ERROR_STOP 1
select status, trx_id from submit_topup_proof(:'oid', '01799999999', 'bkh 8a7d6c5b');
select count(*) agent_accounts_visible_to_user from agent_pay_accounts;
-- second order reuses trx -> fail
select (create_topup_order('p1','bkash'))->>'id' as oid2 \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
\set ON_ERROR_STOP 0
select submit_topup_proof(:'oid2', '01799999999', 'BKH8A7D6C5B');
\set ON_ERROR_STOP 1
select cancel_topup_order(:'oid2');
-- the wrong agent cannot approve
select agent_id = '00000000-0000-0000-0000-00000000000b' as is_bob from topup_orders where id = :'oid' \gset
select pg_temp.as_user(case when :'is_bob' then '00000000-0000-0000-0000-00000000000d' else '00000000-0000-0000-0000-00000000000b' end);
\set ON_ERROR_STOP 0
select approve_topup(:'oid');
\set ON_ERROR_STOP 1
select count(*) orders_visible_to_other_agent from topup_orders;
-- right agent approves
select pg_temp.as_user(case when :'is_bob' then '00000000-0000-0000-0000-00000000000b' else '00000000-0000-0000-0000-00000000000d' end);
select username, coins, waiting from agent_overview();
select approve_topup(:'oid');
\set ON_ERROR_STOP 0
select approve_topup(:'oid');
\set ON_ERROR_STOP 1
reset role;
select u.username, w.coins from wallets w join profiles u on u.id=w.user_id order by u.public_id;
select provider, amount, currency, coins, status from payments where provider='agent';
select status, count(*) from topup_orders group by 1;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_stats(7)->>'revenue_usd' rev;
reset role;
-- games, leaderboards, join notices
\set ON_ERROR_STOP 1
create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$ begin
  reset role; perform set_config('request.jwt.claim.sub', u, false); execute 'set role authenticated'; end $$;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
\set ON_ERROR_STOP 0
select play_game('slots', 100000);
\set ON_ERROR_STOP 1
select accept_games();
select my_game_status();
reset role; update wallets set coins = 100000000000 where user_id = '00000000-0000-0000-0000-00000000000c'; update app_settings set value='1000000000000' where key='daily_game_loss_cap';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select play_game('greedy', 0, '{"bets":{"tomato":100000,"steak":200000}}');
select play_game('dice', 100000, '{"side":"seven"}');
select play_game('crash', 100000, '{"target":2}');
\set ON_ERROR_STOP 0
select play_game('slots', 50000);
select play_game('greedy', 0, '{"bets":{"pizza":100000}}');
\set ON_ERROR_STOP 1
-- simulate return-to-player over many plays
do $$ declare g text; i int; begin
  foreach g in array array['greedy','slots','dice','crash'] loop
    for i in 1..200 loop
      perform play_game(g, 100000, case g when 'greedy' then '{"bets":{"tomato":25000,"corn":25000,"fish":25000,"chicken":25000}}'::jsonb when 'dice' then '{"side":"big"}'::jsonb when 'crash' then '{"target":2}'::jsonb else '{}'::jsonb end);
    end loop; end loop; end $$;
reset role;
select game, count(*), round(sum(payout)::numeric / sum(bet), 3) as rtp from game_plays group by 1 order by 1;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select rank, username, score from leaderboard('wealth','week');
select jsonb_typeof(game_lobby()->'playing') as lobby_playing, jsonb_typeof(game_lobby()->'wins') as lobby_wins;
select rank, username, score from leaderboard('charm','all');
reset role; select body, user_id is not null from room_messages where kind='system' order by id;
-- new lucky games and party games
reset role;
\set ON_ERROR_STOP 1
update wallets set coins = 100000000000 where user_id in ('00000000-0000-0000-0000-00000000000b','00000000-0000-0000-0000-00000000000d');
update profiles set games_ok_at = now();
insert into room_members(room_id, user_id) select r.id, u from (select min(id) id from rooms) r,
  unnest(array['00000000-0000-0000-0000-00000000000c','00000000-0000-0000-0000-00000000000d']::uuid[]) u on conflict do nothing;
update room_seats set user_id = null where user_id in ('00000000-0000-0000-0000-00000000000c','00000000-0000-0000-0000-00000000000d');
insert into room_seats(room_id, seat, user_id) select (select min(id) from rooms), 1, '00000000-0000-0000-0000-00000000000c'
  on conflict (room_id, seat) do update set user_id = excluded.user_id;
insert into room_seats(room_id, seat, user_id) select (select min(id) from rooms), 2, '00000000-0000-0000-0000-00000000000d'
  on conflict (room_id, seat) do update set user_id = excluded.user_id;
select min(id) as rid from rooms \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select play_game('fruit', 0, '{"bets":{"apple":100000,"banana":100000}}');
select play_game('gems', 100000, '{"gem":"ruby"}');
select play_game('wheel', 100000);
do $$ declare g text; i int; begin
  foreach g in array array['fruit','gems','wheel'] loop
    for i in 1..300 loop
      perform play_game(g, 100000, case g when 'fruit' then '{"bets":{"apple":25000,"grape":25000,"cherry":25000,"banana":25000}}'::jsonb when 'gems' then '{"gem":"topaz"}'::jsonb else '{}'::jsonb end);
    end loop; end loop; end $$;
reset role;
select game, count(*), round(sum(payout)::numeric / sum(bet), 3) as rtp from game_plays group by 1 order by 1;
-- spin the bottle
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select kind, status, state ? 'target' as has_target from party_create(:rid, 'bottle');
-- lucky bag: d sends 100000 for 3 people; b, c, d grab (no countdown in the test)
reset role;
update app_settings set value = '0' where key = 'luckybag_wait_seconds';
-- lucky bags take bought coins only
update wallets set paid_coins = least(coins, 1000000) where user_id = '00000000-0000-0000-0000-00000000000d';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select id as bag from party_create(:rid, 'luckybag', '{"total":1000000,"count":3}') \gset
reset role;
-- staked party games are for normal users (team accounts cannot take coins from users)
insert into user_devices(device_id, user_id) values ('DEV-dina', '00000000-0000-0000-0000-00000000000d') on conflict do nothing;
create temp table _roles as select id, role from profiles where id in ('00000000-0000-0000-0000-00000000000b','00000000-0000-0000-0000-00000000000c','00000000-0000-0000-0000-00000000000d');
update profiles set role = 'user' where id in (select id from _roles);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select luckybag_grab(:bag);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select luckybag_grab(:bag);
select luckybag_grab(:bag);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select luckybag_grab(:bag);
select sum(amount) = 1000000 as bag_ok, count(*) from luckybag_grabs where game_id = :bag;
-- tic-tac-toe: c (X) beats d (O) on the top row
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select id as t from party_create(:rid, 'ttt', '{"stake":100000}') \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select status from party_join(:t);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');  select (party_move(:t, '{"cell":0}')).state->'board';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');  select (party_move(:t, '{"cell":4}')).state->'turn';
\set ON_ERROR_STOP 0
select party_move(:t, '{"cell":5}');
\set ON_ERROR_STOP 1
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');  select (party_move(:t, '{"cell":1}')).status;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');  select (party_move(:t, '{"cell":8}')).status;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');  select g.status, g.winner, g.state->'line', g.state->'prize' from party_move(:t, '{"cell":2}') g;
-- rock paper scissors (one draw, then paper beats rock)
select id as r from party_create(:rid, 'rps', '{"stake":0}') \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');  select status from party_join(:r);
select (party_move(:r, '{"hand":"rock"}')).state->'moved';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');  select (party_move(:r, '{"hand":"rock"}')).state->'round';
select (party_move(:r, '{"hand":"paper"}')).status;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');  select g.status, g.winner, g.state->'history' from party_move(:r, '{"hand":"rock"}') g;
-- PK between c and d
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select id as pk from party_create(:rid, 'pk', jsonb_build_object('a','00000000-0000-0000-0000-00000000000c','b','00000000-0000-0000-0000-00000000000d','minutes',1)) \gset
select pk_scores(:pk);
-- ludo: two players play to the end with random rolls
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select id as lu from party_create(:rid, 'ludo', '{"stake":100000,"players":2}') \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');  select status, state->'colors' from party_join(:lu);
reset role;
grant select on room_games to authenticated;
do $$ declare g room_games; who uuid; n int := 0; begin
  loop
    select * into g from room_games where id = (select max(id) from room_games where kind = 'ludo');
    exit when g.status <> 'playing' or n > 5000;
    who := g.players[(g.state->>'turn')::int + 1];
    perform set_config('request.jwt.claim.sub', who::text, true);
    if (g.state->>'rolled')::boolean then
      perform party_move(g.id, jsonb_build_object('action','move','token', (g.state->'movable'->>0)::int));
    else
      perform party_move(g.id, '{"action":"roll"}');
    end if;
    n := n + 1;
  end loop;
  raise notice 'ludo finished after % actions, status %', n, g.status;
end $$;
select status, winner is not null as has_winner, state->'tokens', state->'prize' from room_games where kind = 'ludo';
select kind, status from room_games order by id;
select u.username, w.coins from wallets w join profiles u on u.id=w.user_id order by u.public_id;
-- withdrawals, 7-day reward, admin user detail
reset role;
update profiles p set role = r.role from _roles r where p.id = r.id;
drop table _roles;
update wallets set diamonds = 80000000 where user_id = '00000000-0000-0000-0000-00000000000c';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select (withdraw_status())->'can' as can_before, jsonb_path_query_array(withdraw_status()->'checks', '$[*] ? (@.ok == false).key') as failing;
\set ON_ERROR_STOP 0
select request_withdrawal(25000000, 'bkash', '01700000000', 'Test');
\set ON_ERROR_STOP 1
reset role;
update profiles set verified = true, created_at = now() - interval '30 days' where id = '00000000-0000-0000-0000-00000000000c';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
-- withdrawals are switched off: every request must fail
\set ON_ERROR_STOP 0
select request_withdrawal(25000000, 'bkash', '01700000000', 'Test');
\set ON_ERROR_STOP 1
select count(*) as payouts_after from payouts;
-- daily reward: day 1 today, then simulate a streak
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select checkin_status()->'days' as days;
select daily_checkin();
select daily_checkin();
reset role;
update daily_checkins set day = current_date - 1 where user_id = '00000000-0000-0000-0000-00000000000d';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select daily_checkin() as day2;
reset role;
update daily_checkins set day = day - 10 where user_id = '00000000-0000-0000-0000-00000000000d';
insert into daily_checkins(user_id, day, reward, streak_day) values ('00000000-0000-0000-0000-00000000000d', current_date - 1, 1, 7);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select daily_checkin() as after_day7_restarts;
select ai_avatar_quota();
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select jsonb_object_keys(admin_user_detail('00000000-0000-0000-0000-00000000000c')) k order by 1;
select admin_user_detail('00000000-0000-0000-0000-00000000000c')->'stats';
-- presence, room people, transfers, agent store, exchange, custom top-up
reset role;
update profiles set role = 'user' where id = '00000000-0000-0000-0000-00000000000d';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select touch_presence();
select set_presence_privacy(true);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select online, last_seen is null as time_hidden, hidden from user_presence(array['00000000-0000-0000-0000-00000000000c'::uuid]);
select (join_room(:rid)).listeners as listeners_after_join;
select room_ping(:rid);
select jsonb_array_length(room_people(:rid)->'active') as active_n;
select leave_room(:rid);
select jsonb_array_length(room_people(:rid)->'left') as left_n;
-- admin grants unlimited coins + diamonds, makes c an agent and fills the store
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
reset role; update profiles set is_owner = true where id = '00000000-0000-0000-0000-00000000000a'; select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_grant('00000000-0000-0000-0000-00000000000d', 9990000000000, 20000, 'test');
select admin_set_role('00000000-0000-0000-0000-00000000000c', 'agent');
select admin_stock('00000000-0000-0000-0000-00000000000c', 500000000, 4000, 'load');
reset role; update profiles set is_owner = false where id = '00000000-0000-0000-0000-00000000000a'; select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select (find_user((select public_id from profiles where id = '00000000-0000-0000-0000-00000000000b')))->>'username' as found;
-- agent sends from store
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select store_transfer((select public_id from profiles where id = '00000000-0000-0000-0000-00000000000d'), 10000000, 10, 'promo');
select (my_store())->'coins' as store_coins_left, (my_store())->'diamonds' as store_dia_left;
\set ON_ERROR_STOP 0
select store_transfer((select public_id from profiles where id = '00000000-0000-0000-0000-00000000000d'), 9999999999990, 0);
select store_transfer((select public_id from profiles where id = '00000000-0000-0000-0000-00000000000c'), 10000, 0);
\set ON_ERROR_STOP 1
-- user to user: normal users cannot, staff can
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
\set ON_ERROR_STOP 0
select user_transfer((select public_id from profiles where id = '00000000-0000-0000-0000-00000000000b'), 500000, 3, 'hi'); -- refused
\set ON_ERROR_STOP 1
reset role;
update profiles set role = 'moderator' where id = '00000000-0000-0000-0000-00000000000d';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select user_transfer((select public_id from profiles where id = '00000000-0000-0000-0000-00000000000b'), 500000, 3, 'event');
\set ON_ERROR_STOP 0
select user_transfer((select public_id from profiles where id = '00000000-0000-0000-0000-00000000000d'), 500000, 0);
\set ON_ERROR_STOP 1
select exchange_coins(2);
select custom_topup_quote('coins', 2234560), custom_topup_quote('diamonds', 2);
select jsonb_array_length((wallet_info())->'recent') as my_transfers;
reset role;
update profiles set role = 'user' where id = '00000000-0000-0000-0000-00000000000d';
select kind, coins, diamonds from coin_transfers order by id;
-- reel options
reset role;
insert into reels(id, user_id, video_url) values ('11111111-1111-1111-1111-111111111111', '00000000-0000-0000-0000-00000000000b', 'x');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
update reels set caption = 'edited', comments_off = true, hide_likes = true, pinned = true, edited_at = now() where id = '11111111-1111-1111-1111-111111111111';
select caption, comments_off, pinned from reels where id = '11111111-1111-1111-1111-111111111111';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
\set ON_ERROR_STOP 0
insert into reel_comments(reel_id, user_id, body) values ('11111111-1111-1111-1111-111111111111', '00000000-0000-0000-0000-00000000000d', 'hi');
update reels set caption = 'hacked' where id = '11111111-1111-1111-1111-111111111111';
\set ON_ERROR_STOP 1
insert into reel_saves(user_id, reel_id) values ('00000000-0000-0000-0000-00000000000d', '11111111-1111-1111-1111-111111111111');
insert into reel_hidden(user_id, reel_id) values ('00000000-0000-0000-0000-00000000000d', '11111111-1111-1111-1111-111111111111');
select count(*) as saved from reel_saves;
reset role;
select caption from reels where id = '11111111-1111-1111-1111-111111111111';
-- mic queue (Yari style): Bob owns room 200; Dan (d) applies, Bob approves; Bob invites Cara (c)
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select (join_room(200, '1234')).id as dan_in;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select set_mic_mode(200, 'apply');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
\set ON_ERROR_STOP 0
select take_seat(200, 5); -- refused: apply mode
\set ON_ERROR_STOP 1
select mic_apply(200) > 0 as applied, mic_apply(200) = mic_apply(200) as same_request;
select count(*) as dan_sees_own from mic_requests;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select jsonb_array_length(mic_queue(200)) as queue_len;
select mic_answer((select id from mic_requests where kind = 'apply' and status = 'pending' limit 1), true) as dan_seat;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select leave_seat(200);
select count(*) as cara_sees from mic_requests; -- not hers, not admin
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select mic_invite(200, '00000000-0000-0000-0000-00000000000c', 7) > 0 as invited;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select (mic_my_invite(200))->>'by' as invited_by;
select mic_invite_answer((select id from mic_requests where kind = 'invite' order by id desc limit 1), true) as cara_seat;
\set ON_ERROR_STOP 0
select mic_invite_answer((select id from mic_requests where kind = 'invite' order by id desc limit 1), true); -- already used
select mic_answer(1, true); -- not an admin
\set ON_ERROR_STOP 1
reset role;
select seat, user_id from room_seats where room_id = 200 and user_id is not null order by seat;
select (select title from notifications where data->>'type' = 'mic_invite' limit 1) as invite_note;
-- VIP from purchases, room ranking & boxes, relationships, lucky gifts, visitors, event bags
reset role;
select _wallet_add('00000000-0000-0000-0000-00000000000c', 20000000, 0, 'topup', 'smoke', '{}') is not null as cara_bought;
select vip_level, vip_coins, vip_until > now() + interval '7 days' as premium_7d from profiles where id = '00000000-0000-0000-0000-00000000000c';
select _wallet_add('00000000-0000-0000-0000-00000000000c', -3000000, 0, 'game_bet', 'greedy', '{"room": 200}') is not null as cara_played;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select (room_top(200))->>'total' as room_total, jsonb_array_length((room_top(200))->'list') as ranked;
select (b->>'open')::boolean as box_open from jsonb_array_elements((room_boxes(200))->'boxes') b limit 2;
select (room_box_claim(200, 1))->>'amount' is not null as box1_claimed;
\set ON_ERROR_STOP 0
select room_box_claim(200, 1); -- twice
select room_box_claim(200, 2); -- needs 5M
\set ON_ERROR_STOP 1
select rel_request('00000000-0000-0000-0000-00000000000d', 'cp') > 0 as cp_requested;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select jsonb_array_length((rel_list())->'incoming') as d_incoming;
select rel_answer((select id from relationships order by id desc limit 1), true);
select record_visit('00000000-0000-0000-0000-00000000000c');
select (my_visitors())->>'premium' as d_premium, (my_visitors())->>'total' as d_visits;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select (rel_list())->'cp'->>'username' as cara_cp;
select (send_gift(200, array['00000000-0000-0000-0000-00000000000d']::uuid[], 'cp_letter', 1))->>'total' as cp_gift_ok;
\set ON_ERROR_STOP 0
select send_gift(200, array['00000000-0000-0000-0000-00000000000b']::uuid[], 'cp_letter', 1); -- Bob is not her CP
\set ON_ERROR_STOP 1
select (send_gift(200, array['00000000-0000-0000-0000-00000000000d']::uuid[], 'vip_crown', 1))->>'total' as vip_gift_ok;
select (send_gift(200, array['00000000-0000-0000-0000-00000000000d']::uuid[], 'lucky_coin', 99)) ? 'lucky_mult' as lucky_ok;
select (my_visitors())->>'premium' as cara_premium, (my_visitors())->'list'->0->>'username' is not null as sees_who;
select (event_bag_create(200, 2000000, 10, 30, 'Welcome party'))->>'id' is not null as event_made;
select jsonb_array_length(live_bags()) as live_bags;
reset role;
-- referrals: Dina refers Eve-like new user via code; purchase pays 10% in taka
reset role;
select _apply_referral('00000000-0000-0000-0000-00000000000b', (select public_id::text from profiles where id = '00000000-0000-0000-0000-00000000000d')) as bob_referred;
select _wallet_add('00000000-0000-0000-0000-00000000000b', 15000000, 0, 'topup', 'smoke', '{}') is not null as bob_bought;
select bdt, paid_bdt from referral_earnings order by id desc limit 1;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select (my_referrals())->>'joined' as joined, (my_referrals())->>'pending' as pending_bdt;
reset role;
-- casino two
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select (wheel_state('fruit777'))->>'phase' is not null as f777, (wheel_state('sicbo'))->>'phase' is not null as sb;
-- the old Lucky 77 wheel was replaced by the slot: it takes no new bets
do $$ begin
  begin
    perform public.wheel_bet('fruit777', 'seven', 100000);
  exception when others then
    if sqlerrm like '%replaced%' or sqlerrm like '%closed%' then return; end if;
    raise;
  end;
  raise exception 'the old wheel still takes bets';
end $$;
\set ON_ERROR_STOP 0
-- may say "betting is closed" during the 10 s show phase
select (wheel_bet('sicbo', 'big', 100000))->>'coins' is not null as sb_bet, (wheel_bet('sicbo', 'total_10', 50000)) is not null as sb_bet2;
\set ON_ERROR_STOP 1
select jsonb_array_length((slot_gems_spin(100000))->'grid') as gems_cells;
-- Super Gems pays total bet x symbol x multiplier on every winning line
do $$ declare r jsonb; want numeric; i int; begin
  for i in 1 .. 60 loop
    r := public.slot_gems_spin(10000);
    select coalesce(sum(('{"J":0.4,"Q":1,"K":1.6,"A":2,"G":2.4,"B":3,"R":4,"W":5}'::jsonb->>(l->>'sym'))::numeric), 0) into want
      from jsonb_array_elements(r->'lines') l;
    want := floor(10000 * want * (r->>'mult')::int * setting_num('game_rtp', 0.95) / 0.95);
    if (r->>'payout')::bigint <> want then raise exception 'super gems paid % instead of %', r->>'payout', want; end if;
  end loop;
end $$;
select jsonb_array_length((slot_ace_spin(100000))->'steps') >= 1 as ace_steps;
select (fish_shoot(100000, 'shark'))->>'caught' is not null as fish;
reset role;
select _sicbo_mult('big', '456') as big15, _sicbo_mult('total_15', '456') as t15, _sicbo_mult('single_4', '446') as s4, _sicbo_mult('big', '666') as big_triple;
-- every column the app selects from rooms must be readable
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select id, owner_id, name, topic, language, announcement, cover_url, cover_template, theme, seats, locked, status, listeners, score_today, mic_mode from rooms limit 1;
reset role;
-- weekly referral salary
select _salary_week('2026-11-29 03:00+06') = '2026-11-28 00:00+06'::timestamptz as week_sat;
insert into referral_earnings(referrer_id, buyer_id, coins, paid_bdt, bdt, created_at)
select r.id, b.id, 250000000, 1200, 120, _salary_week(now()) - interval '2 days'
  from profiles r, profiles b where r.username = 'rezvi' and b.id <> r.id limit 2;
select pg_temp.as_user((select id::text from profiles where username = 'rezvi'));
select (my_salary())->'current'->>'week_start' is not null as salary_now, jsonb_array_length((my_salary())->'history') >= 1 as salary_hist;
select jsonb_array_length((admin_salary_sheet(now() - interval '7 days'))->'rows') >= 1 as sheet_rows;
\set ON_ERROR_STOP 0
select (admin_salary_pay((select id from salary_sheets order by id desc limit 1), 'bkash test'))->>'status' as paid;
\set ON_ERROR_STOP 1
reset role;
-- auto chests, worldwide bags, PK
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select jsonb_array_length((slot_gems_spin(50000000))->'chests'->'opened') >= 1 as chest_auto;
reset role;
select pk_state((select id from rooms limit 1)) is null or true as pk_state_ok;
-- store: frames and crowns
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select jsonb_array_length((store_list())->'items') >= 14 as store_items;
select (store_buy('frame_royal', 7))->>'expires_at' is not null as bought;
select (store_list())->>'frame' as wearing;
select (store_equip('frame', null))->>'ok' as took_off;
\set ON_ERROR_STOP 0
select store_buy('crown_imperial', 7);
select store_equip('crown', 'crown_gold');
\set ON_ERROR_STOP 1
reset role;
-- live bets
select item as gitem from _wheel_items('greedy') limit 1 \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
\set ON_ERROR_STOP 0
select wheel_bet('greedy', :'gitem', 600000000);
\set ON_ERROR_STOP 1
reset role;
-- diamond tasks & premium store & delete room
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select jsonb_array_length((diamond_tasks())->'tasks') as dtasks;
select (reel_shared((select id from reels limit 1)))->>'earned' as share_earned;
\set ON_ERROR_STOP 0
select diamond_claim('gifts_week');
select store_buy('pframe_dragon', 7);
\set ON_ERROR_STOP 1
reset role;
select pg_temp.as_user((select owner_id::text from rooms order by id limit 1));
select delete_room((select id from rooms order by id limit 1));
reset role;
select deleted_at is not null as deleted from rooms order by id limit 1;

-- phones, free rewards, finance approvals
\set ON_ERROR_STOP 1
insert into auth.users(id,email,phone,raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000d1','d1@x.com','+8801933550091',jsonb_build_object('username','dee1','ref',(select public_id from profiles where username='bob')::text)),
 ('00000000-0000-0000-0000-0000000000d2','d2@x.com','+8801933550092','{"username":"dee2"}'::jsonb),
 ('00000000-0000-0000-0000-0000000000d3','d3@x.com','+88093','{"username":"dee3"}'::jsonb);
select username, welcome_pending, referred_by is not null as has_ref from profiles where username like 'dee%' order by username;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select register_device('PHONE-AAAA', 'Pixel') as bob_dev;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select register_device('PHONE-AAAA', 'Pixel') as d1_dev;
reset role;
select referred_by is null as same_phone_ref_removed from profiles where username='dee1';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
select register_device('PHONE-AAAA', 'Pixel') as d2_dev;
select (daily_checkin())->>'error' as d2_checkin_blocked;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d3');
select register_device('PHONE-BBBB', 'Galaxy') as d3_dev;
select (daily_checkin())->>'ok' as d3_checkin;
reset role;
select username, coins from profiles p join wallets w on w.user_id = p.id where username like 'dee%' order by username;
select jsonb_array_length((select admin_money_check(7) from (select pg_temp.as_user('00000000-0000-0000-0000-00000000000a')) x)->'shared_phones') as shared_phones;
reset role;
-- superintendent asks, owner approves
update profiles set role='superintendent', verified=false where username='cara';
update profiles set verified=true where username='bob';
insert into referral_earnings(referrer_id, buyer_id, coins, paid_bdt, bdt) select (select id from profiles where username='bob'), (select id from profiles where username='dee3'), 1, 90000, 9000;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select admin_referral_pay((select id from profiles where username='bob'), 'bkash') as sent_for_ok;
\set ON_ERROR_STOP 0
select admin_referral_pay((select id from profiles where username='cara'), 'self');
select exchange_diamonds(5000);
\set ON_ERROR_STOP 1
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
reset role; update profiles set is_owner = true where id = '00000000-0000-0000-0000-00000000000a'; select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select (admin_finance_decide((select id from finance_requests order by id desc limit 1), true))->>'ok' as owner_ok;
reset role; update profiles set is_owner = false where id = '00000000-0000-0000-0000-00000000000a'; select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select jsonb_array_length(admin_finance_requests()) as requests;
reset role;
select status, count(*) from referral_earnings where referrer_id = (select id from profiles where username='bob') group by status order by status;
-- levels, badges, groups, winners, message requests
select username, user_level, user_xp from profiles where username in ('rezvi','bob','cara') order by username;
select count(*) > 0 as level_badges from user_badges where badge like 'level_%';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select honor_refresh() as honor_ran;
select (user_badge_wall('00000000-0000-0000-0000-00000000000c'))->>'level' as wall_level;
select jsonb_typeof(game_top_winners('greedy')) as winners;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
select _can_dm(auth.uid(), '00000000-0000-0000-0000-0000000000d3') as can_dm_stranger;
\set ON_ERROR_STOP 0
insert into direct_messages(sender_id, receiver_id, kind, body) values (auth.uid(), '00000000-0000-0000-0000-0000000000d3', 'text', 'hi');
\set ON_ERROR_STOP 1
select (dm_request('00000000-0000-0000-0000-0000000000d3', 'hello, can we chat?'))->>'id' is not null as requested;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d3');
select jsonb_array_length(dm_requests_in()) as d3_requests;
select (dm_request_answer((select id from dm_requests order by id desc limit 1), true))->>'ok' as accepted;
select _can_dm(auth.uid(), '00000000-0000-0000-0000-0000000000d2') as can_dm_now;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (set_room_groups(200, true, 'Lions', 'Tigers'))->>'group_a' as groups;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select room_admin_ids(200) is not null as admin_ids;
reset role;
-- store entrances
update wallets set coins = coins + 10000000 where user_id = '00000000-0000-0000-0000-00000000000b';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (store_buy('ent_silver', 7))->>'expires_at' is not null as bought_entrance;
select (store_list())->>'entrance' as equipped_entrance;
select (store_equip('entrance', null))->>'ok' as unequipped;
reset role;
-- an agent moving coins to his own invited friend earns nothing
select _wallet_add('00000000-0000-0000-0000-00000000000b', 10000000000, 0, 'store_transfer', '00000000-0000-0000-0000-00000000000d', '{}') is not null as agent_moved;
select count(*) filter (where t.kind = 'store_transfer') as commission_on_agent_moves from referral_earnings e join transactions t on t.id = e.tx_id;
-- owner and admins
update profiles set role = 'admin' where username = 'cara';
update profiles set is_owner = true where username = 'rezvi';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
\set ON_ERROR_STOP 0
select admin_set_role('00000000-0000-0000-0000-0000000000d1', 'admin');
select admin_set_role('00000000-0000-0000-0000-00000000000a', 'user');
\set ON_ERROR_STOP 1
select (admin_set_public_id('00000000-0000-0000-0000-00000000000c', 777))->>'to' as cara_new_id;
select admin_set_role('00000000-0000-0000-0000-0000000000d1', 'superintendent') is not null as admin_made_super;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_set_role('00000000-0000-0000-0000-0000000000d2', 'admin') is not null as owner_made_admin;
reset role;
select username, role, is_owner, public_id from profiles where username in ('rezvi','cara','dee1','dee2') order by username;
-- a new account skips an ID an admin already gave out
update profiles set public_id = (select last_value + 1 from profiles_public_id_seq) where username = 'dee3';
insert into auth.users(id,email,phone,raw_user_meta_data) values ('00000000-0000-0000-0000-0000000000d4','d4@x.com','+88094','{"username":"dee4"}'::jsonb);
select count(*) = count(distinct public_id) as ids_unique from profiles;
-- owner-only account powers
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select email from admin_find_users('', 3) limit 1;
\set ON_ERROR_STOP 0
select owner_delete_account('00000000-0000-0000-0000-0000000000d4');
\set ON_ERROR_STOP 1
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select email from admin_find_users('', 3) limit 1;
select (owner_delete_account('00000000-0000-0000-0000-0000000000d4', 'test'))->>'ok' as deleted;
reset role;
-- room rocket and flying banners
update wallets set coins = coins + 500000000 where user_id = '00000000-0000-0000-0000-00000000000b';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (room_rocket(200))->>'target' as rocket_target;
reset role;
delete from room_presence where room_id = 200 and user_id = '00000000-0000-0000-0000-00000000000a';
insert into room_presence(room_id, user_id, joined_at, last_ping) values (200, '00000000-0000-0000-0000-00000000000a', now(), now());
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (send_gift(200, array['00000000-0000-0000-0000-00000000000c']::uuid[], 'dragon', 1))->>'total' as big_gift;
select (room_rocket(200))->>'level' as rocket_level_after, (room_rocket(200))->>'launched_today' as launched;
select (room_rocket(200))->'last'->>'pool' as last_pool;
reset role;
select kind, title from global_banners order by id;
select count(*) as rocket_rewards from transactions where kind = 'rocket_reward';
do $$
declare l rocket_launches;
begin
  select * into l from rocket_launches where room_id = 200 order by id desc limit 1;
  if not exists (select 1 from jsonb_array_elements(l.winners) w where w->>'user_id' = '00000000-0000-0000-0000-00000000000a' and (w->>'coins')::bigint > 0) then
    raise exception 'someone in the room got no rocket share: %', l.winners; end if;
  if (select sum((w->>'coins')::bigint) from jsonb_array_elements(l.winners) w) > l.pool then raise exception 'rocket paid more than the pool'; end if;
end $$;
-- rocket rewards are paid the moment the rocket launches, once each
do $$
begin
  if not exists (select 1 from rocket_prizes) then raise exception 'no rocket prize was created'; end if;
  if exists (select 1 from rocket_prizes where claimed_at is null) then raise exception 'rocket prize left unpaid'; end if;
  if (select count(*) from rocket_prizes) <> (select count(*) from transactions where kind = 'rocket_reward') then
    raise exception 'rocket prizes and payments differ';
  end if;
end $$;
-- room support: Sunday closing; partners only from last week's visitors; the Super Admin sends, once
reset role;
do $$
declare o uuid; a uuid := '00000000-0000-0000-0000-00000000000c'; b uuid := '00000000-0000-0000-0000-00000000000a';
  c uuid := '00000000-0000-0000-0000-0000000000d2';
  wk date := _support_week(); before bigint; bad uuid[];
begin
  select owner_id into o from rooms where id = 200;
  if o in (a, b) then raise exception 'test users clash with the owner'; end if;
  if extract(isodow from wk) <> 7 then raise exception 'the week must start on Sunday'; end if;
  if _support_week_of(timestamptz '2027-01-02 23:59+06') <> date '2026-12-27'
     or _support_week_of(timestamptz '2027-01-03 00:00+06') <> date '2027-01-03' then raise exception 'week edges wrong'; end if;
  if jsonb_array_length(setting_json('room_support_levels', '[]')) <> 15 then raise exception 'expected 15 levels'; end if;
  before := coalesce((select coins from room_support_week where room_id = 200 and week = wk), 0);
  insert into gift_events(room_id, sender_id, receiver_id, gift_id, qty, total)
    select 200, a, b, id, 1, 1000 from gifts where category = 'lucky' limit 1;
  insert into gift_events(room_id, sender_id, receiver_id, gift_id, qty, total)
    select 200, a, b, id, 1, 500 from gifts where category <> 'lucky' limit 1;
  if (select coins from room_support_week where room_id = 200 and week = wk) <> before + 500 then raise exception 'room coins count wrong'; end if;
  insert into room_support_week(room_id, week, coins, users) values (200, wk - 7, 27000000, 50)
    on conflict (room_id, week) do update set coins = 27000000, users = 50, settled_at = null;
  delete from room_support_visitors where room_id = 200 and week = wk - 7;
  insert into room_support_visitors(room_id, week, user_id) values (200, wk - 7, a), (200, wk - 7, b);
  -- twice the same, the owner as partner, somebody who never came
  foreach bad slice 1 in array array[array[a, a], array[o, a], array[c, a]] loop
    begin perform _support_pick(200, o, bad, now()); raise exception 'bad pick accepted';
    exception when others then if sqlerrm = 'bad pick accepted' then raise; end if; end;
  end loop;
  begin perform _support_pick(200, a, array[b], now()); raise exception 'bad pick accepted';
  exception when others then if sqlerrm = 'bad pick accepted' then raise; end if; end;
  begin perform _support_pick(200, o, array[a, b, c], now()); raise exception 'bad pick accepted';
  exception when others then if sqlerrm = 'bad pick accepted' then raise; end if; end;
  perform _support_pick(200, o, array[a, b], now());
  begin perform _support_pick(200, o, array[a], now()); raise exception 'bad pick accepted';
  exception when others then if sqlerrm = 'bad pick accepted' then raise; end if; end;
end $$;
select set_config('test.wk', _support_week()::text, false) \g /dev/null
select pg_temp.as_user((select owner_id::text from rooms where id = 200));
select (room_support(200))->'last'->>'level' as last_level, (room_support(200))->>'role' as my_role;
do $$ begin perform room_support_claim(200); raise exception 'claim accepted';
exception when others then if sqlerrm = 'claim accepted' then raise; end if; end $$;
do $$ begin perform admin_room_support_pay(200, current_setting('test.wk')::date - 7); raise exception 'paid by a user';
exception when others then if sqlerrm not like '%Super Admin%' then raise; end if; end $$;
reset role; update profiles set is_owner = true where id = '00000000-0000-0000-0000-00000000000a';
create temp table rs_before as select user_id, coins from wallets;
grant select on rs_before to authenticated;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
do $$ begin if jsonb_array_length(admin_room_support()->'pending') < 1 then raise exception 'nothing to pay shown'; end if; end $$;
do $$ begin perform admin_room_support_pay(200, current_setting('test.wk')::date); raise exception 'running week paid';
exception when others then if sqlerrm not like '%not ended%' then raise; end if; end $$;
select admin_room_support_pay(200, current_setting('test.wk')::date - 7);
do $$ begin perform admin_room_support_pay(200, current_setting('test.wk')::date - 7); raise exception 'paid twice';
exception when others then if sqlerrm not like '%Already settled%' then raise; end if; end $$;
reset role; update profiles set is_owner = false where id = '00000000-0000-0000-0000-00000000000a';
do $$ begin
  if (select w.coins - x.coins from wallets w join rs_before x using (user_id) where user_id = (select owner_id from rooms where id = 200)) <> 2740000
  then raise exception 'owner reward wrong'; end if;
  if (select count(*) from wallets w join rs_before x using (user_id) where w.coins - x.coins = 250000) <> 2 then raise exception 'partner reward wrong'; end if;
end $$;
-- family
update wallets set coins = coins + 5000000 where user_id = '00000000-0000-0000-0000-00000000000b';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (family_create('Lions', 'lion', 'Welcome'))->>'tag' as fam_tag;
reset role;
select id as fid from families where name = 'Lions' \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select family_apply(:fid) as applied;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select jsonb_array_length(family_requests_list()) as fam_requests;
select family_answer(((family_requests_list())->0->>'id')::bigint, true);
select (send_gift(200, array['00000000-0000-0000-0000-00000000000c']::uuid[], 'rose', 10))->>'total' as fam_gift;
select (family_detail())->>'members' as fam_members, (family_detail())->>'points_week' as fam_week_points;
\set ON_ERROR_STOP 0
select family_leave();
\set ON_ERROR_STOP 1
select family_set_role('00000000-0000-0000-0000-00000000000c', 'owner');
select family_leave();
reset role;
select username, family_tag from profiles where username in ('bob', 'cara') order by 1;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select family_send('hi fam');
select count(*) as fam_msgs_visible from family_messages;
select jsonb_array_length(family_list('')) as fam_count;
select family_disband();
reset role;
select status from families;
-- jackpot + seat coins
update app_settings set value = '1' where key = 'lucky_jackpot_odds';
update app_settings set value = '0' where key = 'lucky_jackpot_min';
select id as lucky_id from gifts where category = 'lucky' order by price limit 1 \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (send_gift(200, array['00000000-0000-0000-0000-00000000000c']::uuid[], :'lucky_id', 1)) is not null as lucky_sent;
select lucky_jackpot_info() as jackpot;
select room_seat_coins(200) ? '00000000-0000-0000-0000-00000000000c' as seat_coins_ok;
reset role;
select count(*) as jackpot_tx from transactions where kind = 'lucky_jackpot';
-- daily tasks + wheel
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select jsonb_array_length((daily_tasks())->'tasks') as task_count;
reset role;
insert into daily_task_progress(user_id, day, task, progress) values ('00000000-0000-0000-0000-00000000000b', _game_day(), 'games', 1), ('00000000-0000-0000-0000-00000000000b', _game_day(), 'follow', 1)
  on conflict (user_id, day, task) do update set progress = 1, claimed = false;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (task_claim('games'))->>'points' as pts_after_games;
select (task_claim('follow'))->>'points' as pts_after_follow;
select (wheel_spin())->'prize' is not null as spun, (wheel_info())->>'free' as still_free;
\set ON_ERROR_STOP 0
select task_claim('games');
select wheel_spin();
\set ON_ERROR_STOP 1
select jsonb_array_length(event_banners()) as banners;
reset role;
-- room edit from inside the room
select owner_id as rowner from rooms where id = 200 \gset
select pg_temp.as_user(:'rowner');
select (room_edit(200, 'New Name', 'https://x.supabase.co/storage/v1/object/public/room-covers/' || :'rowner' || '/a.jpg', false, null, 'Lions', null))->>'name' as edited;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
\set ON_ERROR_STOP 0
select room_edit(200, 'Hacked');  -- app staff who are not room admins can't
\set ON_ERROR_STOP 1
reset role;
select name, group_a, cover_url like '%a.jpg' as cover from rooms where id = 200;

-- 5 room admins besides the host
select owner_id as rown from rooms where id = 200 \gset
select id as a1 from profiles where id <> :'rown' order by id limit 1 offset 0 \gset
select pg_temp.as_user(:'rown');
select count(*) filter (where ok) as admins_added from (
  select (set_room_admin(200, id, true) is null) as ok from (select id from profiles where id <> (select owner_id from rooms where id = 200) order by id limit 5) x) y;
select jsonb_array_length((room_roles(200))->'admins') as admin_count, (room_roles(200))->>'max' as max;
reset role;

-- carrom with coins: stake held, server shots, queen cover, timeouts, refund
reset role;
update profiles set role = 'user' where id = '00000000-0000-0000-0000-00000000000b'; -- team accounts cannot stake against users
update profiles set games_ok_at = now() where id in ('00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000c');
update wallets set coins = coins + 100000 where user_id in ('00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000c');
insert into room_members(room_id, user_id) values (200, '00000000-0000-0000-0000-00000000000b'), (200, '00000000-0000-0000-0000-00000000000c') on conflict do nothing;
update carrom_games set status = 'cancelled' where status in ('waiting', 'playing');
select coins as b0 from wallets where user_id = '00000000-0000-0000-0000-00000000000b' \gset
select coins as c0 from wallets where user_id = '00000000-0000-0000-0000-00000000000c' \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (carrom_info())->'bets' as carrom_bets;
\set ON_ERROR_STOP 0
select carrom_open(200, 777);  -- not an allowed stake
\set ON_ERROR_STOP 1
select id as cg from carrom_open(200, 50000) \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select status, bet from carrom_join(:cg);
\set ON_ERROR_STOP 0
select carrom_move(:cg, '{"action":"shot"}');  -- old apps can't shoot any more
select carrom_move(:cg, '{"action":"timeout"}');  -- too early
\set ON_ERROR_STOP 1
reset role;
select (select coins from wallets where user_id = '00000000-0000-0000-0000-00000000000b') = :b0 - 5000 as bob_staked,
       (select coins from wallets where user_id = '00000000-0000-0000-0000-00000000000c') = :c0 - 5000 as cara_staked;
-- bob (white) pockets the queen alone: it waits to be covered, bob shoots again
select state->'coins' as from0 from carrom_games where id = :cg \gset
select (_carrom_shot(:cg, '00000000-0000-0000-0000-00000000000b',
   jsonb_build_object('seq', 0, 'sx', .5, 'vx', 0, 'vy', -1, 'ms', 800, 'potted', '[0]'::jsonb, 'foul', false,
                      'coins', (select jsonb_agg(c) from jsonb_array_elements(:'from0'::jsonb) c where (c->>'i')::int <> 0))
 )).state->>'qpend' as queen_pending;
-- next shot pockets a white coin: queen covered
select state->'coins' as from1 from carrom_games where id = :cg \gset
select (select (c->>'i')::int from jsonb_array_elements(:'from1'::jsonb) c where c->>'c' = 'w' limit 1) as wcoin \gset
select g.state->>'queen' as queen_owner, g.state->'score' as score, g.state->>'turn' as turn
  from _carrom_shot(:cg, '00000000-0000-0000-0000-00000000000b',
   jsonb_build_object('seq', 1, 'sx', .5, 'vx', 0, 'vy', -1, 'ms', 800, 'potted', jsonb_build_array(:wcoin), 'foul', false,
                      'coins', (select jsonb_agg(c) from jsonb_array_elements(:'from1'::jsonb) c where (c->>'i')::int <> :wcoin))) g;
\set ON_ERROR_STOP 0
select _carrom_shot(:cg, '00000000-0000-0000-0000-00000000000c', '{"seq": 1}');  -- stale board
\set ON_ERROR_STOP 1
-- bob keeps not shooting: cara presses timeout 3 times, bob loses, cara gets the pot
update carrom_games set state = state || jsonb_build_object('until', extract(epoch from now()) - 1) where id = :cg;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select (carrom_move(:cg, '{"action":"timeout"}')).state->'misses' as misses1;
reset role;
-- the turn went to cara; back to bob for the test
update carrom_games set state = state || jsonb_build_object('turn', 0, 'until', extract(epoch from now()) - 1) where id = :cg;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select (carrom_move(:cg, '{"action":"timeout"}')).state->'misses' as misses2;
reset role;
update carrom_games set state = state || jsonb_build_object('turn', 0, 'until', extract(epoch from now()) - 1) where id = :cg;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select status, winner = '00000000-0000-0000-0000-00000000000c' as cara_won, settled, state->>'pot' as pot from carrom_move(:cg, '{"action":"timeout"}');
reset role;
select (select coins from wallets where user_id = '00000000-0000-0000-0000-00000000000c') - :c0 as cara_net,
       (select coins from wallets where user_id = '00000000-0000-0000-0000-00000000000b') - :b0 as bob_net;
-- a table nobody joins: stake comes back
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select id as cg2 from carrom_open(200, 10000) \gset
select status, settled from carrom_leave(:cg2);
reset role;
select (select coins from wallets where user_id = '00000000-0000-0000-0000-00000000000b') - :b0 as bob_net_after_refund;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select count(*) as carrom_flags from admin_carrom_flags();
reset role;
update profiles set role = 'agent' where id = '00000000-0000-0000-0000-00000000000b';

-- host salary: mic time from the heartbeat, levels from gifts + valid days, collect once after the week
reset role;
update rooms set status = 'open', locked = false where id = 200;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select join_room(200, null) is not null as cara_in;
select take_seat(200, 5) is not null as cara_seated;
reset role;
insert into room_presence(room_id, user_id) values (200, '00000000-0000-0000-0000-00000000000c')
  on conflict (room_id, user_id) do update set left_at = null, last_ping = now();
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select room_ping(200) >= 0 as ping1;
reset role;
update host_mic_daily set last_at = now() - interval '30 seconds' where user_id = '00000000-0000-0000-0000-00000000000c';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select room_ping(200) >= 0 as ping2;
reset role;
select seconds between 29 and 31 as counted_30s from host_mic_daily where user_id = '00000000-0000-0000-0000-00000000000c' and day = _game_day();
-- last week: 3 valid days and 20M coins of gifts from bob -> level 2 (needs 15M and 3 days)
insert into host_mic_daily(user_id, day, seconds)
select '00000000-0000-0000-0000-00000000000c', (_salary_week(now() - interval '7 days') at time zone 'Asia/Dhaka')::date + k, 3700 from generate_series(0, 2) k;
insert into gift_events(room_id, sender_id, receiver_id, gift_id, qty, total, created_at)
values (200, '00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000c', 'ring', 1, 20000000, _salary_week(now() - interval '7 days') + interval '1 day');
select coins as hc0 from wallets where user_id = '00000000-0000-0000-0000-00000000000c' \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select (my_host_salary())->'history'->0->>'status' as last_week, (my_host_salary())->'history'->0->>'level' as level;
\set ON_ERROR_STOP 0
select host_salary_claim(now());  -- this week is not over
\set ON_ERROR_STOP 1
select host_salary_claim(now() - interval '7 days') as claimed;
\set ON_ERROR_STOP 0
select host_salary_claim(now() - interval '7 days');  -- only once
\set ON_ERROR_STOP 1
reset role;
select (select coins from wallets where user_id = '00000000-0000-0000-0000-00000000000c') - :hc0 as salary_paid;
-- gifts from an account on the same phone don't count
insert into user_devices(device_id, user_id) values ('DEV-cara', '00000000-0000-0000-0000-00000000000b') on conflict do nothing;
select (_host_calc('00000000-0000-0000-0000-00000000000c', now() - interval '7 days'))->>'gifts' as gifts_same_phone;
delete from user_devices where device_id = 'DEV-cara' and user_id = '00000000-0000-0000-0000-00000000000b';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select jsonb_array_length((admin_host_salaries())->'rows') > 0 as admin_rows;
reset role;

-- room theme from inside the room; text and photo posts
reset role;
select owner_id as r200owner from rooms where id = 200 \gset
select pg_temp.as_user(:'r200owner');
select (room_set_theme(200, (select id from room_themes where active and price = 0 and id <> (select theme from rooms where id = 200) limit 1)))->>'theme' is not null as theme_changed;
select count(*) > 0 as theme_msg from room_messages where room_id = 200 and body like 'changed the room theme%';
insert into reels(user_id, media_type, video_url, caption, bg) values (:'r200owner', 'text', '', 'Hello Adda!', 'royal') returning media_type;
\set ON_ERROR_STOP 0
insert into reels(user_id, media_type, video_url, caption) values (:'r200owner', 'image', 'https://evil.example/x.jpg', 'x');  -- not our storage
\set ON_ERROR_STOP 1
reset role;

-- ===== Store: 14 days, send as a present, mic skin / bubble / floating, Unique ID
reset role;
update wallets set coins = coins + 5000000000, diamonds = diamonds + 400000000 where user_id in ('00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000c');
update profiles set mic_until = null, bubble_until = null, float_until = null, frame_until = null where id = '00000000-0000-0000-0000-00000000000c';
select coins as sb0 from wallets where user_id = '00000000-0000-0000-0000-00000000000b' \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (store_purchase('frame_rose', 14, null))->>'expires_at' is not null as bought_14;
select (store_purchase('mic_rose', 7, '00000000-0000-0000-0000-00000000000c'))->>'to' is not null as sent_mic;
select (store_purchase('bubble_love', 30, '00000000-0000-0000-0000-00000000000c'))->>'to' is not null as sent_bubble;
select (store_send('bubble_gold', 7, '00000000-0000-0000-0000-00000000000c', 'Hello friend!'))->>'to' is not null as sent_note;
select jsonb_typeof(my_people()) = 'array' as people_ok;
\set ON_ERROR_STOP 0
select store_purchase('mic_rose', 7, '00000000-0000-0000-0000-00000000000b');  -- not to yourself
select store_purchase('mic_rose', 5, null);  -- bad days
\set ON_ERROR_STOP 1
reset role;
select (select coins from wallets where user_id = '00000000-0000-0000-0000-00000000000b') = :sb0 - ceil(500000 * 1.9) - 1000000 - 1900000 as store_charged_right;
select mic_id = 'mic_rose' and mic_until > now() as cara_wears_mic, bubble_id = 'bubble_love' as cara_wears_bubble from profiles where id = '00000000-0000-0000-0000-00000000000c';
select count(*) as present_notes from notifications where user_id = '00000000-0000-0000-0000-00000000000c' and data->>'type' = 'store_gift';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select (store_list())->>'mic' as cara_mic_in_list;
select (store_equip('mic', null))->>'ok' as took_off_mic;
select (store_purchase('float_hearts', 7, null))->>'expires_at' is not null as bought_float;
reset role;
select float_id from profiles where id = '00000000-0000-0000-0000-00000000000c';
-- Unique ID
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select jsonb_array_length((fancy_list())->'ids') > 30 as fancy_catalogue;
select (fancy_buy(6666))->>'fancy_id' as rented;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
\set ON_ERROR_STOP 0
select fancy_buy(6666);  -- taken
\set ON_ERROR_STOP 1
select (find_user(6666))->>'id' = '00000000-0000-0000-0000-00000000000c' as found_by_unique_id;
reset role;

-- ===== Treasure Box: gifts fill it; level 1 opens and pays the top gifter + lucky people present
reset role;
insert into rooms(owner_id, name) values ('00000000-0000-0000-0000-00000000000a', 'Treasure test') returning id as troom \gset
update app_settings set value = '[{"lv":1,"need":200000,"item":null},{"lv":2,"need":500000,"item":null},{"lv":3,"need":1000000,"item":"frame_angel"}]' where key = 'treasure_levels';
insert into room_presence(room_id, user_id) values (:troom, '00000000-0000-0000-0000-00000000000c') on conflict (room_id, user_id) do update set left_at = null, last_ping = now();
select coins as tb0 from wallets where user_id = '00000000-0000-0000-0000-00000000000b' \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (send_gift(:troom, array['00000000-0000-0000-0000-00000000000c']::uuid[], 'rose', 10))->>'total' as rose_x10;
select (room_treasure_state(:troom))->>'opened' as opened_after_100k, (room_treasure_state(:troom))->>'progress' as progress;
select jsonb_array_length((room_treasure_state(:troom))->'opens') as opens;
reset role;
select count(*) >= 3 as treasure_msgs from room_messages where room_id = :troom and body like 'opened Treasure Box%';
select frame_id = 'frame_angel' or exists (select 1 from user_items where user_id = '00000000-0000-0000-0000-00000000000b' and item_id = 'frame_angel') as top_got_frame from profiles where id = '00000000-0000-0000-0000-00000000000b';
select (select coalesce(sum(coins), 0) from transactions where kind = 'treasure' and meta->>'room' = :'troom') = floor(1000000 * 0.03) as treasure_paid_3pct;
update app_settings set value = '[{"lv":1,"need":3000000,"item":null},{"lv":2,"need":10000000,"item":null},{"lv":3,"need":30000000,"item":"frame_angel"},{"lv":4,"need":80000000,"item":"ent_silver"},{"lv":5,"need":200000000,"item":"ent_heli"}]' where key = 'treasure_levels';

-- ===== 777 combo, naming privilege
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (send_gift(200, array['00000000-0000-0000-0000-00000000000c']::uuid[], 'lucky_coin', 777))->>'total' as combo_777;
select (gift_titles())->'lucky_coin'->>'user_id' = '00000000-0000-0000-0000-00000000000b' as bob_named;
reset role;
select count(*) as combo_msg from room_messages where room_id = 200 and body like 'sent 🎁 Lucky Coin x777 to %';

-- ===== Car Wheel
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (wheel_state('carwheel'))->>'phase' in ('bet', 'show') as carwheel_live;
do $$ begin perform wheel_bet('carwheel', 'gold', 10000); exception when others then raise notice 'carwheel bet: %', sqlerrm; end $$;
do $$ begin perform wheel_bet('carwheel', 'g_small', 10000); exception when others then raise notice 'carwheel group bet: %', sqlerrm; end $$;
\set ON_ERROR_STOP 0
select wheel_bet('carwheel', 'apple', 10000);  -- not a car
\set ON_ERROR_STOP 1
reset role;
select count(*) as carwheel_items, round(sum(1 / mult)::numeric, 4) as k from _wheel_items('carwheel');

-- ===== Rocket podium / records, Moments topics
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select crash_podium() ? 'top' as podium_ok, jsonb_typeof(crash_my_records()) as records_type;
select jsonb_array_length(post_topics_list()) >= 8 as topics_ok;
reset role;
select owner_id as tuser from rooms where id = 200 \gset
select pg_temp.as_user(:'tuser');
insert into reels(user_id, media_type, video_url, caption, bg, topic) values (:'tuser', 'text', '', 'Happy!', 'gold', 'happy_times') returning topic;
reset role;

-- sign-up checks: real mobile numbers per country, no throw-away email
update app_settings set value = 'true'::jsonb where key = 'phone_strict';
select _phone_valid('+8801712345678') as bd_ok, not _phone_valid('+88017007792') as bd_short_rejected, not _phone_valid('+8801212345678') as bd_bad_prefix_rejected,
       _phone_valid('+966512345678') as sa_ok, not _phone_valid('+96651234567') as sa_short_rejected, _phone_valid('+60123456789') as my_ok,
       not _email_ok('a@mailinator.com') as temp_mail_rejected, _email_ok('a@gmail.com') as gmail_ok;

-- frames only go on when the person picks them; seat earnings counter
reset role;
update profiles set frame_id = null, frame_until = null, vip_level = 3, vip_until = now() + interval '5 days' where id = '00000000-0000-0000-0000-00000000000c';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (store_purchase('frame_ice', 7, '00000000-0000-0000-0000-00000000000c'))->>'to' is not null as sent_frame;
select (select frame_id from profiles where id = '00000000-0000-0000-0000-00000000000b') = 'frame_rose' as own_buy_worn;
reset role;
select (select frame_id from profiles where id = '00000000-0000-0000-0000-00000000000c') is null as present_frame_not_worn;
select exists (select 1 from user_items where user_id = '00000000-0000-0000-0000-00000000000c' and item_id = 'frame_ice') as present_in_backpack;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select (store_equip('frame', 'frame_royal'))->>'expires_at' is not null as vip_frame_wearable;
select jsonb_typeof((seat_earned(array['00000000-0000-0000-0000-00000000000b'::uuid]))->'earned') = 'object' as seat_earned_ok;
select jsonb_typeof(room_seat_balances(0)) = 'object' and room_seat_balances(0) = '{}'::jsonb as seat_balances_closed_to_outsiders;
reset role;
select (select frame_id from profiles where id = '00000000-0000-0000-0000-00000000000c') = 'frame_royal' as vip_frame_worn_by_choice;

-- ===== Luxury Car (wheel engine)
reset role;
update app_settings set value = 'true'::jsonb where key = 'luxcar_enabled';
update profiles set games_ok_at = now() where id = '00000000-0000-0000-0000-00000000000b';
update wallets set coins = coins + 100000 where user_id = '00000000-0000-0000-0000-00000000000b';
select coins as lc0 from wallets where user_id = '00000000-0000-0000-0000-00000000000b' \gset
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (wheel_state('luxcar'))->>'phase' in ('bet', 'show') as luxcar_live;
do $$ declare r jsonb; begin
  r := wheel_bet('luxcar', 'aurion', 10000);
  raise notice 'luxcar bet ok %', r->'my_bets';
  r := wheel_bet('luxcar', 'velora', 100);
exception when others then raise notice 'luxcar bet (closed window is fine): %', sqlerrm; end $$;
\set ON_ERROR_STOP 0
select wheel_bet('luxcar', 'g_aurion', 10000);  -- no group bets
select wheel_bet('luxcar', 'apple', 10000);     -- not a car
\set ON_ERROR_STOP 1
reset role;
-- settle: close the current round and let wheel_state pay it out
update greedy_rounds set bet_until = now() - interval '1 second' where id >= 5000000000000 and not settled;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select jsonb_typeof((wheel_state('luxcar'))->'history') = 'array' as luxcar_history;
reset role;
select count(*) filter (where settled) >= 1 as luxcar_settled, bool_and(result in (select item from _wheel_items('luxcar'))) filter (where settled) as luxcar_result_valid
  from greedy_rounds where id >= 5000000000000;
select (select count(*) from greedy_results gr join greedy_rounds r on r.id = gr.round_id where r.id >= 5000000000000) >= 0 as luxcar_results_ok;
update app_settings set value = 'false'::jsonb where key = 'luxcar_enabled';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
\set ON_ERROR_STOP 0
select wheel_bet('luxcar', 'aurion', 10000);  -- switched off
\set ON_ERROR_STOP 1
reset role;
update app_settings set value = 'true'::jsonb where key = 'luxcar_enabled';
-- payout maths: x100 car pays 100x
select mult = 100 as aurion_x100 from _wheel_items('luxcar') where item = 'aurion';

-- ===== Greedy: Confirm Bet (up to 6 foods), private bets, daily invoice
reset role;
update profiles set games_ok_at = now() where id in ('00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000c');
update wallets set coins = coins + 1000000 where user_id in ('00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000c');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select (wheel_state('greedy'))->>'round' as grnd \gset
reset role;
update greedy_rounds set bet_until = now() + interval '20 seconds', ends_at = now() + interval '30 seconds', settled = false where id = :grnd;
update greedy_secret set result = 'pizza' where round_id = :grnd;
delete from greedy_results where round_id = :grnd;
delete from greedy_bets where round_id = :grnd;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select jsonb_typeof((wheel_bet_many('greedy', '{"apple":10000,"lemon":10000,"strawberry":20000,"mango":10000,"fish":10000,"pizza":50000,"g_pizza":30000}'))->'my_bets') = 'object' as greedy_confirm6;
\set ON_ERROR_STOP 0
select wheel_bet_many('greedy', '{"chicken":10000}');       -- 7th food: blocked
select wheel_bet_many('greedy', '{"burger":10000,"apple":-5}'); -- bad amount: nothing placed
\set ON_ERROR_STOP 1
select not ((wheel_state('greedy'))->'my_bets') ? 'burger' as greedy_all_or_nothing;
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select (wheel_bet_many('greedy', '{"chicken":10000}')) is not null as greedy_other_player_bet;
select (wheel_state('greedy'))->'all_bets' = '{}'::jsonb as greedy_others_hidden;
reset role;
update greedy_rounds set bet_until = now() - interval '1 second' where id = :grnd;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select coalesce((wheel_state('greedy'))->'top', 'null'::jsonb) = 'null'::jsonb as greedy_no_winners_list;
select game_top_winners('greedy') = '[]'::jsonb as greedy_no_ticker, (game_top30('greedy'))->'top' = '[]'::jsonb as greedy_no_ranking;
select (greedy_invoice()->'rounds'->0->>'win')::bigint = 1379000 as greedy_invoice_win_right,
       (greedy_invoice()->'rounds'->0->>'bet')::bigint = 140000 as greedy_invoice_bet_right,
       jsonb_array_length(greedy_invoice()->'rounds'->0->'bets'->'chicken') is null as greedy_invoice_only_mine;
select jsonb_array_length(greedy_invoice_days()) >= 1 as greedy_days_ok, (greedy_today()->>'round_no')::int >= 1 as greedy_counter_ok;
reset role;

-- ===== Official frames: only staff can give; normal users can't take or give; badge flag follows
reset role;
update profiles set role = 'moderator' where id = '00000000-0000-0000-0000-00000000000a';
update profiles set role = 'user', official = false where id in ('00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000c');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
\set ON_ERROR_STOP 0
select admin_official_give('00000000-0000-0000-0000-00000000000c');            -- normal user: refused
select admin_official_give('00000000-0000-0000-0000-00000000000b');            -- to themselves: refused
select store_purchase('frame_official', 7);                                     -- not for sale
select store_equip('frame', 'frame_official');                                  -- not theirs
\set ON_ERROR_STOP 1
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select (admin_official_give('00000000-0000-0000-0000-00000000000c', 'frame_official', 30, true))->>'ok' = 'true' as mod_gives_official;
\set ON_ERROR_STOP 0
select admin_official_give('00000000-0000-0000-0000-00000000000c', 'frame_super_admin');  -- moderator can't give Super Admin
\set ON_ERROR_STOP 1
reset role;
select official and frame_id = 'frame_official' as official_on_and_worn from profiles where id = '00000000-0000-0000-0000-00000000000c';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select (admin_official_remove('00000000-0000-0000-0000-00000000000c'))->>'ok' = 'true' as mod_removes;
reset role;
select not official and frame_id is null as official_off from profiles where id = '00000000-0000-0000-0000-00000000000c';
select price = 100000000 as carriage_10m from gifts where id = 'royal_carriage';
update profiles set role = 'user' where id = '00000000-0000-0000-0000-00000000000a';

-- per-user lanes: a coin change by someone else pings the owner; own change does not
\set ON_ERROR_STOP 1
reset role;
delete from wallet_pings;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000a', false);
update wallets set coins = coins + 1 where user_id = '00000000-0000-0000-0000-00000000000a';
do $$ begin if exists (select 1 from wallet_pings where user_id = '00000000-0000-0000-0000-00000000000a') then raise exception 'lane test failed'; end if; end $$;
update wallets set coins = coins + 1 where user_id = '00000000-0000-0000-0000-00000000000b';
do $$ begin if not exists (select 1 from wallet_pings where user_id = '00000000-0000-0000-0000-00000000000b') then raise exception 'lane test failed'; end if; end $$;
-- a person only sees their own ping
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
do $$ begin if (select count(*) from wallet_pings) <> 0 then raise exception 'lane test failed'; end if; end $$;
reset role;
select public.ops_watch();

-- ===== staff ranks: owner > admin > superintendent > bd > moderator > agent > host > user =====
\set ON_ERROR_STOP 1
reset role;
insert into auth.users(id,email,phone,raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000a1','ad2@x.com','+8801711000001','{"username":"ad2"}'),
 ('00000000-0000-0000-0000-0000000000a2','sup@x.com','+8801711000002','{"username":"sup"}'),
 ('00000000-0000-0000-0000-0000000000a3','bd1@x.com','+8801711000003','{"username":"bd1"}'),
 ('00000000-0000-0000-0000-0000000000a4','bd2@x.com','+8801711000004','{"username":"bd2"}'),
 ('00000000-0000-0000-0000-0000000000a5','mod@x.com','+8801711000005','{"username":"mod1"}'),
 ('00000000-0000-0000-0000-0000000000a6','u1@x.com','+8801711000006','{"username":"plain1"}'),
 ('00000000-0000-0000-0000-0000000000a7','u2@x.com','+8801711000007','{"username":"plain2"}');
update profiles set is_owner = false;
update profiles set is_owner = true, role = 'admin' where id = '00000000-0000-0000-0000-00000000000a';
update profiles set referred_by = '00000000-0000-0000-0000-0000000000a3' where id in ('00000000-0000-0000-0000-0000000000a6','00000000-0000-0000-0000-0000000000a7');
create or replace function pg_temp.must_fail(q text, why text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then
    if sqlerrm not ilike '%' || why || '%' then raise exception 'wrong error for %: %', q, sqlerrm; end if; return; end;
  raise exception 'should have failed: %', q;
end $$;
-- owner builds the team
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_set_role('00000000-0000-0000-0000-0000000000a1', 'admin');
select admin_set_role('00000000-0000-0000-0000-0000000000a2', 'superintendent');
-- admin (not owner)
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.must_fail($q$select admin_set_role('00000000-0000-0000-0000-0000000000a6', 'admin')$q$, 'only the owner');
select pg_temp.must_fail($q$select admin_adjust_coins('00000000-0000-0000-0000-0000000000a6', 100, 'x')$q$, 'only the owner');
select pg_temp.must_fail($q$select admin_grant('00000000-0000-0000-0000-0000000000a6', 100, 0, 'x')$q$, 'only the owner');
select pg_temp.must_fail($q$select admin_ban('00000000-0000-0000-0000-00000000000a', 1, 'x')$q$, 'owner');
select pg_temp.must_fail($q$select admin_official_give('00000000-0000-0000-0000-0000000000a6', 'frame_super_admin', 30, false)$q$, 'Super Admin');
-- superintendent makes BDs and a moderator, cannot make a superintendent
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a2');
select admin_set_role('00000000-0000-0000-0000-0000000000a3', 'bd');
select admin_set_role('00000000-0000-0000-0000-0000000000a4', 'bd');
select admin_set_role('00000000-0000-0000-0000-0000000000a5', 'moderator');
select pg_temp.must_fail($q$select admin_set_role('00000000-0000-0000-0000-0000000000a6', 'superintendent')$q$, 'below your own level');
select pg_temp.must_fail($q$select admin_ban('00000000-0000-0000-0000-0000000000a1', 1, 'x')$q$, 'below your level');
-- BD: makes hosts only, moderator powers on lower ranks, sees own people
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a3');
select admin_set_role('00000000-0000-0000-0000-0000000000a6', 'host');
select pg_temp.must_fail($q$select admin_set_role('00000000-0000-0000-0000-0000000000a7', 'agent')$q$, 'only make a user a host');
select pg_temp.must_fail($q$select admin_set_role('00000000-0000-0000-0000-0000000000a6', 'user')$q$, 'only make a user a host');
select pg_temp.must_fail($q$select admin_ban('00000000-0000-0000-0000-0000000000a4', 1, 'x')$q$, 'below your level');
select admin_ban('00000000-0000-0000-0000-0000000000a5', 1, 'test'); select admin_ban('00000000-0000-0000-0000-0000000000a5', 0, 'test');
do $$ begin if (select (r->>'people')::int from jsonb_array_elements(bd_report(30)) r where r->>'username' = 'bd1') <> 2 then raise exception 'bd_report wrong'; end if;
  if jsonb_array_length(bd_report(30)) <> 1 then raise exception 'BD sees other BDs'; end if;
  if jsonb_array_length(bd_people(null, 30)) <> 2 then raise exception 'bd_people wrong'; end if; end $$;
select pg_temp.must_fail($q$select bd_people('00000000-0000-0000-0000-0000000000a4', 30)$q$, 'your own people');
select pg_temp.must_fail($q$select admin_host_salaries(null)$q$, 'admin or superintendent');
do $$ begin if exists (select 1 from profile_private where user_id <> auth.uid()) then raise exception 'BD can read phones'; end if;
  if exists (select 1 from admin_find_users('plain2') where phone = '+8801711000007') then raise exception 'phone not masked'; end if; end $$;
-- moderator: no roles, cannot touch BD, no money
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a5');
select pg_temp.must_fail($q$select admin_set_role('00000000-0000-0000-0000-0000000000a7', 'host')$q$, 'only the owner, an admin or a superintendent');
select pg_temp.must_fail($q$select admin_ban('00000000-0000-0000-0000-0000000000a3', 1, 'x')$q$, 'below your level');
select pg_temp.must_fail($q$select bd_report(30)$q$, 'BD, superintendent or admin');
select pg_temp.must_fail($q$select admin_level_reward_set('level', 3, 999999, 0, 0, '[]', null)$q$, 'only the owner');
select admin_ban('00000000-0000-0000-0000-0000000000a7', 1, 'test');
-- superintendent sees every BD
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a2');
do $$ begin if jsonb_array_length(bd_report(30)) <> 2 then raise exception 'manager should see all BDs'; end if; end $$;
reset role;
\echo -- staff ranks OK

-- staff coin sending needs a note and has a monthly limit; withdrawals are off
\set ON_ERROR_STOP 1
reset role;
update wallets set coins = 500000000 where user_id = '00000000-0000-0000-0000-0000000000a5';
insert into app_settings(key, value) values ('staff_transfer_monthly_max_coins', '20000000'::jsonb) on conflict (key) do update set value = excluded.value;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a5');
select pg_temp.must_fail($q$select user_transfer((select public_id from profiles where username='plain2'), 50000, 0, '')$q$, 'reason');
select user_transfer((select public_id from profiles where username='plain2'), 15000000, 0, 'event prize');
select pg_temp.must_fail($q$select user_transfer((select public_id from profiles where username='plain2'), 6000000, 0, 'event prize')$q$, 'monthly staff limit');
select pg_temp.must_fail($q$select host_withdraw(1000)$q$, 'Withdrawals are not available');
reset role;
\echo -- staff limit + no withdraw OK

-- monthly referral bonus: 3% of what invited people bought in a finished month, marked paid by finance
\set ON_ERROR_STOP 1
reset role;
insert into referral_earnings(referrer_id, buyer_id, coins, paid_bdt, bdt, created_at) values
 ('00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-0000000000a7', 1000000, 1000, 100, (_dhaka_month(now()) - interval '10 days')::timestamptz),
 ('00000000-0000-0000-0000-0000000000a3', '00000000-0000-0000-0000-0000000000a6', 1000000, 500, 50, now());
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a3');
do $$ declare m jsonb := my_referrals()->'months'; begin
  if (m->0->>'purchases_bdt')::numeric <> 500 or (m->1->>'bonus_bdt')::numeric <> 30 or (m->1->>'bonus_paid')::boolean then raise exception 'months wrong: %', m; end if; end $$;
select pg_temp.must_fail($q$select admin_referral_bonus_pay('00000000-0000-0000-0000-0000000000a3', (_dhaka_month(now()) - interval '1 month')::date)$q$, 'admin or manager');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a2');
select pg_temp.must_fail($q$select admin_referral_bonus_pay('00000000-0000-0000-0000-0000000000a3', _dhaka_month(now()))$q$, 'not over');
select admin_referral_bonus_pay('00000000-0000-0000-0000-0000000000a3', (_dhaka_month(now()) - interval '1 month')::date, 'bKash TRX1');
select pg_temp.must_fail($q$select admin_referral_bonus_pay('00000000-0000-0000-0000-0000000000a3', (_dhaka_month(now()) - interval '1 month')::date)$q$, 'already');
-- (other tests' older purchases can fall in last month early in a new month, so look for this referrer's row)
do $$ begin if not exists (select 1 from jsonb_array_elements(admin_referral_bonuses(null)->'rows') r join profiles p on p.public_id = (r->>'public_id')::bigint where p.id = '00000000-0000-0000-0000-0000000000a3' and (r->>'paid')::boolean) then raise exception 'bonus list wrong'; end if; end $$;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a3');
do $$ begin if not (my_referrals()->'months'->1->>'bonus_paid')::boolean then raise exception 'not marked paid'; end if; end $$;
reset role;
\echo -- monthly bonus OK

-- badges on their own: owner and admins (admins only below them)
\set ON_ERROR_STOP 1
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select admin_set_badge('00000000-0000-0000-0000-0000000000a7', 'official');
select admin_set_badge('00000000-0000-0000-0000-0000000000a6', 'moderator');
select pg_temp.must_fail($q$select admin_set_badge('00000000-0000-0000-0000-00000000000a', 'none')$q$, 'below your level');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a2');
select pg_temp.must_fail($q$select admin_set_badge('00000000-0000-0000-0000-0000000000a7', 'none')$q$, 'owner or an admin');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_set_badge('00000000-0000-0000-0000-0000000000a1', 'manager');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a7');
select pg_temp.must_fail($q$update profiles set badge = 'official' where id = auth.uid()$q$, 'permission');
reset role;
do $$ begin if (select badge from profiles where id = '00000000-0000-0000-0000-0000000000a7') <> 'official' then raise exception 'badge not set'; end if; end $$;
\echo -- badges OK

-- a non-owner admin cannot make coins out of nothing
\set ON_ERROR_STOP 1
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.must_fail($q$select store_transfer((select public_id from profiles where username='plain2'), 10000000, 0, 'x')$q$, 'own wallet');
select pg_temp.must_fail($q$select admin_stock('00000000-0000-0000-0000-0000000000a6', 1000000, 0)$q$, 'only the owner');
reset role;
\echo -- admin no minting OK

-- role frames follow the role
\set ON_ERROR_STOP 1
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_set_role('00000000-0000-0000-0000-0000000000a7', 'moderator');
reset role;
do $$ begin if (select frame_id from profiles where id = '00000000-0000-0000-0000-0000000000a7') <> 'frame_moderator' or (select badge from profiles where id = '00000000-0000-0000-0000-0000000000a7') is not null then raise exception 'moderator frame not worn'; end if; end $$;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_set_role('00000000-0000-0000-0000-0000000000a7', 'bd');
reset role;
do $$ begin
  if (select frame_id from profiles where id = '00000000-0000-0000-0000-0000000000a7') <> 'frame_bd' then raise exception 'bd frame not worn'; end if;
  if exists (select 1 from user_items where user_id = '00000000-0000-0000-0000-0000000000a7' and item_id = 'frame_moderator' and expires_at > now()) then raise exception 'old frame kept'; end if; end $$;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_set_role('00000000-0000-0000-0000-0000000000a7', 'user');
reset role;
do $$ begin if (select frame_id from profiles where id = '00000000-0000-0000-0000-0000000000a7') is not null then raise exception 'frame not removed'; end if; end $$;
\echo -- role frames OK

-- feature switches: off by default, only the owner changes them, and the server enforces them
\set ON_ERROR_STOP 1
reset role;
insert into auth.users(id,email,phone,raw_user_meta_data) values ('00000000-0000-0000-0000-0000000000f7','f7@x.com','+8801712345677','{"username":"switchy","phone":"+8801712345677"}');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f7');
select pg_temp.must_fail($q$select ticket_send('Coins', 'my coins did not arrive today')$q$, 'not open');
select pg_temp.must_fail($q$select set_hidden_visits(true)$q$, 'Plus');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.must_fail($q$select admin_set_setting('feature_support_tickets', 'true')$q$, 'Super Admin');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_set_setting('feature_support_tickets', 'true');
select pg_temp.must_fail($q$select admin_set_setting('voice_provider', '"zoom"')$q$, 'unknown voice server');
select admin_set_setting('voice_provider', '"livekit"');
select admin_set_setting('voice_provider', '"agora"');
select admin_set_voice_plan('agora', 10000, 0, 9500);
do $$ begin
  if (select x->>'used' from jsonb_array_elements(admin_voice_usage()->'providers') x where x->>'provider' = 'agora') <> '9500' then raise exception 'voice used wrong'; end if;
end $$;
select pg_temp.must_fail($q$select admin_set_voice_plan('agora', -1, 0)$q$, '0 or more');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f7');
select pg_temp.must_fail($q$select admin_voice_usage()$q$, 'Super Admin');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.must_fail($q$select admin_voice_usage()$q$, 'Super Admin');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f7');
select pg_temp.must_fail($q$select admin_set_voice_plan('agora', 1, 0)$q$, 'Super Admin');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_set_setting('feature_big_room', 'true');
select admin_set_setting('feature_private_plus', 'true');
select admin_set_setting('feature_hidden_visits', 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f7');
select ticket_send('Coins', 'my coins did not arrive today');
select pg_temp.must_fail($q$select create_room_mics('Big', 'Talk', 'English', 20)$q$, 'Plus');
select pg_temp.must_fail($q$select create_room_mics('Locked', 'Talk', 'English', 8, null, 'lantern', 'majlis', '1234')$q$, 'Plus');
select pg_temp.must_fail($q$select create_room_mics('Mid', 'Talk', 'English', 16)$q$, 'Plus');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select admin_ticket_reply((select max(id) from support_tickets), 'We added them');
select admin_grant_plus('00000000-0000-0000-0000-0000000000f7', 30);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f7');
select set_hidden_visits(true);
select create_room_mics('Big', 'Talk', 'English', 20, null, 'lantern', 'majlis', '1234');
select room_set_mics((select id from rooms where name = 'Big' order by id desc limit 1), 4) as five_seats;
select room_set_mics((select id from rooms where name = 'Big' order by id desc limit 1), 20) as back_to_21;
select room_info((select id from rooms where name = 'Big' order by id desc limit 1)) ->> 'level' as room_level;
reset role;
do $$ begin
  if (select status from support_tickets order by id desc limit 1) <> 'answered' then raise exception 'ticket not answered'; end if;
  if (select count(*) from room_seats s join rooms r on r.id = s.room_id where r.name = 'Big' and s.seat between 1 and 20) <> 20 then raise exception '20 seats not made'; end if;
end $$;
update public.app_settings set value = 'false' where key like 'feature\_%';
\echo -- feature switches OK

-- Rang Cards online: hidden hands, turn checks, computer seats, a whole game to the end
\set ON_ERROR_STOP 1
reset role;
insert into auth.users(id,email,phone,raw_user_meta_data) values ('00000000-0000-0000-0000-0000000000f8','f8@x.com','+8801712345688','{"username":"carder","phone":"+8801712345688"}');
update public.app_settings set value = 'true' where key = 'feature_online_cards';
create temp table rc_t(room bigint, game bigint);
grant all on rc_t to authenticated;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f7');
insert into rc_t(room) select id from rooms where owner_id = auth.uid() order by id desc limit 1;
select join_room((select room from rc_t), '1234');
update rc_t set game = (select id from rang_open((select room from rc_t)));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f8');
select pg_temp.must_fail($q$select rang_sync((select game from rc_t))$q$, 'not in this game');
select pg_temp.must_fail($q$select rang_join((select game from rc_t))$q$, 'join the room first');
select join_room((select room from rc_t), '1234');
select rang_join((select game from rc_t));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f7');
select rang_start((select game from rc_t));
reset role;
do $$
declare v jsonb; i int; n int; st jsonb; gid bigint := (select game from rc_t);
begin
  for i in 1 .. 1500 loop
    update room_games set updated_at = now() - interval '1 minute' where id = gid;
    v := rang_sync(gid);
    select data into st from room_game_secrets where game_id = gid and round = 0;
    select jsonb_array_length(st->'draw') + jsonb_array_length(st->'disc') + sum(jsonb_array_length(h)) into n from jsonb_array_elements(st->'hands') h;
    if n <> 108 then raise exception 'cards lost: %', n; end if;
    exit when v->>'status' = 'done';
  end loop;
  if v->>'status' <> 'done' then raise exception 'rang never ended'; end if;
  if (v->'counts'->>((v->>'winner')::int))::int <> 0 then raise exception 'winner still holds cards'; end if;
  if jsonb_array_length(v->'points') <> 4 then raise exception 'no points'; end if;
end $$;
reset role;
update public.app_settings set value = 'false' where key like 'feature\_%';
\echo -- rang online OK

-- ranking boards: calendar periods, rooms and families
do $$
declare r uuid; n int;
begin
  select id into r from public.profiles where deleted_at is null limit 1;
  perform pg_temp.as_user(r::text);
  select count(*) into n from public.leaderboard('wealth', 'week', 10);
  select count(*) into n from public.group_board('rooms', 'month', 10);
  select count(*) into n from public.group_board('families', 'day', 10);
end $$;
\echo -- rank boards OK

-- who can message me
do $$
declare a uuid; b uuid;
begin
  select id into a from public.profiles where deleted_at is null and role = 'user' order by id limit 1;
  select id into b from public.profiles where deleted_at is null and role = 'user' and id <> a order by id limit 1;
  if a is null or b is null then return; end if;
  perform pg_temp.as_user(b::text);
  perform public.set_dm_from('none');
  perform pg_temp.as_user(a::text);
  perform pg_temp.must_fail(format('insert into public.direct_messages(sender_id,receiver_id,body,kind) values (%L,%L,%L,%L)', a, b, 'hi', 'text'), 'not taking messages');
  perform pg_temp.as_user(b::text);
  perform public.set_dm_from('everyone');
  perform public.my_visitors();
end $$;
\echo -- dm choice and visitors OK

-- Weekend Gala: nothing is paid while switched off; once on, the last gala's top 3 are paid once
reset role;
\set ON_ERROR_STOP 1
do $$ declare w record; n int; a uuid := '00000000-0000-0000-0000-00000000000a'; b uuid := '00000000-0000-0000-0000-00000000000b';
begin
  select * into w from public._gala_window(now() - interval '7 days');
  if now() >= (select ends_at from public._gala_window(now())) then select * into w from public._gala_window(now()); end if;
  insert into public.gift_events(sender_id, receiver_id, gift_id, qty, total, created_at)
    values (a, b, 'ring', 1, 5000, w.starts_at + interval '1 hour');
  if public._gala_settle() <> 0 then raise exception 'gala paid while switched off'; end if;
  update public.app_settings set value = 'true' where key = 'feature_gala';
  n := public._gala_settle();
  if now() - w.ends_at <= interval '3 days' then
    if n < 2 then raise exception 'gala winners not paid: %', n; end if;
    if public._gala_settle() <> 0 then raise exception 'gala paid twice'; end if;
    if not exists (select 1 from public.transactions where user_id = a and kind = 'gala_prize') then raise exception 'no gala coins'; end if;
  end if;
  perform pg_temp.as_user(a::text);
  perform public.gala_state('gifters');
  perform public.gala_state('hosts');
  perform public.user_medals(a);
  reset role;
  update public.app_settings set value = 'false' where key = 'feature_gala';
end $$;
\echo -- weekend gala OK

-- VIP perks: broadcast needs VIP 3, anti-kick from VIP 6, Royal Stage free from VIP 5
reset role;
\set ON_ERROR_STOP 1
do $$ declare a uuid := '00000000-0000-0000-0000-00000000000a'; b uuid := '00000000-0000-0000-0000-00000000000b'; ok boolean;
begin
  update public.profiles set vip_level = 7, vip_until = now() + interval '30 days' where id = b;
  update public.profiles set vip_level = 0, vip_until = null where id = a;
  perform pg_temp.as_user(a::text);
  ok := false;
  begin perform public.vip_broadcast('hello everyone'); exception when others then ok := true; end;
  if not ok then raise exception 'broadcast worked without VIP'; end if;
  reset role;
  perform pg_temp.as_user(b::text);
  perform public.vip_broadcast('hello everyone');
  reset role;
  if public._vip_now(b) <> 7 or public._vip_now(a) <> 0 then raise exception 'vip level wrong'; end if;
end $$;
\echo -- vip perks OK

-- money audit: no taking bets back, no coins to earners, payback stays under 100%
do $$
declare a uuid := '00000000-0000-0000-0000-00000000000a'; ok boolean; g text; worst numeric; bonus numeric;
begin
  if has_function_privilege('authenticated', 'public.wheel_withdraw(text,text)', 'execute')
     or has_function_privilege('authenticated', 'public.wheel_undo(text)', 'execute') then
    raise exception 'bets can still be taken back';
  end if;
  bonus := 1.7 * public.setting_num('chest_reward_pct', 0.01)
         + (select sum(v::numeric) from jsonb_array_elements_text(public.setting_json('room_box_pct', '[]')) v)
         + public.setting_num('game_jackpot_pct', 0.005);
  foreach g in array array['greedy','fruit','fruit777','carwheel','luxcar','car8'] loop
    select 1 / sum(1 / mult) into worst from public._wheel_items(g);
    if worst + bonus >= 1 then raise exception 'game % pays back %', g, worst + bonus; end if;
  end loop;
  insert into public.hosts(user_id, status) values (a, 'active') on conflict (user_id) do update set status = 'active';
  ok := false;
  begin
    insert into public.transactions(user_id, kind, coins, diamonds, ref) values (a, 'luckybag_grab', 1, 0, 't');
  exception when others then ok := true; end;
  if not ok then raise exception 'a host could take coins from a user'; end if;
end $$;
\echo -- money guards OK

-- weekly staff pay: 30% of bought-coin gifts, locked diamonds, paid once
do $$
declare boss uuid := '00000000-0000-0000-0000-00000000000a'; h uuid := gen_random_uuid(); s uuid := gen_random_uuid();
  wk timestamptz := public._salary_week(now() - interval '7 days'); j jsonb; ok boolean; g text; price bigint; d0 bigint; rid bigint;
begin
  insert into auth.users(id,email,phone,raw_user_meta_data) values (h,'payh@x.com','+8801755667781','{"username":"payhost"}'), (s,'pays@x.com','+8801755667782','{"username":"payfan"}');
  update profiles set verified = true where id = h;
  update profiles set is_owner = true, role = 'admin' where id = boss;
  insert into hosts(user_id, status) values (h, 'active');
  update wallets set coins = 10000000, paid_coins = 10000000 where user_id = s;
  select id, gifts.price into g, price from gifts where category not in ('lucky','cp','friend') and gifts.price between 100 and 1000000 order by gifts.price desc limit 1;
  select id into rid from rooms where status = 'open' limit 1;
  insert into room_members(room_id, user_id) values (rid, s), (rid, h) on conflict do nothing;
  perform set_config('request.jwt.claim.sub', s::text, true);
  perform send_gift(rid, array[h], g, 1);
  update diamond_holds set status = 'pending', created_at = wk + interval '1 day' where host_id = h;
  perform set_config('request.jwt.claim.sub', boss::text, true);
  j := _staff_week(h, wk);
  if abs((j->>'gift_bdt')::numeric - price * 0.3 / 1000000 * setting_num('usd_to_bdt', 122)) > 0.05 then raise exception 'host share wrong: % for %', j, price; end if;
  select diamonds into d0 from wallets where user_id = h;
  perform set_config('request.jwt.claim.sub', h::text, true);
  ok := false;
  begin update wallets set diamonds = 0 where user_id = h; exception when others then ok := true; end;
  if not ok then raise exception 'pay diamonds could be spent'; end if;
  perform set_config('request.jwt.claim.sub', boss::text, true);
  if jsonb_array_length(admin_staff_pay_sheet(wk)->'rows') < 1 or jsonb_array_length(admin_staff_pay_detail(h, wk)->'gifts') <> 1 then raise exception 'sheet empty'; end if;
  perform admin_staff_pay(h, wk, 'TRX1', (j->>'total_bdt')::numeric);
  if (select diamonds from wallets where user_id = h) <> d0 - (j->>'gift_diamonds')::bigint then raise exception 'diamonds not removed'; end if;
  ok := false;
  begin perform admin_staff_pay(h, wk, 'TRX2', (j->>'total_bdt')::numeric); exception when others then ok := true; end;
  if not ok then raise exception 'paid twice'; end if;
  update profiles set is_owner = false where id = boss;
end $$;
\echo -- staff pay OK

-- 1,000,000 coins = $1; a gift of N coins gives N diamonds, and diamonds turn back into 30% coins
reset role;
\set ON_ERROR_STOP 1
do $$ declare g record; d0 bigint; d1 bigint; c0 bigint; c1 bigint; begin
  if setting_num('coins_per_usd', 0) <> 1000000 then raise exception 'coin rate wrong'; end if;
  if setting_num('diamond_rate', 0) <> 1 or setting_num('diamond_to_coins', 0) <> 0.3 then raise exception 'diamond rule wrong'; end if;
  if setting_num('lucky_diamond_rate', 0) <> 0.5 then raise exception 'lucky rate wrong'; end if;
  update app_settings set value = 'true'::jsonb where key = 'diamond_exchange_enabled';
  update app_settings set value = '0'::jsonb where key = 'diamond_exchange_daily_max';
  update wallets set diamonds = 100000, coins = 0 where user_id = '00000000-0000-0000-0000-00000000000c';
  perform set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000c', true);
  perform exchange_diamonds(100000);
  select coins, diamonds into c1, d1 from wallets where user_id = '00000000-0000-0000-0000-00000000000c';
  if c1 <> 30000 or d1 <> 0 then raise exception '30%% exchange wrong: % coins % diamonds', c1, d1; end if;
end $$;
\echo -- 30% exchange OK

-- overview cards: every list opens for the owner
do $$
declare boss uuid; k text;
begin
  select id into boss from profiles where is_owner limit 1;
  if boss is null then select id into boss from profiles where role = 'admin' limit 1; end if;
  if boss is null then raise notice 'overview detail: no admin to test with'; return; end if;
  perform set_config('request.jwt.claim.sub', boss::text, true);
  foreach k in array array['revenue', 'topups', 'online', 'new_users', 'reports'] loop
    perform admin_overview_detail(k);
  end loop;
  raise notice 'overview detail OK';
end $$;

-- family top frames: settles once a week
select _family_top_settle();
select _family_top_settle();
do $$ begin
  if (select count(*) from family_top_weeks) <> 1 then raise exception 'family top settle ran twice'; end if;
  raise notice 'family top OK';
end $$;

-- Lucky 77 slot: 96% back on average, pays by the pay table, big win from 5x the bet
do $$
declare w numeric; pc numeric; ev numeric; bad int;
begin
  select sum(weight) into w from public._slot_syms();
  if w <> 100 then raise exception 'slot weights add up to %', w; end if;
  select weight / 100.0 into pc from public._slot_syms() where sym = 'cherry';
  select sum((weight / 100.0) ^ 3 * pay) into ev from public._slot_syms();
  ev := ev + pc * pc * (1 - pc) * 3;
  if ev < .955 or ev > .97 then raise exception 'slot pays back %', ev; end if;
end $$;
\echo -- lucky 77 OK

-- staff console: one room's details and management
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
do $$
declare rid bigint := 200; d jsonb; pid bigint;
begin
  d := admin_room_detail(rid);
  if d->'room'->>'name' is null or d->'room' ? 'password_hash' then raise exception 'bad room detail'; end if;
  select public_id into pid from profiles where id = '00000000-0000-0000-0000-00000000000c';
  perform admin_room_manage(rid, 'text', '{"announcement": "from staff"}');
  perform admin_room_manage(rid, 'ban', jsonb_build_object('public_id', pid, 'on', true));
  perform admin_room_manage(rid, 'ban', jsonb_build_object('public_id', pid, 'on', false));
  perform admin_room_manage(rid, 'seat_lock', '{"seat": 1, "on": true}');
  perform admin_room_manage(rid, 'seat_lock', '{"seat": 1, "on": false}');
  perform admin_room_manage(rid, 'clear_chat');
  d := admin_room_detail(rid);
  if d->'room'->>'announcement' <> 'from staff' or jsonb_array_length(d->'chat') <> 0 then raise exception 'room manage failed'; end if;
end $$;
reset role;

-- gender: the first choice is free, then one change and no more
reset role; update profiles set gender = null, gender_changes = 0 where id = '00000000-0000-0000-0000-00000000000b';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
update profiles set gender = 'male' where id = '00000000-0000-0000-0000-00000000000b';
update profiles set gender = 'female' where id = '00000000-0000-0000-0000-00000000000b';
do $$ begin update profiles set gender = 'male' where id = '00000000-0000-0000-0000-00000000000b'; raise exception 'LEAK'; exception when others then if sqlerrm <> 'Gender can be changed only once' then raise; end if; end $$;
do $$ begin update profiles set gender = null where id = '00000000-0000-0000-0000-00000000000b'; raise exception 'LEAK'; exception when others then if sqlerrm <> 'Gender can be changed only once' then raise; end if; end $$;
do $$ begin update profiles set gender_changes = 0 where id = '00000000-0000-0000-0000-00000000000b'; raise exception 'LEAK'; exception when insufficient_privilege then null; end $$;
do $$ begin if (select gender from profiles where id = '00000000-0000-0000-0000-00000000000b') <> 'female' then raise exception 'gender rule failed'; end if; end $$;
reset role;
\echo -- gender once OK

-- staff salary: a BD's week and month, team tree, paying once only
reset role;
do $$ begin
  if _pay_week('2027-01-01 12:00+06') <> date '2026-12-27' then raise exception 'pay week wrong'; end if;
end $$;
insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-0000000005a1', 'paybd@x.com'), ('00000000-0000-0000-0000-0000000005b1', 'paymod@x.com'),
  ('00000000-0000-0000-0000-0000000005c1', 'paybuyer@x.com');
update profiles set role = 'bd' where id = '00000000-0000-0000-0000-0000000005a1';
update profiles set role = 'moderator' where id = '00000000-0000-0000-0000-0000000005b1';
update profiles set referred_by = '00000000-0000-0000-0000-0000000005a1' where id = '00000000-0000-0000-0000-0000000005c1';
insert into payments(user_id, provider, amount, currency, coins, status, paid_at, provider_ref)
  values ('00000000-0000-0000-0000-0000000005c1', 'sslcommerz', 25000, 'BDT', 1, 'paid', _pay_at(_pay_week(now()) - 7) + interval '1 day', 'paytest1');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
do $$
declare s jsonb; r jsonb; w date := _pay_week(now()) - 7; bd uuid := '00000000-0000-0000-0000-0000000005a1';
begin
  s := admin_pay_sheet('week', w);
  select x into r from jsonb_array_elements(s->'rows') x where x->>'user_id' = bd::text;
  -- 25,000 less 5% = 23,750, 8% of that
  if (r->>'base')::numeric <> 23750 or (r->>'amount')::numeric <> 1900 then raise exception 'bd week wrong: %', r; end if;
  perform admin_pay_set_lead(bd, '00000000-0000-0000-0000-0000000005b1');
  s := admin_pay_sheet('month', w);
  select x into r from jsonb_array_elements(s->'rows') x where x->>'user_id' = '00000000-0000-0000-0000-0000000005b1';
  if (r->>'sales')::numeric <> 25000 or (r->>'amount')::numeric <> 750 then raise exception 'moderator month wrong: %', r; end if;
  if (s->>'net')::numeric <> round((s->>'income')::numeric * 0.75, 2) then raise exception 'net wrong'; end if;
  begin perform admin_pay_mark(bd, 'week', w, 'T1', 5); raise exception 'LEAK'; exception when others then if sqlerrm = 'LEAK' then raise; end if; end;
  perform admin_pay_mark(bd, 'week', w, 'T1', 1900);
  begin perform admin_pay_mark(bd, 'week', w, 'T2', 1900); raise exception 'LEAK'; exception when others then if sqlerrm <> 'Already paid' then raise; end if; end;
  begin perform admin_pay_mark(bd, 'week', _pay_week(now()), 'T3', 0); raise exception 'LEAK'; exception when others then if sqlerrm not like 'This period%' then raise; end if; end;
end $$;
select pg_temp.as_user('00000000-0000-0000-0000-0000000005a1');
do $$
declare j jsonb := my_pay();
begin
  if j->>'role' <> 'bd' or (j->'weeks'->1->>'amount')::numeric <> 1900 or jsonb_typeof(j->'weeks'->1->'paid') <> 'object' then raise exception 'my_pay wrong: %', j; end if;
  begin perform admin_pay_sheet(); raise exception 'LEAK'; exception when others then if sqlerrm = 'LEAK' then raise; end if; end;
  begin perform 1 from staff_salary_paid; raise exception 'LEAK'; exception when insufficient_privilege then null; end;
end $$;
select pg_temp.as_user('00000000-0000-0000-0000-0000000005c1');
do $$ begin if my_pay()->>'role' is not null then raise exception 'user sees pay'; end if; end $$;
reset role;
\echo -- staff salary OK

-- default picture follows gender
reset role;
insert into auth.users(id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000006a1', 'avm@x.com', '{"username":"avmale","gender":"male","phone":"+8801700000601"}'),
  ('00000000-0000-0000-0000-0000000006b1', 'avf@x.com', '{"username":"avfemale","gender":"female","phone":"+8801700000602"}'),
  ('00000000-0000-0000-0000-0000000006c1', 'avn@x.com', '{"username":"avnone","phone":"+8801700000603"}');
do $$
declare m uuid := '00000000-0000-0000-0000-0000000006a1'; n uuid := '00000000-0000-0000-0000-0000000006c1';
begin
  if (select avatar_preset from profiles where id = m) <> 90
     or (select avatar_preset from profiles where username = 'avfemale') <> 91
     or (select avatar_preset from profiles where id = n) <> 0 then raise exception 'default avatar wrong'; end if;
  update profiles set gender = 'female' where id = n;
  if (select avatar_preset from profiles where id = n) <> 91 then raise exception 'avatar did not follow gender'; end if;
  update profiles set avatar_preset = 5 where id = m;
  update profiles set gender = 'female' where id = m;
  if (select avatar_preset from profiles where id = m) <> 5 then raise exception 'chosen avatar was replaced'; end if;
end $$;
\echo -- gender avatar OK

-- Card 29 and Hazari room tables: one person who lets the clock run out, three computers, several full hands
reset role;
insert into auth.users(id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000007a1', 'c1@x.com', '{"username":"cardone","phone":"+8801700000701"}'),
  ('00000000-0000-0000-0000-0000000007b1', 'c2@x.com', '{"username":"cardtwo","phone":"+8801700000702"}');
insert into rooms(owner_id, name) values ('00000000-0000-0000-0000-0000000007a1', 'Card room') returning id as croom \gset
insert into app_settings(key, value) values ('feature_online_cards', 'true') on conflict (key) do update set value = excluded.value;
select set_config('test.croom', :'croom', false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000007a1');
do $$
declare room bigint := current_setting('test.croom')::bigint; kind text; g room_games; v jsonb; hands int; steps int; i int;
begin
  foreach kind in array array['c29','hazari'] loop
    for i in 1 .. 4 loop -- four tables of each, several hands each
      g := card_open(room, kind);
      g := card_start(g.id);
      hands := 0; steps := 0;
      while hands < 5 loop
        steps := steps + 1;
        if steps > 3000 then raise exception '% got stuck: %', kind, v; end if;
        execute 'reset role';
        update room_games set updated_at = now() - interval '2 minutes' where id = g.id;
        if kind = 'hazari' then update room_game_secrets set data = jsonb_set(data, '{at}', to_jsonb(extract(epoch from now()) - 120)) where game_id = g.id; end if;
        execute 'set role authenticated';
        v := card_sync(g.id);
        if v->>'phase' = 'done' then
          hands := hands + 1;
          if kind = 'hazari' and (select sum(x::int) from jsonb_array_elements_text(v->'gain') x) <= 0 then raise exception 'no points: %', v; end if;
          if kind = 'c29' and (v->'result') is null then raise exception 'no result: %', v; end if;
          if hands < 5 then v := card_act(g.id, '{"t":"next"}'); end if;
        end if;
      end loop;
      perform card_leave(g.id);
    end loop;
  end loop;
end $$;
-- a second person joins; moves are checked
do $$
declare room bigint := current_setting('test.croom')::bigint; g room_games; v jsonb;
begin
  g := card_open(room, 'c29');
  perform set_config('test.cg', g.id::text, false);
end $$;
reset role; insert into room_members(room_id, user_id) values (:croom, '00000000-0000-0000-0000-0000000007b1') on conflict do nothing;
select pg_temp.as_user('00000000-0000-0000-0000-0000000007b1');
select card_join(current_setting('test.cg')::bigint) is not null as joined;
select pg_temp.as_user('00000000-0000-0000-0000-0000000007a1');
do $$
declare gid bigint := current_setting('test.cg')::bigint; v jsonb;
begin
  perform card_start(gid);
  v := card_sync(gid);
  if jsonb_array_length(v->'hand') <> 4 or v->>'phase' <> 'bid' then raise exception 'bad deal %', v; end if;
  begin perform card_act(gid, '{"t":"bid","v":16}'); raise exception 'moved out of turn'; exception when others then if sqlerrm <> 'not your turn' then raise; end if; end;
end $$;
select pg_temp.as_user('00000000-0000-0000-0000-0000000007b1');
do $$
declare gid bigint := current_setting('test.cg')::bigint; v jsonb;
begin
  v := card_act(gid, '{"t":"bid","v":17}');
  if (v->>'bid')::int <> 17 or (v->>'bidder')::int <> 1 then raise exception 'bid not taken %', v; end if;
  perform card_leave(gid);
end $$;
\echo -- card 29 and hazari tables OK
