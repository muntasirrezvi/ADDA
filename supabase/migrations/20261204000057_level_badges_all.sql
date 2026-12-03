-- Level badges: every level from 1 up to your level is yours (one badge per level, 1-100).
create or replace function public.user_badge_wall(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'level', (select user_level from profiles where id = p_user),
    'xp', (select user_xp from profiles where id = p_user),
    'next_xp', (select 50 * power(user_level, 2)::bigint from profiles where id = p_user),
    'this_xp', (select 50 * power(user_level - 1, 2)::bigint from profiles where id = p_user),
    'live', coalesce((select jsonb_agg(jsonb_build_object('b', badge, 'r', rank, 'until', expires_at) order by rank, awarded_at desc)
                        from user_badges where user_id = p_user and expires_at > now()), '[]'::jsonb),
    'won', coalesce((select jsonb_object_agg(badge, n) from (select badge, count(*) n from user_badges
                        where user_id = p_user and badge like 'top\_%' group by badge) z), '{}'::jsonb),
    -- every level reached so far has its badge (free on level-up), from Lv 1
    'levels', coalesce((select jsonb_agg(l order by l) from profiles p, generate_series(1, greatest(p.user_level, 1)) l where p.id = p_user), '[]'::jsonb))
$$;
