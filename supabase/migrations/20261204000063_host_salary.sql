-- Host salary, like Yari, paid in coins (never real money).
-- A host's week (Saturday to Friday, Dhaka) is judged on two things:
--   * gift income: coins worth of gifts received that week (gifts from accounts on the host's own phone don't count)
--   * valid days: days with at least 60 minutes on the mic (on a seat or the Super Mic, not muted, app open in the room)
-- Reach a level and the salary for that level can be collected after the week ends (for 4 weeks).
-- Salary is at most 12% of the gift income, and a gift only returns 50% as diamonds, so passing gifts between
-- your own accounts always loses coins.
-- Mic time is counted from the room heartbeat (every 30 s): no heartbeat (app closed, phone gone) = no time.

insert into public.app_settings(key, value) values
  ('host_salary_enabled', 'true'),
  ('host_valid_minutes', '60'),
  ('host_salary_claim_weeks', '4'),
  ('host_salary_levels', '[
    {"lv": 1, "gifts": 5000000,    "days": 2, "coins": 250000},
    {"lv": 2, "gifts": 15000000,   "days": 3, "coins": 900000},
    {"lv": 3, "gifts": 40000000,   "days": 4, "coins": 2800000},
    {"lv": 4, "gifts": 100000000,  "days": 5, "coins": 8000000},
    {"lv": 5, "gifts": 250000000,  "days": 5, "coins": 22500000},
    {"lv": 6, "gifts": 500000000,  "days": 6, "coins": 50000000},
    {"lv": 7, "gifts": 1000000000, "days": 6, "coins": 110000000},
    {"lv": 8, "gifts": 2500000000, "days": 7, "coins": 300000000}
  ]')
on conflict (key) do nothing;

create table if not exists public.host_mic_daily (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  seconds int not null default 0,
  last_at timestamptz not null default now(),
  primary key (user_id, day)
);
alter table public.host_mic_daily enable row level security;
revoke all on public.host_mic_daily from anon, authenticated;
grant select on public.host_mic_daily to authenticated;
do $$ begin
  create policy host_mic_own on public.host_mic_daily for select to authenticated using (user_id = auth.uid() or public.is_admin());
exception when duplicate_object then null; end $$;

create table if not exists public.host_salaries (
  user_id uuid not null references public.profiles(id) on delete cascade,
  week_start timestamptz not null,
  level int not null,
  gifts bigint not null,
  valid_days int not null,
  coins bigint not null,
  paid_at timestamptz not null default now(),
  primary key (user_id, week_start)
);
alter table public.host_salaries enable row level security;
revoke all on public.host_salaries from anon, authenticated;
grant select on public.host_salaries to authenticated;
do $$ begin
  create policy host_salaries_own on public.host_salaries for select to authenticated using (user_id = auth.uid() or public.is_admin());
exception when duplicate_object then null; end $$;

-- the heartbeat also counts mic time
create or replace function public.room_ping(p_room bigint)
returns int language plpgsql security definer set search_path = public as $$
declare n int; me uuid := auth.uid(); here boolean;
begin
  update room_presence set last_ping = now() where room_id = p_room and user_id = me and left_at is null;
  here := found;
  update profile_private set last_seen_at = now() where user_id = me;
  if here and (exists (select 1 from room_seats where room_id = p_room and user_id = me and not coalesce(muted, false))
               or exists (select 1 from rooms where id = p_room and super_mic_id = me and not coalesce(super_mic_muted, false))) then
    -- time since the last counted heartbeat, at most 45 s (a missed heartbeat is not counted)
    insert into host_mic_daily(user_id, day, seconds, last_at) values (me, _game_day(), 0, now())
    on conflict (user_id, day) do update
      set seconds = host_mic_daily.seconds + least(45, greatest(0, extract(epoch from now() - host_mic_daily.last_at)))::int,
          last_at = now();
  end if;
  n := _room_count(p_room);
  update rooms set listeners = n where id = p_room and listeners <> n;
  return n;
end $$;

-- one host's week: gift income, mic time, valid days, level and salary
create or replace function public._host_calc(p_user uuid, p_week timestamptz)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  w0 timestamptz := _salary_week(p_week);
  w1 timestamptz := _salary_week(p_week) + interval '7 days';
  d0 date := (_salary_week(p_week) at time zone 'Asia/Dhaka')::date;
  mins int := setting_num('host_valid_minutes', 60)::int;
  gifts bigint; gifters int; days int; secs bigint; daily jsonb;
  lv jsonb := coalesce(setting('host_salary_levels'), '[]'::jsonb);
  level int := 0; coins bigint := 0; nxt jsonb; x jsonb;
begin
  select coalesce(sum(g.total), 0), count(distinct g.sender_id) into gifts, gifters
    from gift_events g
   where g.receiver_id = p_user and g.created_at >= w0 and g.created_at < w1 and g.sender_id <> p_user
     and not exists (select 1 from user_devices a join user_devices b on b.device_id = a.device_id
                      where a.user_id = g.sender_id and b.user_id = p_user);
  select count(*) filter (where seconds >= mins * 60), coalesce(sum(seconds), 0),
         coalesce(jsonb_agg(jsonb_build_object('day', day, 'minutes', seconds / 60) order by day), '[]'::jsonb)
    into days, secs, daily
    from host_mic_daily where user_id = p_user and day >= d0 and day < d0 + 7;
  for x in select * from jsonb_array_elements(lv) order by (value->>'lv')::int loop
    if gifts >= (x->>'gifts')::bigint and days >= (x->>'days')::int then
      level := (x->>'lv')::int; coins := (x->>'coins')::bigint;
    elsif nxt is null then
      nxt := x;
    end if;
  end loop;
  return jsonb_build_object('week_start', w0, 'week_end', w1, 'finished', w1 <= now(),
    'gifts', gifts, 'gifters', gifters, 'valid_days', days, 'mic_minutes', secs / 60, 'daily', daily,
    'level', level, 'coins', coins, 'next', nxt);
