-- First SVGA gift (our own art, made with media/svga/make_demo.py)
insert into public.gifts(id, name, price, tier, category, sort, active) values
  ('crown_shower', 'Crown Shower', 5000000, 'exclusive', 'gift', 7, true)
on conflict (id) do nothing;
