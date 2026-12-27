-- Voice minutes, counted by Adda itself (one minute per person connected, like Agora and LiveKit bill),
-- so the console Dashboard can show used and remaining minutes for each voice server.
create table if not exists public.voice_usage (
  day date not null, provider text not null, seconds bigint not null default 0,
  primary key (day, provider)
);
create table if not exists public.voice_plans (
  provider text primary key check (provider in ('agora', 'livekit')),
  minutes int not null, usd numeric not null default 0,
  -- correction entered from the provider's own dashboard, valid for that month only
  adjust_month date, adjust numeric not null default 0,
  updated_at timestamptz not null default now()
);
alter table public.voice_usage enable row level security;
alter table public.voice_plans enable row level security;
insert into public.voice_plans(provider, minutes) values ('agora', 10000), ('livekit', 5000) on conflict do nothing;

create or replace function public._voice_add(p_seconds int)
returns void language sql security definer set search_path = public as $$
  insert into voice_usage(day, provider, seconds)
  select (now() at time zone 'utc')::date,
         coalesce((select value #>> '{}' from app_settings where key = 'voice_provider'), 'agora'), p_seconds
  where p_seconds > 0
  on conflict (day, provider) do update set seconds = voice_usage.seconds + excluded.seconds;
$$;
revoke execute on function public._voice_add(int) from public, anon, authenticated;

-- rooms: every member's heartbeat (listeners use minutes too)
create or replace function public.room_ping(p_room bigint)
returns int language plpgsql security definer set search_path = public as $$
declare n int; me uuid := auth.uid(); here boolean; before int; after int; prev timestamptz;
begin
  select last_ping into prev from room_presence where room_id = p_room and user_id = me and left_at is null limit 1 for update;
  update room_presence set last_ping = now() where room_id = p_room and user_id = me and left_at is null;
  here := found;
  update profile_private set last_seen_at = now() where user_id = me;
  if here then
    perform _voice_add(least(45, greatest(0, extract(epoch from now() - prev)))::int);
  end if;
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
end $$;

-- calls: two people, from answer to hang-up (at most 4 hours)
create or replace function public._voice_call_done()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'ended' and old.status <> 'ended' and new.started_at is not null then
    perform _voice_add(2 * least(14400, greatest(0, extract(epoch from coalesce(new.ended_at, now()) - new.started_at)))::int);
  end if;
  return new;
end $$;
drop trigger if exists voice_call_done on public.calls;
create trigger voice_call_done after update of status on public.calls for each row execute function public._voice_call_done();

create or replace function public.admin_voice_usage()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare m date := date_trunc('month', now() at time zone 'utc')::date; d date := (now() at time zone 'utc')::date;
begin
  if not is_super_admin() then raise exception 'super admins only'; end if;
  return jsonb_build_object(
    'owner', is_owner(),
    'active', coalesce((select value #>> '{}' from app_settings where key = 'voice_provider'), 'agora'),
    'month', m,
    'providers', (select jsonb_agg(jsonb_build_object(
        'provider', p.provider, 'minutes', p.minutes, 'usd', p.usd,
        'used', greatest(0, round(coalesce((select sum(u.seconds) from voice_usage u where u.provider = p.provider and u.day >= m), 0) / 60.0
                + case when p.adjust_month = m then p.adjust else 0 end)),
        'days', (select jsonb_agg(jsonb_build_object('day', g.day::date,
                   'minutes', round(coalesce((select seconds from voice_usage u where u.provider = p.provider and u.day = g.day::date), 0) / 60.0)) order by g.day)
                 from generate_series(d - 13, d, interval '1 day') g(day))
      ) order by p.provider) from voice_plans p));
end $$;

create or replace function public.admin_set_voice_plan(p_provider text, p_minutes int, p_usd numeric, p_used numeric default null)
returns void language plpgsql security definer set search_path = public as $$
declare m date := date_trunc('month', now() at time zone 'utc')::date; counted numeric;
begin
  if not is_owner() then raise exception 'only the Super Admin can change the voice plan'; end if;
  if p_minutes is null or p_minutes < 0 or coalesce(p_usd, -1) < 0 or p_used < 0 then raise exception 'enter numbers that are 0 or more'; end if;
  select coalesce(sum(seconds), 0) / 60.0 into counted from voice_usage where provider = p_provider and day >= m;
  update voice_plans set minutes = p_minutes, usd = p_usd,
    adjust_month = case when p_used is null then adjust_month else m end,
    adjust = case when p_used is null then adjust else p_used - counted end,
    updated_at = now()
  where provider = p_provider;
  if not found then raise exception 'unknown voice server'; end if;
  perform _audit('voice plan', p_provider, jsonb_build_object('minutes', p_minutes, 'usd', p_usd, 'used', p_used));
end $$;
revoke execute on function public.admin_voice_usage(), public.admin_set_voice_plan(text, int, numeric, numeric) from public, anon;
grant execute on function public.admin_voice_usage(), public.admin_set_voice_plan(text, int, numeric, numeric) to authenticated;