end $$;

create or replace function public.my_host_salary()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); w timestamptz := _salary_week(now()); hist jsonb := '[]'; c jsonb; s host_salaries;
        keep int := setting_num('host_salary_claim_weeks', 4)::int;
begin
  if me is null then raise exception 'sign in first'; end if;
  for i in 1..8 loop
    c := _host_calc(me, w - make_interval(days => 7 * i));
    select * into s from host_salaries where user_id = me and week_start = w - make_interval(days => 7 * i);
    if found then
      c := c || jsonb_build_object('level', s.level, 'coins', s.coins, 'status', 'paid', 'paid_at', s.paid_at);
    elsif (c->>'coins')::bigint > 0 then
      c := c || jsonb_build_object('status', case when i <= keep then 'ready' else 'expired' end);
    else
      c := c || jsonb_build_object('status', 'none');
    end if;
    if (c->>'gifts')::bigint > 0 or (c->>'mic_minutes')::int > 0 then hist := hist || jsonb_build_array(c); end if;
  end loop;
  return jsonb_build_object(
    'enabled', coalesce(setting('host_salary_enabled'), 'true'::jsonb) = 'true'::jsonb,
    'current', _host_calc(me, now()),
    'today_minutes', coalesce((select seconds / 60 from host_mic_daily where user_id = me and day = _game_day()), 0),
    'valid_minutes', setting_num('host_valid_minutes', 60),
    'claim_weeks', keep,
    'levels', coalesce(setting('host_salary_levels'), '[]'::jsonb),
    'history', hist);
end $$;

create or replace function public.host_salary_claim(p_week timestamptz)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); w0 timestamptz := _salary_week(p_week); c jsonb; wal wallets;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if coalesce(setting('host_salary_enabled'), 'true'::jsonb) <> 'true'::jsonb then raise exception 'host salary is switched off right now'; end if;
  if w0 + interval '7 days' > now() then raise exception 'this week is not over yet'; end if;
  if w0 < _salary_week(now()) - make_interval(days => 7 * setting_num('host_salary_claim_weeks', 4)::int) then
    raise exception 'this salary has expired';
  end if;
  c := _host_calc(me, w0);
  if (c->>'coins')::bigint <= 0 then raise exception 'no salary for this week'; end if;
  insert into host_salaries(user_id, week_start, level, gifts, valid_days, coins)
  values (me, w0, (c->>'level')::int, (c->>'gifts')::bigint, (c->>'valid_days')::int, (c->>'coins')::bigint)
  on conflict do nothing;
  if not found then raise exception 'already collected'; end if;
  wal := _wallet_add(me, (c->>'coins')::bigint, 0, 'host_salary', 'host',
                     jsonb_build_object('week', w0, 'level', c->'level', 'gifts', c->'gifts', 'days', c->'valid_days'));
  return jsonb_build_object('coins', (c->>'coins')::bigint, 'level', c->'level', 'balance', wal.coins);
end $$;

-- admin: every host with gift income or mic time in a week
create or replace function public.admin_host_salaries(p_week timestamptz default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare w0 timestamptz := _salary_week(coalesce(p_week, now() - interval '7 days')); d0 date; rows jsonb;
begin
  if not is_admin() then raise exception 'admins only'; end if;
  d0 := (w0 at time zone 'Asia/Dhaka')::date;
  select coalesce(jsonb_agg(r order by (r->>'coins')::bigint desc, (r->>'gifts')::bigint desc), '[]'::jsonb) into rows from (
    select _host_calc(u, w0) || jsonb_build_object('user_id', u, 'username', p.username, 'public_id', p.public_id,
             'paid', exists (select 1 from host_salaries s where s.user_id = u and s.week_start = w0)) r
      from (select receiver_id u from gift_events where created_at >= w0 and created_at < w0 + interval '7 days' and receiver_id is not null
            union select user_id from host_mic_daily where day >= d0 and day < d0 + 7) x
      join profiles p on p.id = x.u
  ) y where (r->>'gifts')::bigint > 0 or (r->>'valid_days')::int > 0;
  return jsonb_build_object('week_start', w0, 'week_end', w0 + interval '7 days', 'finished', w0 + interval '7 days' <= now(),
    'rows', rows, 'total_coins', (select coalesce(sum((e->>'coins')::bigint), 0) from jsonb_array_elements(rows) e));
end $$;

create index if not exists host_mic_daily_day on public.host_mic_daily(day);
revoke all on function public._host_calc(uuid, timestamptz) from public, anon, authenticated;
revoke all on function public.my_host_salary(), public.host_salary_claim(timestamptz), public.admin_host_salaries(timestamptz) from public, anon;
grant execute on function public.my_host_salary(), public.host_salary_claim(timestamptz), public.admin_host_salaries(timestamptz) to authenticated;
