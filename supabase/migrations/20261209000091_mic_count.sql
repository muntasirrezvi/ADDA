-- Mic count: 5, 8, 10, 12, 15 or 16 seats (old rooms keep 8/12/16). The owner can change it any time.
alter table public.rooms add column if not exists mics smallint check (mics in (5, 8, 10, 12, 15, 16));
grant select (mics) on public.rooms to authenticated;
update public.rooms set mics = seats where mics is null;

create or replace function public.room_set_mics(p_room bigint, p_mics int)
returns int language plpgsql security definer set search_path = public as $$
declare i int;
begin
  if not exists (select 1 from rooms where id = p_room and owner_id = auth.uid()) and not is_admin() then raise exception 'only the room owner can change the mic count'; end if;
  if p_mics not in (5, 8, 10, 12, 15, 16) then raise exception 'pick 5, 8, 10, 12, 15 or 16 mics'; end if;
  for i in 1 .. p_mics loop
    insert into room_seats(room_id, seat) values (p_room, i) on conflict do nothing;
  end loop;
  -- seats past the new count: people there step down (the rows stay, hidden)
  update room_seats set user_id = null, locked = false where room_id = p_room and seat > p_mics and seat < 99;
  update rooms set mics = p_mics where id = p_room;
  return p_mics;
end $$;
revoke all on function public.room_set_mics(bigint, int) from public, anon;
grant execute on function public.room_set_mics(bigint, int) to authenticated;

-- new rooms: any mic count
create or replace function public.create_room_mics(p_name text, p_topic text, p_language text, p_mics int,
  p_cover_url text default null, p_cover_template text default 'lantern', p_theme text default 'majlis', p_password text default null)
returns public.rooms language plpgsql security definer set search_path = public as $$
declare r rooms;
begin
  if p_mics not in (5, 8, 10, 12, 15, 16) then raise exception 'pick 5, 8, 10, 12, 15 or 16 mics'; end if;
  r := create_room(p_name, p_topic, p_language, case when p_mics <= 8 then 8 when p_mics <= 12 then 12 else 16 end, p_cover_url, p_cover_template, p_theme, p_password);
  perform room_set_mics(r.id, p_mics);
  select * into r from rooms where id = r.id;
  return r;
end $$;
revoke all on function public.create_room_mics(text, text, text, int, text, text, text, text) from public, anon;
grant execute on function public.create_room_mics(text, text, text, int, text, text, text, text) to authenticated;

-- seats past the mic count can't be taken
create or replace function public.take_seat(p_room bigint, p_seat int)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if not exists (select 1 from room_members where room_id = p_room and user_id = me and role <> 'banned') then raise exception 'join the room first'; end if;
  if p_seat = 99 then
    if not is_room_admin(p_room) then raise exception 'Super Mic is for room admins — ask the host to invite you'; end if;
    perform _super_mic_put(p_room, me);
    return;
  end if;
  if p_seat between 1 and 98 and p_seat > coalesce((select mics from rooms where id = p_room), 99) then raise exception 'seat is taken or locked'; end if;
  if p_seat = 0 and not exists (select 1 from rooms where id = p_room and owner_id = me) then raise exception 'host seat'; end if;
  if (select mic_mode from rooms where id = p_room) = 'apply' and not is_room_admin(p_room)
     and not exists (select 1 from room_seats where room_id = p_room and user_id = me)
     and not exists (select 1 from rooms where id = p_room and super_mic_id = me) then
    raise exception 'This room uses mic requests. Tap "Apply for mic" and wait for the host.';
  end if;
  update room_seats set user_id = null where room_id = p_room and user_id = me;
  update room_seats set user_id = me, muted = false where room_id = p_room and seat = p_seat and user_id is null and not locked;
  if not found then raise exception 'seat is taken or locked'; end if;
  perform _super_mic_clear(p_room, me, false);
end $$;
