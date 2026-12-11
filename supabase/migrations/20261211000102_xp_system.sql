-- ID level: XP history, configurable level curve, streak + daily-task bonus XP, level info for the app,
-- admin XP log with a suspicious-XP flag, admin control of level rewards, Super Admin frame.

create table if not exists public.xp_log (
  id bigserial primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  source text not null,
  xp bigint not null,
  total bigint not null,
  level int not null,
  at timestamptz not null default now()
);
create index if not exists xp_log_user on public.xp_log(user_id, id desc);
create index if not exists xp_log_at on public.xp_log(at desc);
alter table public.xp_log enable row level security;

-- new XP rules (kept if an admin already set them)
update public.app_settings set value = '{"streak_bonus": 50, "daily_task": 5, "daily_task_cap": 40}'::jsonb || value where key = 'xp_rules';
insert into public.app_settings(key, value) values ('level_xp_base', '50'), ('level_max', '100'), ('xp_alert_daily', '3000')
on conflict (key) do nothing;

-- Lv L needs level_xp_base × (L-1)² XP, up to level_max (admin can change both)
create or replace function public.user_level_for(p_xp bigint) returns int
language sql stable set search_path = public as $$
  select least(setting_num('level_max', 100)::int, greatest(1, floor(sqrt(greatest(p_xp, 0) / setting_num('level_xp_base', 50)))::int + 1))
$$;
create or replace function public.user_level_need(p_level int) returns bigint
language sql stable set search_path = public as $$ select (setting_num('level_xp_base', 50) * power(greatest(p_level, 1) - 1, 2))::bigint $$;

create or replace function public._xp_add(p_user uuid, p_source text, p_xp bigint, p_cap int default null)
returns void language plpgsql security definer set search_path = public as $$
declare d date := (now() at time zone 'Asia/Dhaka')::date; got int; old_lv int; new_lv int; l int;
begin
  if p_user is null or p_xp is null or p_xp <= 0 then return; end if;
  if p_cap is not null then
    insert into user_xp_daily(user_id, day, source, xp) values (p_user, d, p_source, 0) on conflict do nothing;
    select xp into got from user_xp_daily where user_id = p_user and day = d and source = p_source for update;
    p_xp := least(p_xp, p_cap - got);
    if p_xp <= 0 then return; end if;
    update user_xp_daily set xp = xp + p_xp where user_id = p_user and day = d and source = p_source;
  end if;
  select user_level into old_lv from profiles where id = p_user;
  update profiles set user_xp = user_xp + p_xp, user_level = user_level_for(user_xp + p_xp) where id = p_user returning user_level into new_lv;
  -- every XP gain is written down (XP history for the user, XP log for admins)
  insert into xp_log(user_id, source, xp, total, level) select p_user, p_source, p_xp, user_xp, user_level from profiles where id = p_user;
  if new_lv > old_lv then
    for l in old_lv + 1 .. new_lv loop
      insert into user_badges(user_id, badge) values (p_user, 'level_' || l) on conflict do nothing;
    end loop;
    perform _notify(p_user, 'Level up! You are now Lv ' || new_lv || ' 🎖️', 'You unlocked the Lv ' || new_lv || ' badge. Keep chatting, gifting and playing to go higher.',
                    jsonb_build_object('type', 'level', 'level', new_lv));
  end if;
end $$;

create or replace function public._xp_tx() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'gift_sent' and new.coins < 0 then
    perform _xp_add(new.user_id, 'gift', greatest(1, floor(-new.coins / _xr('gift_coins_per_xp')))::bigint);
  elsif new.kind = 'gift_received' and new.diamonds > 0 then
    perform _xp_add(new.user_id, 'charm', greatest(1, floor(new.diamonds / _xr('received_diamonds_per_xp')))::bigint);
  elsif new.kind in ('game_bet', 'party_stake') and new.coins < 0 then
    perform _xp_add(new.user_id, 'game', greatest(1, floor(-new.coins / _xr('bet_coins_per_xp')))::bigint, _xr('bet_daily_cap')::int);
  elsif new.kind in ('topup', 'agent_buy', 'store_transfer') and new.coins > 0 then
    perform _xp_add(new.user_id, 'buy', greatest(1, floor(new.coins / _xr('buy_coins_per_xp')))::bigint);
  elsif new.kind = 'reward' and new.ref = 'checkin' then
    perform _xp_add(new.user_id, 'checkin', _xr('checkin')::bigint, _xr('checkin')::int);
    -- 7 days in a row: a streak bonus once per week
    if coalesce((new.meta->>'day')::int, 0) >= 7 then
      perform _xp_add(new.user_id, 'streak', coalesce(_xr('streak_bonus'), 50)::bigint, coalesce(_xr('streak_bonus'), 50)::int);
    end if;
  elsif new.kind = 'diamond_task' then
    perform _xp_add(new.user_id, 'task', _xr('diamond_task')::bigint);
  end if;
  return null;
