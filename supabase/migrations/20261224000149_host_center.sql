-- Host center as in the approved prototype: this week and last week, a weekly goal
-- (20 hours on the mic and 3.5M coins in gifts -> gold wing frame for 7 days + 500K coins), week starts Monday.
-- Host salary is "coming soon" there, so it starts switched off (staff can switch it on again).
insert into public.app_settings(key, value) values
  ('host_salary_enabled', 'false'), ('host_goal_mic_minutes', '1200'), ('host_goal_gifts', '3500000'),
  ('host_goal_coins', '500000'), ('host_goal_frame', '"frame_seraph"')
on conflict (key) do update set value = excluded.value;

create or replace function public._host_week(p_user uuid, d0 date)
returns jsonb language sql stable security definer set search_path = public as $$
  with w as (select (d0::timestamp at time zone 'Asia/Dhaka') as a, ((d0 + 7)::timestamp at time zone 'Asia/Dhaka') as b)
  select jsonb_build_object(
    'mic_minutes', (select coalesce(sum(seconds), 0) / 60 from host_mic_daily where user_id = p_user and day >= d0 and day < d0 + 7),
    'days', (select count(*) from host_mic_daily where user_id = p_user and day >= d0 and day < d0 + 7
              and seconds >= setting_num('host_valid_minutes', 60) * 60),
    'gifts', (select coalesce(sum(g.total), 0) from gift_events g, w
               where g.receiver_id = p_user and g.created_at >= w.a and g.created_at < w.b and g.sender_id <> p_user
                 and not exists (select 1 from user_devices x join user_devices y on y.device_id = x.device_id
                                  where x.user_id = g.sender_id and y.user_id = p_user)),
    'fans', (select count(*) from user_follows f, w where f.followee_id = p_user and f.created_at >= w.a and f.created_at < w.b))
$$;

create or replace function public.host_center()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); d0 date := date_trunc('week', now() at time zone 'Asia/Dhaka')::date; h hosts;
begin
  if me is null then raise exception 'sign in first'; end if;
  select * into h from hosts where user_id = me;
  return jsonb_build_object(
    'host', coalesce(h.status, 'none'),
    'since', h.approved_at,
    'level', (_host_calc(me, now())->>'level')::int,
    'family', (select f.name from family_members m join families f on f.id = m.family_id where m.user_id = me and m.left_at is null limit 1),
    'salary_on', coalesce(setting('host_salary_enabled'), 'false'::jsonb) = 'true'::jsonb,
    'this_week', _host_week(me, d0),
    'last_week', _host_week(me, d0 - 7),
    'mic_need', setting_num('host_goal_mic_minutes', 1200),
    'gift_need', setting_num('host_goal_gifts', 3500000),
    'goal_coins', setting_num('host_goal_coins', 500000),
    'claimed', exists (select 1 from reward_claims where user_id = me and kind = 'host_goal' and level = to_char(d0, 'YYYYMMDD')::int),
    'claimed_last', exists (select 1 from reward_claims where user_id = me and kind = 'host_goal' and level = to_char(d0 - 7, 'YYYYMMDD')::int));
end $$;

-- p_last: claim last week's bonus (it can be collected during the following week)
create or replace function public.host_goal_claim(p_last boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); d0 date := date_trunc('week', now() at time zone 'Asia/Dhaka')::date - case when p_last then 7 else 0 end;
  s jsonb; coins bigint := setting_num('host_goal_coins', 500000); w wallets; fr text := coalesce(setting('host_goal_frame') #>> '{}', 'frame_seraph'); until timestamptz;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not exists (select 1 from hosts where user_id = me and status = 'active') then raise exception 'only official hosts can get this'; end if;
  s := _host_week(me, d0);
  if (s->>'mic_minutes')::int < setting_num('host_goal_mic_minutes', 1200) or (s->>'gifts')::bigint < setting_num('host_goal_gifts', 3500000) then
    raise exception 'reach both goals first';
  end if;
  insert into reward_claims(user_id, kind, level) values (me, 'host_goal', to_char(d0, 'YYYYMMDD')::int) on conflict do nothing;
  if not found then raise exception 'already collected'; end if;
  insert into user_items(user_id, item_id, expires_at) values (me, fr, now() + interval '7 days')
  on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now()) + interval '7 days'
  returning expires_at into until;
  w := _wallet_add(me, coins, 0, 'host_goal', to_char(d0, 'YYYYMMDD'), '{}');
  return jsonb_build_object('coins', w.coins, 'got', coins, 'frame_until', until);
end $$;

revoke all on function public._host_week(uuid, date) from public, anon, authenticated;
revoke all on function public.host_center(), public.host_goal_claim(boolean) from public, anon;
grant execute on function public.host_center(), public.host_goal_claim(boolean) to authenticated;
