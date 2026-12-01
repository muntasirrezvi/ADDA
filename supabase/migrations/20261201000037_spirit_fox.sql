-- Spirit Fox entrance (animal, rendered from the CC0/CC-BY Khronos "Fox" model)
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, currency) values
  ('ent_fox', 'entrance', 'Spirit Fox', 3000000, 9500000, 0, 23, 'coins')
on conflict (id) do nothing;
