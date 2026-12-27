-- The voice service can be switched between Agora and LiveKit from the console (Super Admin only).
insert into public.app_settings(key, value) values ('voice_provider', '"agora"') on conflict (key) do nothing;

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
    'provider', coalesce((select value #>> '{}' from app_settings where key = 'voice_provider'), 'agora'));
end $$;
revoke execute on function public.agora_access(text, text) from public, anon;
grant execute on function public.agora_access(text, text) to authenticated;

create or replace function public.admin_set_setting(p_key text, p_value jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_super_admin() then raise exception 'super admins only'; end if;
  if p_key like 'feature\_%' and not is_owner() then raise exception 'only the Super Admin can change features'; end if;
  if p_key = 'voice_provider' then
    if not is_owner() then raise exception 'only the Super Admin can change the voice server'; end if;
    if p_value #>> '{}' not in ('agora', 'livekit') then raise exception 'unknown voice server'; end if;
  end if;
  insert into app_settings(key, value, updated_at) values (p_key, p_value, now())
    on conflict (key) do update set value = excluded.value, updated_at = now();
  perform _audit('setting', p_key, jsonb_build_object('value', p_value));
end $$;
