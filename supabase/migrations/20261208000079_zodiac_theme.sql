-- Zodiac Circle theme: 12 seats in a ring around a turning star-sign wheel (like the Yari zodiac rooms)
insert into public.room_themes(id, name, image_url, price, active, sort) values ('zodiac', 'Zodiac Circle', null, 20000000, true, 16)
on conflict (id) do nothing;
