-- "Find" on a profile: the voice room someone is in right now, but only while they sit on a mic seat
-- (or the Super Mic) of an open room and are really online (an app that was killed leaves its seat
-- behind; the online check keeps that from showing). Nothing between two people who block each other.
create or replace function public.user_live_room(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('room_id', r.id, 'name', r.name, 'cover_url', r.cover_url, 'locked', coalesce(r.locked, false))
    from rooms r
   where r.status = 'open' and r.deleted_at is null
     and (r.super_mic_id = p_user or exists (select 1 from room_seats s where s.room_id = r.id and s.user_id = p_user))
     and exists (select 1 from profile_private v where v.user_id = p_user
                  and v.last_seen_at > now() - make_interval(secs => setting_num('online_window_seconds', 120)))
     and auth.uid() is not null
     and not exists (select 1 from blocks b where (b.blocker_id = p_user and b.blocked_id = auth.uid()) or (b.blocker_id = auth.uid() and b.blocked_id = p_user))
   order by r.id
   limit 1
$$;
revoke execute on function public.user_live_room(uuid) from public, anon;
grant execute on function public.user_live_room(uuid) to authenticated, service_role;
