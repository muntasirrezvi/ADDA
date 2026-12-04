-- Super Mic becomes an extra seat next to the host (the room keeps all its 8 / 12 / 16 normal seats).
-- The app calls it seat 99; it is kept on the room row (room_seats only holds seats 0-16).

alter table public.rooms add column if not exists super_mic_id uuid references public.profiles(id) on delete set null;
alter table public.rooms add column if not exists super_mic_muted boolean not null default false;

create or replace function public._super_mic_clear(p_room bigint, p_user uuid, p_say boolean default true)
returns void language plpgsql security definer set search_path = public as $$
begin
  update rooms set super_mic_id = null, super_mic_muted = false where id = p_room and super_mic_id = p_user;
  if found and p_say then
    insert into room_messages(room_id, user_id, kind, body) values (p_room, p_user, 'system', 'left the Super Mic');
  end if;
end $$;

create or replace function public._super_mic_put(p_room bigint, p_user uuid)
returns int language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from rooms where id = p_room and owner_id = p_user) then raise exception 'the host stays on the host seat'; end if;
  if exists (select 1 from rooms where id = p_room and super_mic_id = p_user) then return 99; end if;
  update rooms set super_mic_id = p_user, super_mic_muted = false where id = p_room and super_mic_id is null;
  if not found then raise exception 'Super Mic is taken'; end if;
  update room_seats set user_id = null where room_id = p_room and user_id = p_user;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, p_user, 'system', 'is on the Super Mic 🎤');
  return 99;
end $$;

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

