-- Tiger King entrance (Rezvi's tiger animation, with a roar)
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('ent_tiger', 'entrance', 'Tiger King', 3500000, 11000000, 0, 24, true, 'diamonds')
on conflict (id) do nothing;
