-- Rocket launch results for the in-room show: who got how many coins.
create or replace function public.rocket_last_launch(p_room bigint)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'level', l.level,
    'pool', l.pool,
    'at', l.created_at,
    'winners', coalesce((
      select jsonb_agg(jsonb_build_object('user_id', w->>'user_id', 'rank', (w->>'rank')::int, 'coins', (w->>'coins')::bigint,
                                          'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset) order by ord)
      from jsonb_array_elements(l.winners) with ordinality as e(w, ord)
      left join profiles p on p.id = (w->>'user_id')::uuid), '[]'::jsonb))
  from rocket_launches l
  where l.room_id = p_room and l.created_at > now() - interval '10 minutes'
  order by l.id desc limit 1
$$;
revoke all on function public.rocket_last_launch(bigint) from public, anon;
grant execute on function public.rocket_last_launch(bigint) to authenticated;
