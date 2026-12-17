-- Cupid Love: Rezvi's SVGA gift, bundled in the app exactly as given (4 s), 500,000 coins
insert into public.gifts(id, name, price, tier, category, sort, active) values
  ('cupid_love', 'Cupid Love', 500000, 'luxury', 'gift', 1, true)
on conflict (id) do nothing;
