-- Tasks & rewards: points earned today from daily tasks open 4 chests (1, 4, 20, 40 points)
insert into public.app_settings(key, value) values ('points_chests', '[[1, 50000], [4, 200000], [20, 1000000], [40, 3000000]]')
on conflict (key) do nothing;

create table if not exists public.points_chest_claims (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  tier int not null,
  primary key (user_id, day, tier)
);
alter table public.points_chest_claims enable row level security;

create or replace function public._today_points(p_user uuid) returns bigint
language sql stable security definer set search_path = public as $$
  select coalesce(sum((t.v->>'points')::bigint), 0)
    from daily_task_progress p
    join jsonb_array_elements(setting_json('daily_tasks', '[]')) t(v) on t.v->>'key' = p.task
   where p.user_id = p_user and p.day = _game_day() and p.claimed
$$;

create or replace function public.points_chests()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); pts bigint := _today_points(me);
begin
  return jsonb_build_object('today', pts, 'resets_at', (_game_day() + 1)::timestamp at time zone 'Asia/Dhaka',
    'chests', coalesce((select jsonb_agg(jsonb_build_object('tier', i - 1, 'need', (c->>0)::int, 'coins', (c->>1)::bigint,
        'claimed', exists (select 1 from points_chest_claims k where k.user_id = me and k.day = _game_day() and k.tier = i - 1)) order by i)
      from jsonb_array_elements(setting_json('points_chests', '[]')) with ordinality x(c, i)), '[]'));
end $$;
grant execute on function public.points_chests() to authenticated;

create or replace function public.points_chest_open(p_tier int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); c jsonb := setting_json('points_chests', '[]')->p_tier; w wallets;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if c is null then raise exception 'unknown chest'; end if;
  if _today_points(me) < (c->>0)::int then raise exception 'Earn % points today to open this chest', (c->>0); end if;
  insert into points_chest_claims(user_id, day, tier) values (me, _game_day(), p_tier) on conflict do nothing;
  if not found then raise exception 'Already opened today'; end if;
  w := _wallet_add(me, (c->>1)::bigint, 0, 'reward', 'points_chest', jsonb_build_object('tier', p_tier));
  return jsonb_build_object('coins', w.coins, 'got', (c->>1)::bigint);
end $$;
revoke all on function public.points_chest_open(int) from public, anon;
grant execute on function public.points_chest_open(int) to authenticated;
