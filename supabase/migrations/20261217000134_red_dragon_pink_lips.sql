-- Rezvi's SVGAs, bundled exactly as given: Fiery Red Dragon room entrance (2,000,000 coins / 7 days),
-- Sky Eagle room entrance (5,000,000 coins / 7 days) and Glossy Pink Lips gift (100,000 coins)
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('ent_red_dragon', 'entrance', 'Fiery Red Dragon', 2000000, 6500000, 0, 5, true, 'coins'),
  ('ent_sky_eagle', 'entrance', 'Sky Eagle', 5000000, 16000000, 0, 6, true, 'coins')
on conflict (id) do nothing;
insert into public.gifts(id, name, price, tier, category, sort, active) values
  ('pink_lips', 'Glossy Pink Lips', 100000, 'classic', 'gift', 1, true)
on conflict (id) do nothing;
