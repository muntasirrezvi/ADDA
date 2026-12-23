-- Adda 147: Special IDs and daily tasks exactly as in the prototype.
alter table public.fancy_ids add column if not exists grp text check (grp in ('lucky', 'short', 'pattern'));
insert into public.fancy_ids(id, tier, price_30, currency, active, grp) values
  (888888, 'special', 5000000, 'coins', true, 'lucky'),
  (777777, 'special', 4000000, 'coins', true, 'lucky'),
  (666666, 'special', 3000000, 'coins', true, 'lucky'),
  (520520, 'special', 2000000, 'coins', true, 'lucky'),
  (999999, 'special', 6000000, 'coins', true, 'lucky'),
  (168168, 'special', 1500000, 'coins', true, 'lucky'),
  (10000, 'special', 8000000, 'coins', true, 'short'),
  (12345, 'special', 3000000, 'coins', true, 'short'),
  (55555, 'special', 6000000, 'coins', true, 'short'),
  (20202, 'special', 2000000, 'coins', true, 'short'),
  (88, 'special', 50000000, 'coins', true, 'short'),
  (707, 'special', 20000000, 'coins', true, 'short'),
  (121212, 'special', 1500000, 'coins', true, 'pattern'),
  (345345, 'special', 1000000, 'coins', true, 'pattern'),
  (111222, 'special', 1200000, 'coins', true, 'pattern'),
  (909090, 'special', 1800000, 'coins', true, 'pattern'),
  (123123, 'special', 2000000, 'coins', true, 'pattern'),
  (787878, 'special', 1500000, 'coins', true, 'pattern')
on conflict (id) do update set price_30 = excluded.price_30, currency = 'coins', active = true, grp = excluded.grp;

insert into public.app_settings(key, value) values
  ('daily_tasks', '[{"key": "mic", "need": 5, "title": "Talk on mic for 5 minutes", "coins": 1000, "points": 20}, {"key": "games", "need": 1, "title": "Play 1 game", "coins": 1000, "points": 20}, {"key": "follow", "need": 1, "title": "Follow 1 person", "coins": 1000, "points": 20}]'),
  ('daily_tasks_bonus', '500')
on conflict (key) do update set value = excluded.value;
update public.app_settings set value = value || '{"mic": 10, "mic_daily_cap": 1200}'::jsonb where key = 'xp_rules';

-- mic time is counted by the minute now, not by sitting down
drop trigger if exists task_seat on public.room_seats;
drop trigger if exists xp_seat on public.room_seats;

-- a finished free game (played on the phone) counts for "Play 1 game"
create or replace function public.task_played() returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then perform _task_bump(auth.uid(), 'games', 1); end if;
end $$;
revoke execute on function public.task_played() from public, anon;
grant execute on function public.task_played() to authenticated;

CREATE OR REPLACE FUNCTION public.room_ping(p_room bigint)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare n int; me uuid := auth.uid(); here boolean; before int; after int;
begin
  update room_presence set last_ping = now() where room_id = p_room and user_id = me and left_at is null;
  here := found;
  update profile_private set last_seen_at = now() where user_id = me;
  if here and (exists (select 1 from room_seats where room_id = p_room and user_id = me and not coalesce(muted, false))
               or exists (select 1 from rooms where id = p_room and super_mic_id = me and not coalesce(super_mic_muted, false))) then
    -- time since the last counted heartbeat, at most 45 s (a missed heartbeat is not counted)
    select coalesce((select seconds from host_mic_daily where user_id = me and day = _game_day()), 0) / 60 into before;
    insert into host_mic_daily(user_id, day, seconds, last_at) values (me, _game_day(), 0, now())
    on conflict (user_id, day) do update
      set seconds = host_mic_daily.seconds + least(45, greatest(0, extract(epoch from now() - host_mic_daily.last_at)))::int,
          last_at = now()
    returning seconds / 60 into after;
    -- whole minutes talked: the daily mic task, and +10 XP for every new minute
    if after > before then
      insert into daily_task_progress(user_id, day, task, progress) values (me, _game_day(), 'mic', after)
        on conflict (user_id, day, task) do update set progress = excluded.progress;
      perform _xp_add(me, 'mic', (after - before) * coalesce(_xr('mic'), 10)::bigint, coalesce(_xr('mic_daily_cap'), 1200)::int);
    end if;
  end if;
  n := _room_count(p_room);
  update rooms set listeners = n where id = p_room and listeners <> n;
  return n;
end $function$;

