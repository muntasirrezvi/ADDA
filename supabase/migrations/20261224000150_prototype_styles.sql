-- Bubbles, mic skins and room themes that the approved prototype lists, at its prices.
-- Styles the app had besides these stay as they are.
update public.style_items s set name = v.name, price_7 = v.p, price_30 = ceil(v.p * 3.5)
  from (values ('bubble_gold', 'Gold Bubble', 200000), ('bubble_love', 'Love Bubble', 150000),
               ('bubble_ocean', 'Crystal Bubble', 250000), ('bubble_neon', 'Galaxy Bubble', 300000),
               ('mic_crystal', 'Diamond Mic', 800000), ('mic_rose', 'Rose Gold Mic', 400000)) as v(id, name, p)
 where s.id = v.id;

insert into public.style_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency)
select v.id, 'mic', v.name, v.p, ceil(v.p * 3.5), 0, v.sort, true, 'coins'
  from (values ('mic_neon', 'Neon Mic', 300000::bigint, -2), ('mic_emerald', 'Emerald Mic', 500000::bigint, -1)) as v(id, name, p, sort)
on conflict (id) do update set name = excluded.name, price_7 = excluded.price_7, price_30 = excluded.price_30, active = true;

update public.room_themes t set name = v.name, price = v.p
  from (values ('royal_hall', 'Royal Stage', 500000), ('desert_night', 'Arabian Night', 600000),
               ('neon_city', 'Neon City', 400000), ('gold', 'Gold Lounge', 350000)) as v(id, name, p)
 where t.id::text = v.id;
