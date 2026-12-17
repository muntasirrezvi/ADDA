-- Check-up fixes (17 Dec):
--  1. Game rounds with bets are settled every minute by the server, not only when someone opens the game.
--  2. Greedy "top" keeps a 'win' of 0 so older app versions stop crashing after a spin (amounts stay hidden).
--  3. Info functions can no longer be called without signing in (anyone with the public key could read any
--     user's seat earnings or couple partner).
create or replace function public.ops_watch()
returns void language plpgsql security definer set search_path to 'public' as $function$
declare lw int; lr int; act int; owner_ uuid; r record;
begin
  select count(*) filter (where wait_event_type = 'Lock'),
         count(*) filter (where state = 'active' and now() - query_start > interval '5 seconds' and query not ilike '%START_REPLICATION%' and backend_type = 'client backend'),
         count(*) filter (where state = 'active' and backend_type = 'client backend')
    into lw, lr, act
    from pg_stat_activity where datname = current_database() and pid <> pg_backend_pid();
  if lw >= 4 or lr >= 4 then
    if not exists (select 1 from ops_alerts where at > now() - interval '30 minutes' and note like 'alert%') then
      insert into ops_alerts(lock_waits, long_running, active, note) values (lw, lr, act, 'alert sent');
      select id into owner_ from profiles where is_owner limit 1;
      if owner_ is not null then
        perform _notify(owner_, '⚠️ Server is getting busy',
          format('%s requests waiting on locks, %s running over 5 s, %s active. Rooms may be slow right now.', lw, lr, act),
          jsonb_build_object('type', 'ops_alert'));
      end if;
    else
      insert into ops_alerts(lock_waits, long_running, active, note) values (lw, lr, act, 'busy (already alerted)');
    end if;
  end if;
  -- game rounds were only settled when someone had the game open: a bet in a game nobody opened again stayed
  -- unpaid for days. Now every minute finished rounds that have bets are settled here (a few at a time; a
  -- round someone else is settling right now is simply left for them).
  for r in
    select g.id, (array['greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel', 'luxcar'])[(g.id / 1000000000000)::int + 1] as game
      from greedy_rounds g
     where not g.settled and g.bet_until < now() - interval '1 minute' and g.id < 6000000000000
       and exists (select 1 from greedy_bets b where b.round_id = g.id)
     order by g.id limit 20
  loop
    begin
      perform _wheel_settle(r.game, r.id);
    exception when others then
      null;
    end;
  end loop;
end $function$;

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
    -- the round's top 3 winners. Greedy shows only their photo and name (Rezvi: no amounts, no IDs);
    -- 'win' stays in as 0 so older app versions, which read it, keep working
    'top', case when phase = 'show' then coalesce((
        select jsonb_agg(case when p_game = 'greedy'
                              then jsonb_build_object('username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'win', 0)
                              else jsonb_build_object('id', p.id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'win', t.win) end
                         order by t.win desc)
          from (select * from greedy_results where round_id = rid and win > 0 order by win desc limit 3) t join profiles p on p.id = t.user_id), '[]'::jsonb) end,
    'history', coalesce((select jsonb_agg(result order by id desc) from (
        select id, result from greedy_rounds where settled and id <= rid and id >= base and id < base + 1000000000000 order by id desc limit 20) h), '[]'::jsonb),
    'chests', _chest_state(me, p_game),
    'coins', (select coins from wallets where user_id = me));
end $$;

revoke execute on function public._can_dm(uuid, uuid) from public, anon;
grant execute on function public._can_dm(uuid, uuid) to authenticated, service_role;
revoke execute on function public._today_points(uuid) from public, anon;
grant execute on function public._today_points(uuid) to authenticated, service_role;
revoke execute on function public._vip_frame(uuid) from public, anon;
grant execute on function public._vip_frame(uuid) to authenticated, service_role;
revoke execute on function public.bd_people(uuid, integer) from public, anon;
grant execute on function public.bd_people(uuid, integer) to authenticated, service_role;
revoke execute on function public.bd_report(integer) from public, anon;
grant execute on function public.bd_report(integer) to authenticated, service_role;
revoke execute on function public.cp_info(uuid) from public, anon;
grant execute on function public.cp_info(uuid) to authenticated, service_role;
revoke execute on function public.greedy_invoice(date) from public, anon;
grant execute on function public.greedy_invoice(date) to authenticated, service_role;
revoke execute on function public.greedy_invoice_days() from public, anon;
grant execute on function public.greedy_invoice_days() to authenticated, service_role;
revoke execute on function public.greedy_today() from public, anon;
grant execute on function public.greedy_today() to authenticated, service_role;
revoke execute on function public.level_info() from public, anon;
grant execute on function public.level_info() to authenticated, service_role;
revoke execute on function public.level_rewards_info() from public, anon;
grant execute on function public.level_rewards_info() to authenticated, service_role;
revoke execute on function public.my_family_id() from public, anon;
grant execute on function public.my_family_id() to authenticated, service_role;
revoke execute on function public.points_chests() from public, anon;
grant execute on function public.points_chests() to authenticated, service_role;
revoke execute on function public.seat_earned(uuid[]) from public, anon;
grant execute on function public.seat_earned(uuid[]) to authenticated, service_role;
revoke execute on function public.wealth_info() from public, anon;
grant execute on function public.wealth_info() to authenticated, service_role;
revoke execute on function public.wheel_bet_many(text, jsonb) from public, anon;
grant execute on function public.wheel_bet_many(text, jsonb) to authenticated, service_role;
revoke execute on function public._admin_entrance() from public, anon, authenticated;
