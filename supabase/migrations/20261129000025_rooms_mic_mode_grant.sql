-- the app reads rooms.mic_mode; rooms has column-level read grants
grant select (mic_mode) on public.rooms to authenticated;
