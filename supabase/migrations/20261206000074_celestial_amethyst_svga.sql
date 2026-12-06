-- Free SVGA pack from Rezvi: Celestial Angel full-screen gift + Amethyst Crown animated frame
insert into public.gifts(id, name, price, tier, category, sort, active) values
  ('celestial_angel', 'Celestial Angel', 5000000, 'exclusive', 'gift', 1, true)
on conflict (id) do nothing;
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('pframe_amethyst_crown', 'frame', 'Amethyst Crown', 3000000, 9900000, 0, 1, true, 'diamonds')
on conflict (id) do nothing;
