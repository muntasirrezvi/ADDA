-- Console "Delete" for catalogue items (gifts, coin packs, music, cover templates, themes, banners).
-- A plain delete failed once an item had been used (a gift already sent, a pack already bought), so staff
-- could never get rid of something they added. Now: never used -> really deleted; used -> taken out of
-- the app (active off) and out of the console list (removed_at), while old history keeps pointing at it.
alter table public.gifts add column if not exists removed_at timestamptz;
alter table public.coin_packs add column if not exists removed_at timestamptz;
alter table public.music_tracks add column if not exists removed_at timestamptz;
alter table public.room_cover_templates add column if not exists removed_at timestamptz;
alter table public.room_themes add column if not exists removed_at timestamptz;
alter table public.banners add column if not exists removed_at timestamptz;

create or replace function public.admin_catalog_remove(p_table text, p_id text)
returns text language plpgsql security definer set search_path to 'public' as $$
declare
  n int;
begin
  if p_table not in ('gifts', 'coin_packs', 'music_tracks', 'room_cover_templates', 'room_themes', 'banners') then
    raise exception 'not a catalogue table';
  end if;
  -- same people who may edit the table in the console
  if p_table in ('gifts', 'coin_packs', 'room_themes') then
    if not is_super_admin() then raise exception 'not allowed'; end if;
  elsif not is_admin() then
    raise exception 'not allowed';
  end if;
  begin
    execute format('delete from %I where id::text = $1', p_table) using p_id;
    get diagnostics n = row_count;
    if n = 0 then raise exception 'not found'; end if;
    return 'deleted';
  exception when foreign_key_violation then
    execute format('update %I set active = false, removed_at = now() where id::text = $1', p_table) using p_id;
    return 'hidden';
  end;
end $$;
revoke all on function public.admin_catalog_remove(text, text) from public, anon;
grant execute on function public.admin_catalog_remove(text, text) to authenticated;
