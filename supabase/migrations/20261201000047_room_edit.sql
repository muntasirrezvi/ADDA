-- Edit the room from inside it: owner and room admins can change the picture, name, notice and group names.

create or replace function public.check_room_style() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if is_admin() then return new; end if;
  if new.theme is distinct from coalesce(old.theme, '') and exists (select 1 from room_themes where id = new.theme and price > 0)
     and not exists (select 1 from user_themes where user_id = new.owner_id and theme_id = new.theme) then
    raise exception 'buy this theme first';
  end if;
  if new.cover_template is distinct from coalesce(old.cover_template, '') and exists (select 1 from room_cover_templates where id = new.cover_template and (price > 0 or not active)) then
    raise exception 'this cover template is not available';
  end if;
  if new.cover_url is distinct from old.cover_url and new.cover_url is not null
     and new.cover_url is distinct from nullif(current_setting('adda.cover_ok', true), '')
     and new.cover_url !~ ('/storage/v1/object/public/room-covers/(' || new.owner_id::text || '|admin)/') then
    raise exception 'upload the cover to your own folder first';
  end if;
  return new;
end $$;

create or replace function public.room_edit(p_room bigint, p_name text default null, p_cover_url text default null,
  p_clear_cover boolean default false, p_announcement text default null, p_group_a text default null, p_group_b text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); r rooms; n text := nullif(trim(coalesce(p_name, '')), '');
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not is_room_admin(p_room) then raise exception 'Only the room owner and room admins can edit the room'; end if;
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