CREATE OR REPLACE FUNCTION public.task_claim(p_task text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me uuid := auth.uid(); d date := _game_day(); t jsonb; p daily_task_progress; pts bigint; coins bigint; bonus bigint := 0; w0 bigint; got bigint := 0;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select v into t from jsonb_array_elements(setting_json('daily_tasks', '[]')) v where v->>'key' = p_task;
  if t is null then raise exception 'Unknown task'; end if;
  select * into p from daily_task_progress where user_id = me and day = d and task = p_task for update;
  if not found or p.progress < (t->>'need')::bigint then raise exception 'Finish the task first'; end if;
  if p.claimed then raise exception 'Already claimed'; end if;
  update daily_task_progress set claimed = true where user_id = me and day = d and task = p_task;
  pts := (t->>'points')::bigint;
  coins := coalesce((t->>'coins')::bigint, 0);
  if coins > 0 and _reward_ok(me) then
    select w.coins into w0 from wallets w where w.user_id = me;
    perform _wallet_add(me, coins, 0, 'reward', 'task', jsonb_build_object('task', p_task));
    -- every task of the day finished: the bonus
    if not exists (select 1 from jsonb_array_elements(setting_json('daily_tasks', '[]')) v
                   where not exists (select 1 from daily_task_progress q where q.user_id = me and q.day = d and q.task = v->>'key' and q.claimed)) then
      bonus := setting_num('daily_tasks_bonus', 500)::bigint;
      perform _wallet_add(me, bonus, 0, 'reward', 'task_all', '{}');
    end if;
    select w.coins - w0 into got from wallets w where w.user_id = me;
  end if;
  -- bonus XP for each finished daily task (capped per day)
  perform _xp_add(me, 'daily_task', coalesce(_xr('daily_task'), 5)::bigint, coalesce(_xr('daily_task_cap'), 40)::int);
  insert into user_points(user_id, points) values (me, pts)
    on conflict (user_id) do update set points = user_points.points + excluded.points, updated_at = now();
  return jsonb_build_object('points', (select points from user_points where user_id = me), 'got', pts, 'coins', got, 'bonus', bonus);
end $function$;

CREATE OR REPLACE FUNCTION public.fancy_buy(p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me uuid := auth.uid(); f fancy_ids; w wallets; until timestamptz;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into f from fancy_ids where id = p_id and active for update;
  if not found then raise exception 'this ID is not for sale'; end if;
  if f.grp is not null and f.owner_id is not null then raise exception 'Already sold: each special ID is sold only once'; end if;
  if f.owner_id is not null and f.owner_id <> me and f.expires_at > now() then raise exception 'someone else has this ID right now'; end if;
  if exists (select 1 from profiles where public_id = p_id and id <> me) then raise exception 'this ID is taken'; end if;
  select * into w from wallets where user_id = me for update;
  if f.currency = 'diamonds' then
    if w.diamonds < f.price_30 then raise exception 'not enough diamonds'; end if;
    w := _wallet_add(me, 0, -f.price_30, 'store', 'fancy_id', jsonb_build_object('fancy_id', p_id, 'days', 30, 'currency', 'diamonds'));
  else
    if w.coins < f.price_30 then raise exception 'insufficient coins'; end if;
    w := _wallet_add(me, -f.price_30, 0, 'store', 'fancy_id', jsonb_build_object('fancy_id', p_id, 'days', 30));
  end if;
  -- renting a second number ends the first one
  update fancy_ids set owner_id = null, expires_at = null where owner_id = me and id <> p_id and grp is null;
  until := greatest(case when f.owner_id = me then f.expires_at end, now()) + interval '30 days';
  if f.grp is not null then until := now() + interval '100 years'; end if;
  update fancy_ids set owner_id = me, expires_at = until where id = p_id;
  update profiles set fancy_id = p_id, fancy_until = until where id = me;
  return jsonb_build_object('coins', w.coins, 'diamonds', w.diamonds, 'fancy_id', p_id, 'expires_at', until);
end $function$;

CREATE OR REPLACE FUNCTION public.fancy_list()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'ids', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'tier', f.tier, 'price_30', f.price_30, 'grp', f.grp, 'currency', f.currency,
              'taken', f.owner_id is not null and (f.grp is not null or f.expires_at > now()) and f.owner_id <> auth.uid(),
              'mine', f.owner_id = auth.uid() and f.expires_at > now(), 'expires_at', case when f.owner_id = auth.uid() then f.expires_at end)
            order by case f.tier when 'legend' then 0 when 'triple' then 1 when 'seven' then 2 when 'quad' then 3 else 4 end, f.id)
       from fancy_ids f where f.active and f.grp is not null), '[]'::jsonb),
    'mine', (select case when fancy_until > now() then fancy_id end from profiles where id = auth.uid()),
    'public_id', (select public_id from profiles where id = auth.uid()))
$function$;

-- ---- lucky wheel: one free spin a day -----------------------------------
insert into public.app_settings(key, value) values
  ('wheel_prizes', '[{"w": 1, "coins": 100}, {"w": 1, "item": "frame_angel", "days": 1, "name": "Golden Halo (1 day)"}, {"w": 1, "coins": 500}, {"w": 1, "item": "frame_ice", "days": 1, "name": "Ice Bubble (1 day)"}, {"w": 1, "coins": 200}, {"w": 1, "coins": 300}, {"w": 1, "coins": 100}, {"w": 1, "item": "frame_diamond", "days": 1, "name": "Star frame (1 day)"}]'),
  ('points_chests', '[[20, 0], [40, 0], [60, 0], [80, 0], [100, 0]]')
on conflict (key) do update set value = excluded.value;

