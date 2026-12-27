-- From Rezvi: the white swan entrance (4,000,000 coins for 7 days) and the gifts Star Postman (80,000) and Star & Moon Box (79,000).
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('ent_white_swan', 'entrance', 'Moonlight Swans', 4000000, 14000000, 0, 3, true, 'coins')
on conflict (id) do update set name = excluded.name, price_7 = excluded.price_7, price_30 = excluded.price_30, active = true;
insert into public.gifts(id, name, price, tier, category, sort, active) values
  ('star_postman', 'Star Postman', 80000, 'classic', 'gift', 102, true),
  ('star_moon_box', 'Star & Moon Box', 79000, 'classic', 'gift', 102, true)
on conflict (id) do update set name = excluded.name, price = excluded.price, active = true;
