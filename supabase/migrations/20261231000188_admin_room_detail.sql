-- Staff console: everything about one room, and the things staff can change in it.
create or replace function public._room_who(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', id, 'username', username, 'public_id', public_id, 'avatar_url', avatar_url, 'avatar_preset', avatar_preset)
    from profiles where id = p_user
$$;
revoke all on function public._room_who(uuid) from public, anon, authenticated;

create or replace function public.admin_room_detail(p_room bigint)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r rooms; day0 timestamptz := _game_day()::timestamp at time zone 'Asia/Dhaka';
begin
  if not is_admin() then raise exception 'staff only'; end if;
  select * into r from rooms where id = p_room;
  if r.id is null then raise exception 'Room not found'; end if;
  return jsonb_build_object(
    'room', (to_jsonb(r) - 'password_hash') || jsonb_build_object('has_password', r.password_hash is not null),
    'owner', _room_who(r.owner_id),
    'stats', jsonb_build_object(
      'followers', (select count(*) from room_follows where room_id = p_room),
      'members', (select count(*) from room_members where room_id = p_room and role <> 'banned'),
      'messages', (select count(*) from room_messages where room_id = p_room),
      'gift_coins_today', (select coalesce(sum(total), 0) from gift_events where room_id = p_room and created_at >= day0),
      'gift_coins_all', (select coalesce(sum(total), 0) from gift_events where room_id = p_room)),
    'rocket', (select jsonb_build_object('level', level, 'fuel', fuel, 'launched', launched, 'target', _rocket_target(level))
                 from room_rockets where room_id = p_room and day = _game_day()),
    'people', (select coalesce(jsonb_agg(_room_who(x.user_id)), '[]') from room_presence x
                where x.room_id = p_room and x.left_at is null and x.last_ping > now() - interval '90 seconds'),
    'seats', (select coalesce(jsonb_agg(jsonb_build_object('seat', s.seat, 'locked', s.locked, 'muted', s.muted or s.self_muted, 'user', _room_who(s.user_id)) order by s.seat), '[]')
                from room_seats s where s.room_id = p_room),
    'super_mic', _room_who(r.super_mic_id),
    'admins', (select coalesce(jsonb_agg(_room_who(user_id)), '[]') from room_members where room_id = p_room and role = 'admin' and user_id <> r.owner_id),
    'banned', (select coalesce(jsonb_agg(_room_who(user_id)), '[]') from room_members where room_id = p_room and role = 'banned'),
    'top_gifters', (select coalesce(jsonb_agg(jsonb_build_object('user', _room_who(sender_id), 'coins', c) order by c desc), '[]')
                      from (select sender_id, sum(total)::bigint c from gift_events where room_id = p_room group by 1 order by 2 desc limit 10) g),
    'gifts', (select coalesce(jsonb_agg(x order by x.id desc), '[]') from (
                select e.id, s.username as sender, t.username as receiver, coalesce(gi.name, e.gift_id::text) as gift, e.qty, e.total, e.created_at
                  from gift_events e left join profiles s on s.id = e.sender_id left join profiles t on t.id = e.receiver_id
                  left join gifts gi on gi.id = e.gift_id
                 where e.room_id = p_room order by e.id desc limit 30) x),
    'chat', (select coalesce(jsonb_agg(x order by x.id desc), '[]') from (
                select m.id, p.username, p.public_id, m.kind, m.body, m.media_url, m.created_at
                  from room_messages m join profiles p on p.id = m.user_id
                 where m.room_id = p_room and m.kind <> 'system' order by m.id desc limit 40) x));
end $$;

create or replace function public.admin_room_manage(p_room bigint, p_action text, p_args jsonb default '{}')
returns void language plpgsql security definer set search_path = public as $$
declare r rooms; u uuid; s int := (p_args->>'seat')::int;
begin
  if not is_admin() then raise exception 'staff only'; end if;
  select * into r from rooms where id = p_room for update;
  if r.id is null then raise exception 'Room not found'; end if;
  if p_args ? 'public_id' then
    select id into u from profiles where public_id = (p_args->>'public_id')::bigint;
    if u is null then raise exception 'No user with that ID'; end if;
  end if;

  if p_action = 'text' then
    update rooms set
      name = coalesce(nullif(trim(p_args->>'name'), ''), name),
      topic = coalesce(p_args->>'topic', topic),
      announcement = case when p_args ? 'announcement' then p_args->>'announcement' else announcement end,
      welcome = case when p_args ? 'welcome' then p_args->>'welcome' else welcome end
     where id = p_room;
  elsif p_action = 'remove_password' then
    update rooms set locked = false, password_hash = null where id = p_room;
  elsif p_action = 'remove_background' then
    update rooms set bg_url = null where id = p_room;
  elsif p_action = 'seat_remove' then
    if s = 99 then
      update rooms set super_mic_id = null where id = p_room;
    else
      update room_seats set user_id = null, muted = false, self_muted = false where room_id = p_room and seat = s;
    end if;
  elsif p_action = 'seat_lock' then
    update room_seats set locked = (p_args->>'on')::boolean where room_id = p_room and seat = s;
  elsif p_action = 'seat_mute' then
    update room_seats set muted = (p_args->>'on')::boolean where room_id = p_room and seat = s and user_id is not null;
  elsif p_action = 'admin' then
    if u is null then raise exception 'Give a user ID'; end if;
    perform set_room_admin(p_room, u, (p_args->>'on')::boolean);
  elsif p_action = 'ban' then
    if u is null then raise exception 'Give a user ID'; end if;
    if u = r.owner_id then raise exception 'The owner cannot be banned from their own room'; end if;
    if (p_args->>'on')::boolean then
      insert into room_members(room_id, user_id, role) values (p_room, u, 'banned')
        on conflict (room_id, user_id) do update set role = 'banned';
      update room_seats set user_id = null, muted = false, self_muted = false where room_id = p_room and user_id = u;
      update rooms set super_mic_id = null where id = p_room and super_mic_id = u;
      update room_presence set left_at = now() where room_id = p_room and user_id = u and left_at is null;
    else
      update room_members set role = 'member' where room_id = p_room and user_id = u and role = 'banned';
    end if;
  elsif p_action = 'delete_message' then
    delete from room_messages where room_id = p_room and id = (p_args->>'id')::bigint;
  elsif p_action = 'clear_chat' then
    delete from room_messages where room_id = p_room;
    update rooms set chat_cleared_at = now() where id = p_room;
  else
    raise exception 'Unknown action';
  end if;
  perform _audit('room_' || p_action, p_room::text, p_args);
end $$;

revoke all on function public.admin_room_detail(bigint), public.admin_room_manage(bigint, text, jsonb) from public, anon;
grant execute on function public.admin_room_detail(bigint), public.admin_room_manage(bigint, text, jsonb) to authenticated, service_role;
