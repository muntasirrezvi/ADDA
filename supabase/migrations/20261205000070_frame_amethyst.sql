-- New painted frame from the art studio
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, currency)
values ('frame_amethyst', 'frame', 'Amethyst Masquerade', 2200000, 7200000, 0, 25, 'diamonds')
on conflict (id) do nothing;
