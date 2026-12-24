-- Room settings page of the prototype: seats on stage 5, 9, 13, 17, 21 (host + 4, 8, 12, 16, 20 mics),
-- 17 and 21 for Adda Plus. Rooms that already have 5, 10 or 15 mics keep them.
-- Also a room level from all the gifts ever sent in the room, and its fans.

alter table public.rooms drop constraint if exists rooms_mics_check;
alter table public.rooms add constraint rooms_mics_check check (mics in (4, 5, 8, 10, 12, 15, 16, 20));

create or replace function public.room_set_mics(p_room bigint, p_mics int)
returns int language plpgsql security definer set search_path = public as $$
declare i int; own uuid; cur int;
begin
  select owner_id, mics into own, cur from rooms where id = p_room;
  if own is null or (own is distinct from auth.uid() and not is_admin()) then raise exception 'only the room owner can change the mic count'; end if;
  if p_mics not in (4, 5, 8, 10, 12, 15, 16, 20) then raise exception 'pick 5, 9, 13, 17 or 21 seats'; end if;
  if p_mics = 16 and p_mics is distinct from cur and not _is_plus(own) and not is_admin() then
    raise exception '17 seats are for Adda Plus members';
  end if;
  if p_mics = 20 then
    if not feature_on('big_room') then raise exception 'big rooms are not open yet'; end if;
    if not _is_plus(own) then raise exception '21 seats are for Adda Plus members'; end if;
  end if;
  for i in 1 .. p_mics loop
    insert into room_seats(room_id, seat) values (p_room, i) on conflict do nothing;
  end loop;
  update room_seats set user_id = null, locked = false where room_id = p_room and seat > p_mics and seat < 99;
  update rooms set mics = p_mics where id = p_room;
  return p_mics;
end $$;

create or replace function public.create_room_mics(p_name text, p_topic text, p_language text, p_mics int,
  p_cover_url text default null, p_cover_template text default 'lantern', p_theme text default 'majlis', p_password text default null)
returns public.rooms language plpgsql security definer set search_path = public as $$
declare r rooms;
begin
  if p_mics not in (4, 5, 8, 10, 12, 15, 16, 20) then raise exception 'pick 5, 9, 13, 17 or 21 seats'; end if;
  r := create_room(p_name, p_topic, p_language, case when p_mics <= 8 then 8 when p_mics <= 12 then 12 else 16 end, p_cover_url, p_cover_template, p_theme, p_password);
  perform room_set_mics(r.id, p_mics);
  select * into r from rooms where id = r.id;
  return r;
end $$;

-- room level: 1 + square root of (gift coins sent in the room / 100,000), at most 50
create or replace function public.room_info(p_room bigint)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'fans', (select count(*) from room_follows where room_id = p_room),
    'admins', (select count(*) from room_members where room_id = p_room and role = 'admin'),
    'blocked', (select count(*) from room_members where room_id = p_room and role = 'banned'),
    'level', least(50, 1 + floor(sqrt(coalesce((select sum(total) from gift_events where room_id = p_room), 0) / 100000.0))::int),
    'today', coalesce((select sum(total) from gift_events where room_id = p_room
                         and created_at >= (now() at time zone 'Asia/Dhaka')::date::timestamp at time zone 'Asia/Dhaka'), 0))
$$;
revoke all on function public.room_info(bigint) from public, anon;
grant execute on function public.room_info(bigint) to authenticated;