exception when others then return null;  -- XP must never block money
end $$;

create or replace function public.task_claim(p_task text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); d date := _game_day(); t jsonb; p daily_task_progress; pts bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select v into t from jsonb_array_elements(setting_json('daily_tasks', '[]')) v where v->>'key' = p_task;
  if t is null then raise exception 'Unknown task'; end if;
  select * into p from daily_task_progress where user_id = me and day = d and task = p_task for update;
  if not found or p.progress < (t->>'need')::bigint then raise exception 'Finish the task first'; end if;
  if p.claimed then raise exception 'Already claimed'; end if;
  update daily_task_progress set claimed = true where user_id = me and day = d and task = p_task;
  pts := (t->>'points')::bigint;
  -- bonus XP for each finished daily task (capped per day)
  perform _xp_add(me, 'daily_task', coalesce(_xr('daily_task'), 5)::bigint, coalesce(_xr('daily_task_cap'), 40)::int);
  insert into user_points(user_id, points) values (me, pts)
    on conflict (user_id) do update set points = user_points.points + excluded.points, updated_at = now();
  return jsonb_build_object('points', (select points from user_points where user_id = me), 'got', pts);
end $$;

-- what the Level page shows: XP bar, XP history, reward history
create or replace function public.level_info()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); p profiles;
begin
  select * into p from profiles where id = me;
  return jsonb_build_object('level', p.user_level, 'xp', p.user_xp,
    'this_at', user_level_need(p.user_level), 'next_at', user_level_need(p.user_level + 1), 'max', setting_num('level_max', 100)::int,
    'xp_history', coalesce((select jsonb_agg(x order by x.id desc) from (select id, source, xp, total, level, at from xp_log where user_id = me order by id desc limit 60) x), '[]'),
    'reward_history', coalesce((select jsonb_agg(jsonb_build_object('kind', c.kind, 'level', c.level, 'at', c.at, 'coins', r.coins, 'vip', r.vip, 'vip_days', r.vip_days, 'items', r.items, 'theme', r.theme) order by c.at desc)
       from reward_claims c left join level_rewards r on r.kind = c.kind and r.level = c.level where c.user_id = me), '[]'));
end $$;
grant execute on function public.level_info() to authenticated;

-- admins: XP log (one user, or everyone), and who got suspiciously much XP today
create or replace function public.admin_xp_log(p_user uuid default null, p_limit int default 200)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'admins only'; end if;
  return jsonb_build_object(
    'rows', coalesce((select jsonb_agg(x order by x.id desc) from (
       select l.id, l.user_id, p.username, p.public_id, l.source, l.xp, l.total, l.level, l.at
         from xp_log l join profiles p on p.id = l.user_id
        where p_user is null or l.user_id = p_user order by l.id desc limit least(greatest(p_limit, 1), 1000)) x), '[]'),
    'suspicious', coalesce((select jsonb_agg(s order by s.xp desc) from (
       select l.user_id, p.username, p.public_id, sum(l.xp) xp, count(*) events, jsonb_object_agg(l.source, l.xp) by_source
         from (select user_id, source, sum(xp) xp from xp_log where at >= date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka' group by 1, 2) l
         join profiles p on p.id = l.user_id
        group by l.user_id, p.username, p.public_id
       having sum(l.xp) > setting_num('xp_alert_daily', 3000)) s), '[]'));
end $$;
revoke all on function public.admin_xp_log(uuid, int) from public, anon;
grant execute on function public.admin_xp_log(uuid, int) to authenticated;

-- admins: add or change a level / wealth reward (coins 0 and nothing else = no reward)
create or replace function public.admin_level_reward_set(p_kind text, p_level int, p_coins bigint, p_vip int, p_vip_days int, p_items jsonb, p_theme text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'admins only'; end if;
  if p_kind not in ('level', 'wealth') or p_level < 1 then raise exception 'bad level'; end if;
  insert into level_rewards(kind, level, coins, vip, vip_days, items, theme)
  values (p_kind, p_level, greatest(coalesce(p_coins, 0), 0), coalesce(p_vip, 0), coalesce(p_vip_days, 0), coalesce(p_items, '[]'), nullif(p_theme, ''))
  on conflict (kind, level) do update set coins = excluded.coins, vip = excluded.vip, vip_days = excluded.vip_days, items = excluded.items, theme = excluded.theme;
  insert into audit_log(actor_id, action, target, meta) values (auth.uid(), 'level_reward_set', p_kind || ':' || p_level, jsonb_build_object('coins', p_coins, 'items', p_items));
end $$;
revoke all on function public.admin_level_reward_set(text, int, bigint, int, int, jsonb, text) from public, anon;
grant execute on function public.admin_level_reward_set(text, int, bigint, int, int, jsonb, text) to authenticated;

-- Super Admin frame: not sold, worn automatically by admins
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency)
values ('frame_super_admin', 'frame', 'Super Admin', 0, 0, 0, 99, false, 'coins') on conflict (id) do nothing;
