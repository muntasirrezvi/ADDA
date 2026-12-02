-- SVGA Store free pack (svgastore.com): 2 gifts, 1 entrance, 1 animated VIP frame
insert into public.gifts(id, name, price, tier, category, sort, active) values
  ('crystal_rose', 'Crystal Rose', 1000000, 'exclusive', 'gift', 5, true),
  ('heart_balloons', 'Love Balloons', 2000000, 'exclusive', 'gift', 6, true)
on conflict (id) do nothing;
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('ent_flame_car', 'entrance', 'Flame Supercar', 2000000, 6500000, 0, 4, true, 'coins'),
  ('pframe_gold_flame', 'frame', 'Gold Flame VIP', 1500000, 5000000, 1, 0, true, 'coins')
on conflict (id) do nothing;