create or replace function public.leave_seat(p_room bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  update room_seats set user_id = null where room_id = p_room and user_id = auth.uid() and seat <> 0;
  perform _super_mic_clear(p_room, auth.uid());
end $$;

create or replace function public.leave_room(p_room bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  update room_seats set user_id = null where room_id = p_room and user_id = auth.uid() and seat <> 0;
  perform _super_mic_clear(p_room, auth.uid(), false);
  update room_presence set left_at = now() where room_id = p_room and user_id = auth.uid() and left_at is null;
  update rooms set listeners = _room_count(p_room) where id = p_room;
  update mic_requests set status = 'cancelled', answered_at = now()
   where room_id = p_room and user_id = auth.uid() and status = 'pending';
end $$;

create or replace function public.host_seat_action(p_room bigint, p_seat int, p_action text)
returns void language plpgsql security definer set search_path = public as $$
declare who uuid;
begin
  if not is_room_admin(p_room) then raise exception 'room admins only'; end if;
  if p_seat = 0 then raise exception 'not allowed on the host seat'; end if;
  if p_seat = 99 then
    select super_mic_id into who from rooms where id = p_room;
    if p_action in ('remove', 'lock') and who is not null then perform _super_mic_clear(p_room, who);
    elsif p_action in ('mute', 'unmute') then
      update rooms set super_mic_muted = (p_action = 'mute') where id = p_room;
      insert into room_messages(room_id, user_id, kind, body) values (p_room, who, 'system', case when p_action = 'mute' then 'was muted on the Super Mic' else 'was unmuted on the Super Mic' end);
    end if;
    return;
  end if;
  update room_seats set
    locked = case p_action when 'lock' then true when 'unlock' then false else locked end,
    user_id = case when p_action in ('lock','remove') then null else user_id end,
    muted = case p_action when 'mute' then true when 'unmute' then false else muted end
  where room_id = p_room and seat = p_seat;
end $$;

create or replace function public._put_on_mic(p_room bigint, p_user uuid, p_want int default null)
returns int language plpgsql security definer set search_path = public as $$
declare s int;
begin
  if p_want = 99 then return _super_mic_put(p_room, p_user); end if;
  if exists (select 1 from room_seats where room_id = p_room and user_id = p_user) then
    return (select seat from room_seats where room_id = p_room and user_id = p_user);
  end if;
  if exists (select 1 from rooms where id = p_room and super_mic_id = p_user) then return 99; end if;
  s := _free_seat(p_room, p_want);
  if s is null then raise exception 'No free seat on the mic right now'; end if;
  update room_seats set user_id = p_user, muted = false where room_id = p_room and seat = s and user_id is null;
  if not found then raise exception 'No free seat on the mic right now'; end if;
  return s;
end $$;

create or replace function public.mic_invite(p_room bigint, p_user uuid, p_seat int default null)
returns bigint language plpgsql security definer set search_path = public as $$
declare rid bigint; host text; rname text;
begin
  if not is_room_admin(p_room) then raise exception 'room admins only'; end if;
  if exists (select 1 from room_seats where room_id = p_room and user_id = p_user) then raise exception 'They are already on the mic'; end if;
  if exists (select 1 from room_members where room_id = p_room and user_id = p_user and role = 'banned') then raise exception 'They are blocked from this room'; end if;
  if exists (select 1 from rooms where id = p_room and super_mic_id = p_user) then raise exception 'They are already on the mic'; end if;
  if p_seat = 99 then
    if exists (select 1 from rooms where id = p_room and super_mic_id is not null) then raise exception 'Super Mic is taken'; end if;
  elsif _free_seat(p_room, p_seat) is null then raise exception 'No free seat on the mic right now'; end if;
  update mic_requests set status = 'cancelled', answered_at = now()
   where room_id = p_room and user_id = p_user and kind = 'invite' and status = 'pending';
  insert into mic_requests(room_id, user_id, kind, seat, by_user) values (p_room, p_user, 'invite', p_seat, auth.uid()) returning id into rid;
  select username into host from profiles where id = auth.uid();
  select name into rname from rooms where id = p_room;
  perform _notify(p_user, 'Mic invitation', host || ' invited you to speak in ' || rname,
    jsonb_build_object('type', 'mic_invite', 'room', p_room, 'request', rid));
  return rid;
end $$;

create or replace function public.mic_invite_answer(p_req bigint, p_accept boolean)
returns int language plpgsql security definer set search_path = public as $$
declare q mic_requests; s int;
begin
  select * into q from mic_requests where id = p_req for update;
  if not found or q.kind <> 'invite' or q.user_id <> auth.uid() then raise exception 'invitation not found'; end if;
  if q.status <> 'pending' then raise exception 'This invitation has expired'; end if;
  if q.created_at < now() - interval '10 minutes' then
    update mic_requests set status = 'cancelled', answered_at = now() where id = p_req;
    raise exception 'This invitation has expired';
  end if;
  if p_accept then
    if not exists (select 1 from room_members where room_id = q.room_id and user_id = q.user_id and role <> 'banned') then raise exception 'join the room first'; end if;
    s := _put_on_mic(q.room_id, q.user_id, q.seat);
    update mic_requests set status = 'accepted', answered_at = now(), seat = s where id = p_req;
    update mic_requests set status = 'cancelled', answered_at = now()
     where room_id = q.room_id and user_id = q.user_id and kind = 'apply' and status = 'pending';
    insert into room_messages(room_id, user_id, kind, body) values (q.room_id, q.user_id, 'system', 'accepted the invite and is on ' || case when s = 99 then 'the Super Mic' else 'mic No.' || s end || ' 🎙️');
    return s;
  end if;
  update mic_requests set status = 'declined', answered_at = now() where id = p_req;
  return null;
end $$;

-- blocked or kicked: off the Super Mic too
create or replace function public._super_mic_on_ban() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.role = 'banned' then perform _super_mic_clear(new.room_id, new.user_id); end if;
  return new;
end $$;
do $$ begin
  create trigger super_mic_on_ban after insert or update of role on public.room_members for each row execute function public._super_mic_on_ban();
exception when duplicate_object then null; end $$;

revoke all on function public._super_mic_clear(bigint, uuid, boolean), public._super_mic_put(bigint, uuid), public._super_mic_on_ban() from public, anon, authenticated;
