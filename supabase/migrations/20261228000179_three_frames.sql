-- Three animated frames, priced like the Rich frame (4.99M for 7 days, 17.49M for 30).
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('frame_spring_bunnies', 'frame', 'Spring Bunnies', 4990000, 17490000, 0, -24, true, 'coins'),
  ('frame_sapphire_mosque', 'frame', 'Sapphire Mosque', 4990000, 17490000, 0, -23, true, 'coins'),
  ('frame_pink_moon', 'frame', 'Pink Moon Balloon', 4990000, 17490000, 0, -22, true, 'coins')
on conflict (id) do update set name = excluded.name, price_7 = excluded.price_7, price_30 = excluded.price_30,
  sort = excluded.sort, active = excluded.active;
