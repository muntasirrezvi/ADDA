-- "From my photo" avatars use paid credits (Pollinations / Cloudflare), so they get their own daily limit:
-- 1 a day for everyone, 3 a day for active VIPs. "Design me" stays on the free model with its own limit.
-- Days follow Bangladesh time.
insert into public.app_settings(key, value) values
  ('ai_photo_daily_limit', '1'),
  ('ai_photo_daily_limit_vip', '3')
on conflict (key) do nothing;

create or replace function public.ai_avatar_quota()
returns jsonb language sql stable security definer set search_path = public as $$
  with d as (select date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka' as since),
       me as (select coalesce(vip_until > now() and coalesce(vip_level, 0) > 0, false) as vip from profiles where id = auth.uid())
  select jsonb_build_object(
    'enabled', coalesce(setting('ai_avatar_enabled'), 'true'::jsonb) = 'true'::jsonb,
    'limit', setting_num('ai_avatar_daily_limit', 3),
    'used', (select count(*) from ai_avatars, d where user_id = auth.uid() and created_at >= d.since and style like 'design-%'),
    'photo_limit', case when (select vip from me) then setting_num('ai_photo_daily_limit_vip', 3) else setting_num('ai_photo_daily_limit', 1) end,
    'photo_used', (select count(*) from ai_avatars, d where user_id = auth.uid() and created_at >= d.since and style not like 'design-%'),
    'vip', coalesce((select vip from me), false))
$$;
