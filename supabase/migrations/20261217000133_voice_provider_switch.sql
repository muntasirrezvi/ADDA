-- Voice server switch, set in the admin console (Settings → Voice server).
--   voice_provider       "agora" (default) or "livekit": the server every room and call uses.
--   voice_livekit_rooms  room IDs that use LiveKit even while the switch is on Agora (to test LiveKit in a
--                        few of our own rooms first). Example: [201, 305]
-- Agora stays the default, so nothing changes until an admin flips the switch.
insert into public.app_settings(key, value) values
  ('voice_provider', '"agora"'),
  ('voice_livekit_rooms', '[]')
on conflict (key) do nothing;

create or replace function public._voice_provider(p_kind text, p_id text)
returns text language plpgsql stable security definer set search_path = public as $$
declare v text; rooms jsonb;
begin
  select value #>> '{}' into v from app_settings where key = 'voice_provider';
  if v = 'livekit' then return 'livekit'; end if;
  if p_kind = 'room' then
    select value into rooms from app_settings where key = 'voice_livekit_rooms';
    if jsonb_typeof(rooms) = 'array' and (rooms @> jsonb_build_array(p_id)
        or (p_id ~ '^\d+$' and rooms @> jsonb_build_array(p_id::bigint))) then
      return 'livekit';
    end if;
  end if;
  return 'agora';
end $$;
revoke execute on function public._voice_provider(text, text) from public, anon, authenticated;

-- The app asks this now and then while in a room: when an admin flips the switch, everyone in the room
-- moves to the new voice server together (so nobody ends up on a different server than the others).
create or replace function public.voice_provider(p_kind text, p_id text)
returns text language sql stable security definer set search_path = public as $$
  select public._voice_provider(p_kind, p_id)
$$;
revoke execute on function public.voice_provider(text, text) from public, anon;
grant execute on function public.voice_provider(text, text) to authenticated;

-- Same checks as before; the answer now also says which voice server to use.
create or replace function public.agora_access(p_kind text, p_id text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me profiles; r rooms; c calls; mem text; seat_muted boolean; speaker boolean := false; ch text;
begin
  select * into me from profiles where id = auth.uid();
  if not found or me.deleted_at is not null or (me.banned_until is not null and me.banned_until > now()) then
    raise exception 'Account restricted' using errcode = 'P0403';
  end if;
  if p_kind = 'room' then
    select * into r from rooms where id = p_id::bigint;
    if not found or r.status <> 'open' then raise exception 'Room is not available' using errcode = 'P0404'; end if;
    select role into mem from room_members where room_id = r.id and user_id = me.id;
    if mem is null or mem = 'banned' then raise exception 'Join the room first' using errcode = 'P0403'; end if;
    select muted into seat_muted from room_seats where room_id = r.id and user_id = me.id limit 1;
    speaker := coalesce(seat_muted = false, false) or coalesce(r.super_mic_id = me.id and not coalesce(r.super_mic_muted, false), false);
    ch := 'room_' || r.id;
  elsif p_kind = 'call' then
    select * into c from calls where id::text = p_id;
    if not found or me.id not in (c.caller_id, c.callee_id) then raise exception 'Call not found' using errcode = 'P0404'; end if;
    if c.status not in ('ringing', 'active') then raise exception 'Call has ended' using errcode = 'P0410'; end if;
    speaker := true;
    ch := c.channel;
  else
    raise exception 'kind must be room or call' using errcode = 'P0400';
  end if;
  return jsonb_build_object('channel', ch, 'uid', me.public_id, 'speaker', speaker,
                            'provider', public._voice_provider(p_kind, p_id));
end $$;
revoke execute on function public.agora_access(text, text) from public, anon;
grant execute on function public.agora_access(text, text) to authenticated;
