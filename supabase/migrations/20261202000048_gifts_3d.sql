-- Live 3D gifts (flutter_3d_controller test). Models: Quaternius, CC0.
insert into public.gifts(id, name, price, tier, category, sort, active) values
  ('dolphin3d', 'Dolphin 3D', 3000000, 'exclusive', 'gift', 8, true),
  ('whale3d', 'Sky Whale 3D', 8000000, 'exclusive', 'gift', 9, true),
  ('horse3d', 'White Horse 3D', 20000000, 'exclusive', 'gift', 10, true),
  ('trex3d', 'T-Rex 3D', 30000000, 'exclusive', 'gift', 11, true)
on conflict (id) do nothing;
