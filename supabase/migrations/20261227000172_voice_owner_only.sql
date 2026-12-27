create or replace function public.admin_voice_usage()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare m date := date_trunc('month', now() at time zone 'utc')::date; d date := (now() at time zone 'utc')::date;
begin
  if not is_owner() then raise exception 'only the Super Admin can see voice minutes'; end if;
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
