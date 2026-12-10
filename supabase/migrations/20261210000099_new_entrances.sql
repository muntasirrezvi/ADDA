-- Entrance collection: Yellow Ferrari, Super Bike, City Car, Golden Dragon (premium 3D) and the Special VIP carriage
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('ent_city_car',       'entrance', 'City Car',             1200000, 4000000,  0, 31, true, 'coins'),
  ('ent_super_bike',     'entrance', 'Super Bike',           2500000, 8000000,  0, 32, true, 'coins'),
  ('ent_yellow_ferrari', 'entrance', 'Yellow Ferrari',       4000000, 13000000, 0, 33, true, 'coins'),
  ('ent_premium_3d',     'entrance', 'Golden Dragon 3D',     5000000, 16000000, 0, 34, true, 'diamonds'),
  ('ent_special_vip',    'entrance', 'Special VIP Carriage', 6000000, 19000000, 1, 35, true, 'diamonds')
on conflict (id) do nothing;
