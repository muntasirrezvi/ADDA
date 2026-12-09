-- Room background from the owner's own gallery (stored in room-covers); null = use the theme
alter table public.rooms add column if not exists bg_url text;
grant select (bg_url) on public.rooms to authenticated;

create or replace function public.room_set_bg(p_room bigint, p_url text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from rooms where id = p_room and owner_id = auth.uid()) and not is_admin() then raise exception 'only the room owner can change the background'; end if;
  -- only pictures uploaded to our own storage
  if p_url is not null and p_url !~ '^https://[a-z0-9]+\.supabase\.co/storage/v1/object/public/room-covers/' then raise exception 'upload the picture first'; end if;
  update rooms set bg_url = p_url where id = p_room;
  return p_url;
end $$;
revoke all on function public.room_set_bg(bigint, text) from public, anon;
grant execute on function public.room_set_bg(bigint, text) to authenticated;
