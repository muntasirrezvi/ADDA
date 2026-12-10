-- Golden Legend and Royal Emperor showed the same gold car in the store. Keep one: Royal Emperor stays,
-- Golden Legend leaves the store. People who already own it (or win it as a reward) still get its entrance.
update public.store_items set active = false where id = 'ent_gold';
