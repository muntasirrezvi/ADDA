-- 1. Room theme from inside the room: the owner, room admins and app admins can change it; everyone in the room
--    gets it at once (a system message makes every phone reload the room).
-- 2. Reels can also be a photo post or a text post (media_type, bg).
-- 3. Entrances: Star Shine becomes the Cheetah Rush, Spirit Fox becomes the Black Panther (realistic models);
--    new Helicopter, Fighter Jet, Luxury Yacht and Falcon Rocket entrances.

-- ---------------------------------------------------------------- 1. room theme
-- the theme guards let a change through when room_set_theme has checked it already
create or replace function public._room_theme_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare price bigint;
begin
  if tg_op = 'UPDATE' and new.theme is not distinct from old.theme then return new; end if;
  select t.price into price from room_themes t where t.id = new.theme;
  if price is null then
    if tg_op = 'UPDATE' then new.theme := old.theme; else new.theme := 'majlis'; end if;
    return new;
  end if;
  if new.theme = nullif(current_setting('adda.theme_ok', true), '') then return new; end if;
  if price > 0 and not is_admin() and not exists (select 1 from user_themes u where u.user_id = new.owner_id and u.theme_id = new.theme) then
    raise exception 'buy this theme first';
  end if;
  return new;
end $$;

create or replace function public.check_room_style() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if is_admin() then return new; end if;
  if new.theme is distinct from coalesce(old.theme, '') and new.theme is distinct from nullif(current_setting('adda.theme_ok', true), '')
     and exists (select 1 from room_themes where id = new.theme and price > 0)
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

create or replace function public.room_set_theme(p_room bigint, p_theme text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); r rooms; t room_themes;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into r from rooms where id = p_room;
  if not found or r.status <> 'open' then raise exception 'room not found'; end if;
  if not (_room_staff(p_room, me) or is_admin()) then raise exception 'only the host or a room admin can change the theme'; end if;
  select * into t from room_themes where id = p_theme and active;
  if not found then raise exception 'theme not found'; end if;
  -- a paid theme must belong to the room owner or to whoever is changing it
  if t.price > 0 and not is_admin()
     and not exists (select 1 from user_themes where theme_id = p_theme and user_id in (r.owner_id, me)) then
    raise exception 'buy this theme first';
  end if;
  if r.theme = p_theme then return jsonb_build_object('theme', p_theme, 'image_url', t.image_url); end if;
  perform set_config('adda.theme_ok', p_theme, true);
  update rooms set theme = p_theme where id = p_room;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', format('changed the room theme to %s 🎨', t.name));
  return jsonb_build_object('theme', p_theme, 'image_url', t.image_url);
end $$;
revoke all on function public.room_set_theme(bigint, text) from public, anon;
grant execute on function public.room_set_theme(bigint, text) to authenticated;

-- ---------------------------------------------------------------- 2. photo and text posts
alter table public.reels add column if not exists media_type text not null default 'video';
alter table public.reels add column if not exists bg text;
do $$ begin
  alter table public.reels add constraint reels_media_type_check check (media_type in ('video', 'image', 'text'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.reels add constraint reels_text_post_check check (media_type <> 'text' or length(btrim(caption)) between 1 and 300);
exception when duplicate_object then null; end $$;
-- a text post has no file; photos and videos must be in the poster's own folder (as before)
alter policy reels_add on public.reels with check (
  user_id = auth.uid() and active_user(auth.uid()) and status = 'active' and views = 0 and likes = 0 and comments = 0 and coins_earned = 0
  and ((media_type = 'text' and video_url = '')
       or (media_type in ('video', 'image') and video_url ~ ('/storage/v1/object/public/reels/' || auth.uid()::text || '/'))));

-- ---------------------------------------------------------------- 3. entrances
update public.store_items set name = 'Cheetah Rush' where id = 'ent_spark';
update public.store_items set name = 'Black Panther' where id = 'ent_fox';
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, currency) values
  ('ent_heli',   'entrance', 'Sky Hawk Helicopter', 4500000, 14500000, 0, 27, 'coins'),
  ('ent_jet',    'entrance', 'Fighter Jet',         6000000, 19000000, 0, 28, 'coins'),
  ('ent_yacht',  'entrance', 'Luxury Yacht',        4000000, 13000000, 0, 29, 'diamonds'),
  ('ent_rocket', 'entrance', 'Falcon Rocket',       6000000, 19500000, 2, 30, 'diamonds')
on conflict (id) do nothing;
