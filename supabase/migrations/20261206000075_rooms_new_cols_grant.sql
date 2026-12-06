-- the room refresh reads these newer columns; without the grant every refresh failed (42501)
grant select (chat_cleared_at, super_mic_id, super_mic_muted) on public.rooms to authenticated;
