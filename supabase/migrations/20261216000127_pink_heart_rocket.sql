-- Pink Heart Rocket: Rezvi's SVGA, bundled in the app exactly as given (8 s, with its own music)
insert into public.gifts(id, name, price, tier, category, sort, active) values
  ('pink_heart_rocket', 'Pink Heart Rocket', 3000000, 'exclusive', 'gift', 1, true)
on conflict (id) do nothing;
