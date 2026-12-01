-- Every room can have 5 room admins besides the host (the host no longer takes one of the 5 places).
-- Only the host and the room's own admins can rename the room or change its picture.

create or replace function public.set_room_admin(p_room bigint, p_user uuid, p_admin boolean)
returns void language plpgsql security definer set search_path = public as $$
declare mx int := greatest(setting_num('room_admin_max', 5)::int, 5); own uuid;
begin
  select owner_id into own from rooms where id = p_room for update;
  if own is null then raise exception 'Room not found'; end if;
  if own <> auth.uid() and not is_admin() then raise exception 'only the room owner can choose admins'; end if;
  if own = p_user then raise exception 'the owner is already in charge'; end if;
  if p_admin and not exists (select 1 from room_members where room_id = p_room and user_id = p_user and role = 'admin')
     and (select count(*) from room_members where room_id = p_room and role = 'admin' and user_id <> own) >= mx then
    raise exception 'A room can have up to % admins. Remove one first.', mx;
  end if;
  insert into room_members(room_id, user_id, role) values (p_room, p_user, case when p_admin then 'admin' else 'member' end)
    on conflict (room_id, user_id) do update set role = case when p_admin then 'admin' else 'member' end;
  insert into room_messages(room_id, user_id, kind, body)
    values (p_room, p_user, 'system', case when p_admin then 'is now a room admin 🛡️' else 'is no longer a room admin' end);
end $$;

create or replace function public.room_roles(p_room bigint)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'owner', (select owner_id from rooms where id = p_room),
    'max', greatest(setting_num('room_admin_max', 5)::int, 5),
    'admins', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'public_id', p.public_id))
                 from room_members m join profiles p on p.id = m.user_id where m.room_id = p_room and m.role = 'admin'
                   and m.user_id <> (select owner_id from rooms where id = p_room)), '[]'::jsonb),
    'blocked', case when is_room_admin(p_room) then coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'public_id', p.public_id))
                 from room_members m join profiles p on p.id = m.user_id where m.room_id = p_room and m.role = 'banned'), '[]'::jsonb) else '[]'::jsonb end)
$$;

-- host or the room's own admins only (app staff use the admin console instead)
create or replace function public._room_host_or_admin(p_room bigint) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from rooms where id = p_room and owner_id = auth.uid())
      or exists (select 1 from room_members where room_id = p_room and user_id = auth.uid() and role = 'admin')
$$;
create or replace function public.room_edit(p_room bigint, p_name text default null, p_cover_url text default null,
  p_clear_cover boolean default false, p_announcement text default null, p_group_a text default null, p_group_b text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); r rooms; n text := nullif(trim(coalesce(p_name, '')), '');
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _room_host_or_admin(p_room) then raise exception 'Only the host and room admins can edit the room'; end if;
  select * into r from rooms where id = p_room for update;
  if not found then raise exception 'Room not found'; end if;
  if r.status = 'suspended' then raise exception 'This room is suspended'; end if;
  if n is not null and (char_length(n) < 2 or char_length(n) > 30) then raise exception 'Room name must be 2 to 30 characters'; end if;
  if p_cover_url is not null then
    -- the picture must be in the room-covers folder of the person editing (or the owner)
    if p_cover_url !~ ('/storage/v1/object/public/room-covers/(' || me::text || '|' || r.owner_id::text || '|admin)/') then
      raise exception 'Upload the picture again';
    end if;
    perform set_config('adda.cover_ok', p_cover_url, true);
  end if;
  update rooms set
    name = coalesce(n, name),
    cover_url = case when p_clear_cover then null else coalesce(p_cover_url, cover_url) end,
    announcement = coalesce(left(p_announcement, 300), announcement),
    group_a = coalesce(nullif(left(trim(p_group_a), 12), ''), group_a),
    group_b = coalesce(nullif(left(trim(p_group_b), 12), ''), group_b)
   where id = p_room returning * into r;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system',
    case when n is not null and p_cover_url is not null then 'changed the room name and picture'
         when n is not null then 'renamed the room to ' || n
         when p_cover_url is not null or p_clear_cover then 'changed the room picture'
         when p_group_a is not null or p_group_b is not null then 'renamed the groups: ' || r.group_a || ' vs ' || r.group_b
         else 'updated the room notice' end);
  return jsonb_build_object('name', r.name, 'cover_url', r.cover_url, 'announcement', r.announcement, 'group_a', r.group_a, 'group_b', r.group_b);
end $$;
revoke all on function public.room_edit(bigint, text, text, boolean, text, text, text) from public, anon;
grant execute on function public.room_edit(bigint, text, text, boolean, text, text, text) to authenticated;
