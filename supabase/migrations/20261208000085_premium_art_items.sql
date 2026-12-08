-- New realistic premium items from the art studio: 3 frames (store, diamonds) and 5 exclusive gifts
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('frame_seraph',  'frame', 'Seraph Wings',     2500000, 8000000, 0, 26, true, 'diamonds'),
  ('frame_sakura',  'frame', 'Sakura Blossom',   2000000, 6500000, 0, 27, true, 'diamonds'),
  ('frame_serpent', 'frame', 'Emerald Serpent',  3000000, 9500000, 0, 28, true, 'diamonds')
on conflict (id) do nothing;
insert into public.gifts(id, name, price, tier, category, sort, active) values
  ('angel_wings',    'Angel Wings',    1500000, 'exclusive', 'gift', 2, true),
  ('pegasus',        'Pegasus',        2500000, 'exclusive', 'gift', 3, true),
  ('diamond_swan',   'Diamond Swan',   2000000, 'exclusive', 'gift', 4, true),
  ('peacock_throne', 'Peacock Throne', 3000000, 'exclusive', 'gift', 5, true),
  ('sakura_palace',  'Sakura Palace',  2800000, 'exclusive', 'gift', 6, true)
on conflict (id) do nothing;
-- the gift's name stays "Cheers"; only its picture changed (juice instead of beer)

-- try the two frames again with a round shape and nothing behind the ring
update public.art_jobs set status = 'queued', tries = 0, url = null, done_at = null, error = null, seed = 88, priority = 5,
  prompt = replace(prompt, 'Luxury mobile game avatar frame:', 'Luxury round mobile game avatar frame, only the ring and its decorations on plain pure black, no square background, no wallpaper, nothing in the corners:')
 where name in ('frame_peacock', 'frame_rosequeen');
