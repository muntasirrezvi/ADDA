-- Official frames & badges: given only by the Super Admin or a moderator, never bought, never self-taken.
--   frame_official     Official frame (animated)          — Super Admin, superintendent or moderator can give
--   frame_high_roller  High Roller frame (animated)       — same
--   frame_super_admin  Super Admin frame (animated)       — only the Super Admin (admin role) can give
-- A person marked official gets the animated "Official Admin" badge before their name; admins get "Super Admin".
-- Plus a new legendary gift: Golden Royal Horse Carriage (10M coins).

alter table public.profiles add column if not exists official boolean not null default false;

insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('frame_official', 'frame', 'Official', 0, 0, 0, 97, false, 'coins'),
  ('frame_high_roller', 'frame', 'High Roller', 0, 0, 0, 98, false, 'coins'),
  ('frame_super_admin', 'frame', 'Super Admin', 0, 0, 0, 99, false, 'coins')
on conflict (id) do update set name = excluded.name, active = false;

insert into public.gifts(id, name, price, tier, category, sort, active) values
  ('royal_carriage', 'Golden Royal Horse Carriage', 10000000, 'exclusive', 'gift', 11, true)
on conflict (id) do update set name = excluded.name, price = excluded.price, active = true;

-- give an official frame (and the Official badge) to someone picked by staff
create or replace function public.admin_official_give(p_user uuid, p_item text default 'frame_official', p_days int default 3650, p_wear boolean default true)
returns jsonb language plpgsql security definer set search_path = public as $$
declare until timestamptz; who text;
begin
  if not is_admin() then raise exception 'only the Super Admin or a moderator can give official frames'; end if;
  if p_item not in ('frame_official', 'frame_high_roller', 'frame_super_admin') then raise exception 'not an official frame'; end if;
  if p_item = 'frame_super_admin' and not is_super_admin() then raise exception 'only the Super Admin can give the Super Admin frame'; end if;
  if p_days is null or p_days < 1 or p_days > 3650 then raise exception 'pick 1 to 3650 days'; end if;
  if not exists (select 1 from profiles where id = p_user) then raise exception 'user not found'; end if;
  insert into user_items(user_id, item_id, expires_at) values (p_user, p_item, now() + make_interval(days => p_days))
  on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now()) + make_interval(days => p_days)
  returning expires_at into until;
  if p_item in ('frame_official', 'frame_super_admin') then update profiles set official = true where id = p_user; end if;
  if p_wear then perform _store_wear(p_user, 'frame', p_item, until); end if;
  select username into who from profiles where id = auth.uid();
  perform _notify(p_user, 'You are now Official ✨', format('%s gave you the %s frame. Find it in Store → Frames.',
                  coalesce(who, 'Adda'), (select name from store_items where id = p_item)),
                  jsonb_build_object('type', 'store_gift', 'item', p_item, 'kind', 'frame'));
  perform _audit('official_give', p_user::text, jsonb_build_object('item', p_item, 'days', p_days, 'until', until));
  return jsonb_build_object('ok', true, 'expires_at', until);
end $$;

-- take an official frame back (and the badge, when no official frame is left)
create or replace function public.admin_official_remove(p_user uuid, p_item text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'only the Super Admin or a moderator can remove official frames'; end if;
  if p_item is not null and p_item not in ('frame_official', 'frame_high_roller', 'frame_super_admin') then raise exception 'not an official frame'; end if;
  if (p_item = 'frame_super_admin' or p_item is null) and not is_super_admin()
     and exists (select 1 from user_items where user_id = p_user and item_id = 'frame_super_admin' and expires_at > now()) then
    if p_item = 'frame_super_admin' then raise exception 'only the Super Admin can remove the Super Admin frame'; end if;
  end if;
  update user_items set expires_at = now()
   where user_id = p_user and expires_at > now()
     and item_id in ('frame_official', 'frame_high_roller', 'frame_super_admin')
     and (p_item is null or item_id = p_item)
     and (item_id <> 'frame_super_admin' or is_super_admin());
  update profiles set frame_id = null, frame_until = null
   where id = p_user and frame_id in ('frame_official', 'frame_high_roller', 'frame_super_admin')
     and not exists (select 1 from user_items where user_id = p_user and item_id = frame_id and expires_at > now());
  update profiles set official = false
   where id = p_user and not exists (select 1 from user_items where user_id = p_user and item_id in ('frame_official', 'frame_super_admin') and expires_at > now());
  perform _audit('official_remove', p_user::text, jsonb_build_object('item', p_item));
  return jsonb_build_object('ok', true);
end $$;

-- who is official now (for the admin console)
create or replace function public.admin_officials()
returns jsonb language sql stable security definer set search_path = public as $$
  select case when not is_admin() then '[]'::jsonb else coalesce(jsonb_agg(x order by x->>'username'), '[]'::jsonb) end
    from (select jsonb_build_object('id', p.id, 'username', p.username, 'public_id', p.public_id, 'role', p.role, 'official', p.official,
                                    'wearing', case when p.frame_until > now() then p.frame_id end,
                                    'frames', (select jsonb_object_agg(u.item_id, u.expires_at) from user_items u
                                                where u.user_id = p.id and u.expires_at > now()
                                                  and u.item_id in ('frame_official', 'frame_high_roller', 'frame_super_admin'))) x
            from profiles p
           where p.official or exists (select 1 from user_items u where u.user_id = p.id and u.expires_at > now()
                                        and u.item_id in ('frame_official', 'frame_high_roller', 'frame_super_admin'))) t
$$;

grant execute on function public.admin_official_give(uuid, text, int, boolean) to authenticated;
grant execute on function public.admin_official_remove(uuid, text) to authenticated;
grant execute on function public.admin_officials() to authenticated;

-- admins keep the Super Admin frame and badge
update profiles set official = true where role = 'admin';
