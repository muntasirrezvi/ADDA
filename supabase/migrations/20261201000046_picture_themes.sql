-- 3D picture room themes with animation on top (castle fireworks, underwater palace, sky lounge)
insert into public.room_themes(id, name, price, sort) values
  ('castle_night', 'Castle Fireworks', 15000000, 13),
  ('sea_palace', 'Sea Palace', 15000000, 14),
  ('sky_lounge', 'Sky Lounge', 18000000, 15)
on conflict (id) do nothing;
