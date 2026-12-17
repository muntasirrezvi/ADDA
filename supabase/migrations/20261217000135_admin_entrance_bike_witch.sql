-- Rezvi's SVGAs, bundled exactly as given:
--  * Golden Bike room entrance (3,000,000 coins / 7 days)
--  * Love Witch gift (1,500,000 coins)
--  * Admin Entrance: not sold; every admin (and the super admin, who is an admin) gets it and wears it.
--    Becoming an admin gives it, stopping being one takes it away (and takes it off).
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('ent_golden_bike', 'entrance', 'Golden Bike', 3000000, 9500000, 0, 5, true, 'coins'),
  ('ent_admin', 'entrance', 'Admin Entrance', 0, 0, 0, 0, false, 'coins')
on conflict (id) do nothing;
insert into public.gifts(id, name, price, tier, category, sort, active) values
  ('love_witch', 'Love Witch', 1500000, 'luxury', 'gift', 1, true)
on conflict (id) do nothing;

create or replace function public._admin_entrance() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.role = 'admin' and (tg_op = 'INSERT' or old.role is distinct from 'admin') then
    insert into user_items(user_id, item_id, expires_at) values (new.id, 'ent_admin', '2099-01-01')
    on conflict (user_id, item_id) do update set expires_at = excluded.expires_at;
    perform _store_wear(new.id, 'entrance', 'ent_admin', '2099-01-01');
  elsif tg_op = 'UPDATE' and old.role = 'admin' and new.role is distinct from 'admin' then
    update user_items set expires_at = now() where user_id = new.id and item_id = 'ent_admin';
    if new.entrance_id = 'ent_admin' then
      update profiles set entrance_id = null, entrance_until = null where id = new.id;
    end if;
  end if;
  return null;
end $$;

create or replace trigger admin_entrance after update of role on public.profiles
  for each row execute function public._admin_entrance();

-- the admins there are now
insert into public.user_items(user_id, item_id, expires_at)
select id, 'ent_admin', '2099-01-01' from public.profiles where role = 'admin'
on conflict (user_id, item_id) do update set expires_at = excluded.expires_at;
update public.profiles set entrance_id = 'ent_admin', entrance_until = '2099-01-01' where role = 'admin';
