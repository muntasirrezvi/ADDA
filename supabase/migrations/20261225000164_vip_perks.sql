-- The five VIP perks of the prototype that the app did not have yet:
--   VIP 1 chat bubble, VIP 3 broadcast, VIP 5 room theme (Royal Stage), VIP 6 anti-kick, VIP 7 name color.
-- The levels live in app_settings.vip_perks so the console can change them.

insert into public.app_settings(key, value) values ('vip_perks',
  '{"bubble": 1, "broadcast": 3, "theme": 5, "anti_kick": 6, "name_color": 7, "themes": ["royal_hall"], "broadcast_daily": 3}')
on conflict (key) do nothing;

-- VIP level that counts right now (0 when VIP has run out)
create or replace function public._vip_now(p_user uuid) returns int
language sql stable security definer set search_path = public as $$
  select coalesce((select case when vip_until > now() then greatest(coalesce(vip_level, 1), 1) else 0 end from profiles where id = p_user), 0)
$$;
revoke all on function public._vip_now(uuid) from public, anon, authenticated;

create or replace function public._vip_perk(p_perk text) returns int
language sql stable set search_path = public as $$
  select coalesce((setting_json('vip_perks', '{}')->>p_perk)::int, 99)
$$;

-- ------------------------------------------------ VIP 6: anti-kick
create or replace function public.kick_from_room(p_room bigint, p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_room_admin(p_room) then raise exception 'room admins only'; end if;
  if exists (select 1 from rooms where id = p_room and owner_id = p_user) then raise exception 'cannot block the owner'; end if;
  if exists (select 1 from room_members where room_id = p_room and user_id = p_user and role = 'admin')
     and not exists (select 1 from rooms where id = p_room and owner_id = auth.uid()) and not is_admin() then
    raise exception 'only the owner can block a room admin';
  end if;
  -- app staff can still remove anyone who breaks the rules
  if not is_admin() and _vip_now(p_user) >= _vip_perk('anti_kick') then
    raise exception 'VIP % and above cannot be kicked out of a room', _vip_perk('anti_kick');
  end if;
  insert into room_members(room_id, user_id, role) values (p_room, p_user, 'banned')
    on conflict (room_id, user_id) do update set role = 'banned';
  update room_seats set user_id = null where room_id = p_room and user_id = p_user;
  update room_presence set left_at = now() where room_id = p_room and user_id = p_user and left_at is null;
end $$;

-- ------------------------------------------------ VIP 5: room theme
create or replace function public.room_set_theme(p_room bigint, p_theme text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); r rooms; t room_themes; vip_ok boolean;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into r from rooms where id = p_room;
  if not found or r.status <> 'open' then raise exception 'room not found'; end if;
  if not (_room_staff(p_room, me) or is_admin()) then raise exception 'only the host or a room admin can change the theme'; end if;
  select * into t from room_themes where id = p_theme and active;
  if not found then raise exception 'theme not found'; end if;
  vip_ok := setting_json('vip_perks', '{}')->'themes' ? p_theme
            and greatest(_vip_now(r.owner_id), _vip_now(me)) >= _vip_perk('theme');
  -- a paid theme must belong to the room owner or to whoever is changing it (or come with their VIP)
  if t.price > 0 and not is_admin() and not vip_ok
     and not exists (select 1 from user_themes where theme_id = p_theme and user_id in (r.owner_id, me)) then
    raise exception 'buy this theme first';
  end if;
  if r.theme = p_theme then return jsonb_build_object('theme', p_theme, 'image_url', t.image_url); end if;
  perform set_config('adda.theme_ok', p_theme, true);
  update rooms set theme = p_theme where id = p_room;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', format('changed the room theme to %s 🎨', t.name));
  return jsonb_build_object('theme', p_theme, 'image_url', t.image_url);
end $$;

-- ------------------------------------------------ VIP 3: broadcast to every live room
alter table public.room_messages drop constraint if exists room_messages_kind_check;
alter table public.room_messages add constraint room_messages_kind_check check (kind in ('text', 'voice', 'system', 'broadcast'));

create table if not exists public.vip_broadcasts (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  body text not null,
  rooms int not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists vip_broadcasts_user_idx on public.vip_broadcasts(user_id, created_at desc);
alter table public.vip_broadcasts enable row level security;

create or replace function public.vip_broadcast(p_body text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); body text := btrim(coalesce(p_body, '')); used int; cap int; n int := 0; rid bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if _vip_now(me) < _vip_perk('broadcast') then raise exception 'Broadcast is for VIP % and above', _vip_perk('broadcast'); end if;
  if exists (select 1 from profiles where id = me and muted_until > now()) then raise exception 'You are muted for now. You can write again later.'; end if;
  if char_length(body) < 2 or char_length(body) > 80 then raise exception 'Write 2 to 80 letters'; end if;
  cap := coalesce((setting_json('vip_perks', '{}')->>'broadcast_daily')::int, 3);
  perform pg_advisory_xact_lock(hashtext('vipbc:' || me::text));
  select count(*) into used from vip_broadcasts where user_id = me and created_at >= (now() at time zone 'Asia/Dhaka')::date::timestamp at time zone 'Asia/Dhaka';
  if used >= cap then raise exception 'You can broadcast % times a day', cap; end if;
  for rid in
    select r.id from rooms r
     where r.status = 'open' and exists (select 1 from room_presence p where p.room_id = r.id and p.left_at is null)
     order by r.id desc limit 300
  loop
    begin
      insert into room_messages(room_id, user_id, kind, body) values (rid, me, 'broadcast', body);
      n := n + 1;
    exception when others then
      if sqlerrm ilike '%link%' then raise; end if;
    end;
  end loop;
  insert into vip_broadcasts(user_id, body, rooms) values (me, body, n);
  return jsonb_build_object('rooms', n, 'left', cap - used - 1);
end $$;
revoke all on function public.vip_broadcast(text) from public, anon;
grant execute on function public.vip_broadcast(text) to authenticated;

-- a room owner who is VIP 5 or more may use the VIP themes without buying them
create or replace function public._vip_theme_ok(p_owner uuid, p_theme text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(setting_json('vip_perks', '{}')->'themes' ? p_theme, false) and _vip_now(p_owner) >= _vip_perk('theme')
$$;
revoke all on function public._vip_theme_ok(uuid, text) from public, anon, authenticated;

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
  if price > 0 and not is_admin() and not _vip_theme_ok(new.owner_id, new.theme)
     and not exists (select 1 from user_themes u where u.user_id = new.owner_id and u.theme_id = new.theme) then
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
     and not _vip_theme_ok(new.owner_id, new.theme)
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
