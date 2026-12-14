-- Keep one person's actions from slowing everyone else down.
-- 1) Coins: the wallets table no longer streams every change to phones (bets made it ~40% of the database's work).
--    Instead, when someone ELSE changes your coins (a gift to you, a win settled by another player's refresh,
--    a top-up, an admin), a tiny "your coins changed" signal goes out and the app fetches the balance.
--    Your own actions already return the new balance.
-- 2) One bet at a time per person on the server (a second one in the same moment gets "busy" and the app retries).
-- 3) Requests from the app wait at most 3 s for a lock (was 8 s).
-- 4) A watchdog every minute: if requests pile up, the owner gets a notification (at most once per 30 min).

create table if not exists public.wallet_pings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  at timestamptz not null default now()
);
alter table public.wallet_pings enable row level security;
do $$ begin
  if not exists (select 1 from pg_policies where tablename = 'wallet_pings' and policyname = 'own ping') then
    create policy "own ping" on public.wallet_pings for select to authenticated using (user_id = auth.uid());
  end if;
end $$;
grant select on public.wallet_pings to authenticated;

create or replace function public._wallet_ping() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (new.coins is distinct from old.coins or new.diamonds is distinct from old.diamonds)
     and new.user_id is distinct from auth.uid() then
    insert into wallet_pings(user_id, at) values (new.user_id, now())
    on conflict (user_id) do update set at = excluded.at
      where wallet_pings.at < now() - interval '300 milliseconds';
  end if;
  return new;
end $$;
do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'wallets_ping') then
    create trigger wallets_ping after update of coins, diamonds on public.wallets for each row execute function public._wallet_ping();
  end if;
end $$;

-- the live feed: add wallet_pings (wallets stays until the new app is out; removed in the next migration)
alter publication supabase_realtime set table
  public.calls, public.carrom_games, public.direct_messages, public.family_messages, public.gift_events, public.global_banners,
  public.luckybag_grabs, public.mic_requests, public.notifications, public.relationships, public.room_games, public.room_messages,
  public.room_seats, public.topup_orders, public.wallets, public.wallet_pings;

create or replace function public._take_bet(p_user uuid, p_amount bigint, p_game text, p_meta jsonb default '{}')
returns wallets language plpgsql security definer set search_path = public as $$
declare w wallets; mn numeric := setting_num(p_game || '_min_bet', setting_num('min_bet', 1000));
begin
  -- a game can have its own minimum (e.g. luxcar_min_bet), otherwise the general min_bet
  if p_amount is null or p_amount < mn then raise exception 'minimum bet is % coins', mn; end if;
  -- wait at most 2 s for my own wallet (fast tapping): fail fast instead of holding a database connection for 8 s,
  -- which left no connections for anyone else (rooms couldn't open, voice didn't connect)
  -- one bet at a time per person: if this person's last bet is still being written, say "busy" at once
  -- (the app quietly sends it again) instead of waiting and holding a database connection
  if not pg_try_advisory_xact_lock(hashtextextended('bet:' || p_user::text, 0)) then
    raise exception 'busy, try again';
  end if;
  perform set_config('lock_timeout', '2000ms', true);
  select * into w from wallets where user_id = p_user for update;
  if w.coins < p_amount then raise exception 'insufficient coins'; end if;
  perform _wallet_add(p_user, -p_amount, 0, 'game_bet', p_game, p_meta);
  perform _game_track(p_user, p_game, p_amount, 0);
  select * into w from wallets where user_id = p_user;
  return w;
end $$;

-- app requests wait at most 3 s for a lock (a stuck lock no longer holds connections for 8 s)
alter role authenticated set lock_timeout = '3s';
notify pgrst, 'reload config';

-- watchdog
create table if not exists public.ops_alerts (
  id bigserial primary key,
  at timestamptz not null default now(),
  lock_waits int, long_running int, active int,
  note text
);
alter table public.ops_alerts enable row level security;

create or replace function public.ops_watch() returns void
language plpgsql security definer set search_path = public as $$
declare lw int; lr int; act int; owner_ uuid;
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
end $$;
revoke execute on function public.ops_watch() from public, anon, authenticated;

-- run the watchdog every minute (pg_cron; skipped where it is not available, e.g. the local test database)
do $$ begin
  create extension if not exists pg_cron;
  if not exists (select 1 from cron.job where jobname = 'ops-watch') then
    perform cron.schedule('ops-watch', '* * * * *', 'select public.ops_watch()');
  end if;
exception when others then
  raise notice 'watchdog not scheduled: %', sqlerrm;
end $$;
