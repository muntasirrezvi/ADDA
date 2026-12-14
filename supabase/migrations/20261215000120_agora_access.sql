-- Who may join which voice channel, in one quick database call (the token function used to make 4).
-- Rooms: a seat (not muted) or the Super Mic = speaker, everyone else = listener.
-- Calls: only the two people on the call, while it rings or is active.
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
  return jsonb_build_object('channel', ch, 'uid', me.public_id, 'speaker', speaker);
end $$;
revoke execute on function public.agora_access(text, text) from public, anon;
grant execute on function public.agora_access(text, text) to authenticated;
