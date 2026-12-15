-- Crowns are removed from the app: no longer sold, nobody shows one.
update public.store_items set active = false where kind = 'crown';
update public.profiles set crown_id = null, crown_until = null where crown_id is not null;