CREATE OR REPLACE FUNCTION public.wheel_spin()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me uuid := auth.uid(); cost bigint := setting_num('wheel_cost', 100); prizes jsonb := setting_json('wheel_prizes', '[]');
        total numeric; r numeric; acc numeric := 0; pick jsonb; idx int := 0; x record; have bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  perform pg_advisory_xact_lock(hashtext('wheel' || me::text));
  if not _reward_ok(me) then raise exception 'Free rewards are only for the first accounts on a phone'; end if;
  if exists (select 1 from wheel_spins where user_id = me and created_at >= _game_day()::timestamp at time zone 'Asia/Dhaka') then
    raise exception 'Next free spin tomorrow';
  end if;
  cost := 0;
  select sum((v->>'w')::numeric) into total from jsonb_array_elements(prizes) v;
  r := random() * total;
  for x in select v, i from jsonb_array_elements(prizes) with ordinality t(v, i) order by i loop
    acc := acc + (x.v->>'w')::numeric;
    if r < acc then pick := x.v; idx := x.i - 1; exit; end if;
  end loop;
  if pick is null then pick := prizes -> 0; idx := 0; end if;
  pick := pick - 'w';
  insert into wheel_spins(user_id, cost, prize) values (me, 0, pick);
  if (pick->>'coins') is not null then
    perform _wallet_add(me, (pick->>'coins')::bigint, 0, 'reward', 'wheel', '{}');
  elsif (pick->>'item') is not null then
    perform _give_item(me, pick->>'item', coalesce((pick->>'days')::int, 1));
  end if;
  return jsonb_build_object('index', idx, 'prize', pick, 'points', (select points from user_points where user_id = me));
end $function$;

create or replace function public.wheel_info() returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'free', not exists (select 1 from wheel_spins where user_id = auth.uid() and created_at >= _game_day()::timestamp at time zone 'Asia/Dhaka'),
    'points', _today_points(auth.uid()),
    'cost', 0,
    'prizes', (select coalesce(jsonb_agg(v - 'w' order by i), '[]'::jsonb) from jsonb_array_elements(setting_json('wheel_prizes', '[]')) with ordinality x(v, i)),
    'recent', '[]'::jsonb)
$$;

-- activity points (out of 100): 20 for each daily task, 20 for check-in, 20 for the free spin
create or replace function public._today_points(p_user uuid) returns bigint language sql stable security definer set search_path = public as $$
  select coalesce((select sum((t.v->>'points')::bigint)
      from daily_task_progress p
      join jsonb_array_elements(setting_json('daily_tasks', '[]')) t(v) on t.v->>'key' = p.task
     where p.user_id = p_user and p.day = _game_day() and p.claimed), 0)
    + case when exists (select 1 from daily_checkins where user_id = p_user and day = current_date) then 20 else 0 end
    + case when exists (select 1 from wheel_spins where user_id = p_user and created_at >= _game_day()::timestamp at time zone 'Asia/Dhaka') then 20 else 0 end
$$;

-- each chest gives a free frame for 1 day
create or replace function public.points_chest_open(p_tier integer) returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); c jsonb := setting_json('points_chests', '[]')->p_tier; w wallets;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if c is null then raise exception 'unknown chest'; end if;
  if _today_points(me) < (c->>0)::int then raise exception 'Earn % points today to open this chest', (c->>0); end if;
  insert into points_chest_claims(user_id, day, tier) values (me, _game_day(), p_tier) on conflict do nothing;
  if not found then raise exception 'Already opened today'; end if;
  perform _give_item(me, 'frame_laurel', 1);
  select * into w from wallets where user_id = me;
  return jsonb_build_object('coins', w.coins, 'got', 0, 'item', 'frame_laurel', 'days', 1);
end $$;

CREATE OR REPLACE FUNCTION public.daily_tasks()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me uuid := auth.uid(); d date := _game_day();
begin
  if me is null then raise exception 'sign in first'; end if;
  -- opening the task list is the check-in
  insert into daily_task_progress(user_id, day, task, progress) values (me, d, 'checkin', 1) on conflict do nothing;
  return jsonb_build_object(
    'points', coalesce((select points from user_points where user_id = me), 0),
  'free_cap', setting_num('free_coin_daily_cap', 0),
  'free_today', coalesce((select sum(coins) from transactions where user_id = me and kind = 'reward'
      and coalesce(ref, '') not in ('welcome', 'level_reward') and created_at >= date_trunc('day', now())), 0),
    'wheel_cost', setting_num('wheel_cost', 100),
    'tasks', (select coalesce(jsonb_agg(t.v || jsonb_build_object(
                 'progress', least(coalesce(p.progress, 0), (t.v->>'need')::bigint),
                 'claimed', coalesce(p.claimed, false)) order by t.i), '[]'::jsonb)
                from jsonb_array_elements(setting_json('daily_tasks', '[]')) with ordinality t(v, i)
                left join daily_task_progress p on p.user_id = me and p.day = d and p.task = t.v->>'key'),
    'resets_at', (d + 1)::timestamp at time zone 'Asia/Dhaka');
end $function$;
