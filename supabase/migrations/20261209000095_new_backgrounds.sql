-- six new picture backgrounds from the art studio (two free)
insert into public.room_themes(id, name, price, active, sort) values
  ('moon_lake',     'Moon Lake',      0,        true, 17),
  ('cherry_garden', 'Cherry Garden',  0,        true, 18),
  ('ocean_reef',    'Ocean Reef',     6000000,  true, 19),
  ('desert_night',  'Desert Night',   8000000,  true, 20),
  ('neon_city',     'Neon City',      10000000, true, 21),
  ('royal_hall',    'Royal Hall',     12000000, true, 22)
on conflict (id) do nothing;
