-- Room: 10 room admins, host and room admins may set the background photo, and the room card
-- (who is here, how many ever joined, members, admins) behind a tap on the room name.

insert into public.app_settings(key, value) values ('room_admin_max', '10')
on conflict (key) do update set value = '10';

create or replace function public.room_set_bg(p_room bigint, p_url text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not active_user(auth.uid()) then raise exception 'account restricted'; end if;
  if not _room_host_or_admin(p_room) and not is_admin() then raise exception 'only the host and room admins can change the background'; end if;
  -- only pictures uploaded to our own storage
  if p_url is not null and p_url !~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/room-covers/' then raise exception 'upload the picture first'; end if;
  update rooms set bg_url = p_url where id = p_room;
  return p_url;
end $$;
revoke all on function public.room_set_bg(bigint, text) from public, anon;
grant execute on function public.room_set_bg(bigint, text) to authenticated;

create or replace function public.room_card(p_room bigint)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'now', (select count(*) from room_presence where room_id = p_room and left_at is null and last_ping > now() - interval '90 seconds'),
    'joined', (select count(*) from room_presence where room_id = p_room),
    'members', (select count(*) from room_follows where room_id = p_room),
    'people', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'username', p.username, 'avatar_url', p.avatar_url,
                  'avatar_preset', p.avatar_preset, 'public_id', p.public_id, 'owner', p.id = r.owner_id)
                  order by (p.id = r.owner_id) desc, p.username)
                from rooms r join profiles p on p.id = r.owner_id
                  or p.id in (select m.user_id from room_members m where m.room_id = r.id and m.role = 'admin')
               where r.id = p_room), '[]'::jsonb))
$$;
revoke all on function public.room_card(bigint) from public, anon;
grant execute on function public.room_card(bigint) to authenticated;
