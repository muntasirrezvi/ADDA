-- premium diamond frames whose AI art arrived in art batch 4
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('frame_peacock',   'frame', 'Peacock Royale', 3000000, 9500000, 0, 28, true, 'diamonds'),
  ('frame_rosequeen', 'frame', 'Rose Queen',     2500000, 8000000, 0, 29, true, 'diamonds')
on conflict (id) do nothing;
