-- Rezvi's role frames and badges: Superintendent, BD and Moderator.
-- Each role gets its own frame automatically (worn at once) and loses it when the role is taken away;
-- a badge given by hand also goes back to the role's own badge when the role changes.
-- The frames can also be given by hand from the console, like the Official frame (never bought, never self-taken).
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('frame_superintendent', 'frame', 'Superintendent', 0, 0, 0, 100, false, 'coins'),
  ('frame_bd', 'frame', 'BD', 0, 0, 0, 101, false, 'coins'),
  ('frame_moderator', 'frame', 'Moderator', 0, 0, 0, 102, false, 'coins')
on conflict (id) do update set name = excluded.name, active = false;

-- the frame that goes with a role (null = none)
create or replace function public._role_frame(p_role text) returns text
language sql immutable as $$
  select case p_role when 'superintendent' then 'frame_superintendent' when 'bd' then 'frame_bd' when 'moderator' then 'frame_moderator' end
$$;

create or replace function public.admin_official_give(p_user uuid, p_item text default 'frame_official', p_days int default 3650, p_wear boolean default true)
returns jsonb language plpgsql security definer set search_path = public as $$
declare until timestamptz; who text;
begin
  if not is_admin() then raise exception 'only staff can give official frames'; end if;
  if not is_owner() and _rank(p_user) >= _rank(auth.uid()) then raise exception 'you can only give frames to people below your level'; end if;
  if p_item not in ('frame_official', 'frame_high_roller', 'frame_super_admin', 'frame_superintendent', 'frame_bd', 'frame_moderator') then raise exception 'not an official frame'; end if;
  if p_item = 'frame_super_admin' and not is_owner() then raise exception 'only the Super Admin can give the Super Admin frame'; end if;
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

create or replace function public.admin_official_remove(p_user uuid, p_item text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'only staff can remove official frames'; end if;
  if not is_owner() and _rank(p_user) >= _rank(auth.uid()) then raise exception 'you can only change people below your level'; end if;
  if p_item is not null and p_item not in ('frame_official', 'frame_high_roller', 'frame_super_admin', 'frame_superintendent', 'frame_bd', 'frame_moderator') then raise exception 'not an official frame'; end if;
  if (p_item = 'frame_super_admin' or p_item is null) and not is_owner()
     and exists (select 1 from user_items where user_id = p_user and item_id = 'frame_super_admin' and expires_at > now()) then
    if p_item = 'frame_super_admin' then raise exception 'only the Super Admin can remove the Super Admin frame'; end if;
  end if;
  update user_items set expires_at = now()
   where user_id = p_user and expires_at > now()
     and item_id in ('frame_official', 'frame_high_roller', 'frame_super_admin', 'frame_superintendent', 'frame_bd', 'frame_moderator')
     and (p_item is null or item_id = p_item)
     and (item_id <> 'frame_super_admin' or is_owner());
  update profiles set frame_id = null, frame_until = null
   where id = p_user and frame_id in ('frame_official', 'frame_high_roller', 'frame_super_admin', 'frame_superintendent', 'frame_bd', 'frame_moderator')
     and not exists (select 1 from user_items where user_id = p_user and item_id = frame_id and expires_at > now());
  update profiles set official = false
   where id = p_user and not exists (select 1 from user_items where user_id = p_user and item_id in ('frame_official', 'frame_super_admin') and expires_at > now());
  perform _audit('official_remove', p_user::text, jsonb_build_object('item', p_item));
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_officials()
returns jsonb language sql stable security definer set search_path = public as $$
  select case when not is_admin() then '[]'::jsonb else coalesce(jsonb_agg(x order by x->>'username'), '[]'::jsonb) end
    from (select jsonb_build_object('id', p.id, 'username', p.username, 'public_id', p.public_id, 'role', p.role, 'official', p.official,
                                    'wearing', case when p.frame_until > now() then p.frame_id end,
                                    'frames', (select jsonb_object_agg(u.item_id, u.expires_at) from user_items u
                                                where u.user_id = p.id and u.expires_at > now()
                                                  and u.item_id in ('frame_official', 'frame_high_roller', 'frame_super_admin', 'frame_superintendent', 'frame_bd', 'frame_moderator'))) x
            from profiles p
           where p.official or exists (select 1 from user_items u where u.user_id = p.id and u.expires_at > now()
                                        and u.item_id in ('frame_official', 'frame_high_roller', 'frame_super_admin', 'frame_superintendent', 'frame_bd', 'frame_moderator'))) t
$$;

create or replace function public.admin_set_role(p_user uuid, p_role user_role)
returns void language plpgsql security definer set search_path = public as $$
declare cur public.user_role; owner_ boolean; me int := _rank(auth.uid()); my_role text;
begin
  select role::text into my_role from profiles where id = auth.uid();
  select role, is_owner into cur, owner_ from profiles where id = p_user;
  if not found then raise exception 'user not found'; end if;
  if owner_ then raise exception 'the owner''s role cannot be changed'; end if;
  if p_user = auth.uid() then raise exception 'you cannot change your own role'; end if;
  if p_role = cur then return; end if;
  if cur = 'admin' or p_role = 'admin' then
    if not is_owner() then raise exception 'only the owner can make or remove admins'; end if;
  elsif my_role = 'bd' then
    -- BD brings new hosts: can turn a normal user into a host (salary still needs approval)
    if not (cur = 'user' and p_role = 'host') then raise exception 'a BD can only make a user a host'; end if;
  elsif me < 6 then
    raise exception 'only the owner, an admin or a superintendent can change roles';
  elsif _role_rank(cur::text) >= me or _role_rank(p_role::text) >= me then
    raise exception 'you can only give or change roles below your own level';
  end if;
  -- the role's badge and frame follow the role: a hand-given badge resets, the old role frame goes, the new one is put on
  update profiles set role = p_role, badge = null where id = p_user;
  if _role_frame(cur::text) is not null and _role_frame(cur::text) is distinct from _role_frame(p_role::text) then
    update user_items set expires_at = now() where user_id = p_user and item_id = _role_frame(cur::text) and expires_at > now();
    update profiles set frame_id = null, frame_until = null where id = p_user and frame_id = _role_frame(cur::text);
  end if;
  if _role_frame(p_role::text) is not null then
    insert into user_items(user_id, item_id, expires_at) values (p_user, _role_frame(p_role::text), now() + interval '3650 days')
    on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now() + interval '3650 days');
    perform _store_wear(p_user, 'frame', _role_frame(p_role::text), now() + interval '3650 days');
  end if;
  if p_role = 'agent' then insert into agent_stock(agent_id) values (p_user) on conflict do nothing; end if;
  if p_role = 'host' then insert into hosts(user_id) values (p_user) on conflict do nothing; end if;
  perform _audit('set_role', p_user::text, jsonb_build_object('role', p_role, 'was', cur));
  perform _notify(p_user, 'Your role: ' || case p_role::text when 'superintendent' then 'Superintendent' when 'bd' then 'BD' else initcap(p_role::text) end,
    case when p_role = 'user' then 'You are a normal member now.' else 'Your new badge and frame show on your profile.' end, jsonb_build_object('type', 'profile'));
end $$;

create or replace function public.admin_set_badge(p_user uuid, p_badge text)
returns void language plpgsql security definer set search_path = public as $$
declare b text := nullif(trim(coalesce(p_badge, '')), '');
begin
  if not is_super_admin() then raise exception 'only the owner or an admin can give badges'; end if;
  if b is not null and b not in ('official', 'manager', 'bd', 'moderator', 'agent', 'host', 'none') then raise exception 'unknown badge'; end if;
  if not exists (select 1 from profiles where id = p_user) then raise exception 'user not found'; end if;
  if not is_owner() and _rank(p_user) >= _rank(auth.uid()) then raise exception 'you can only give badges to people below your level'; end if;
  update profiles set badge = b where id = p_user;
  perform _audit('set_badge', p_user::text, jsonb_build_object('badge', b));
  if b is not null and b <> 'none' then
    perform _notify(p_user, 'New badge ✨', 'You got the ' || case b when 'official' then 'Official Admin' when 'manager' then 'Superintendent'
      when 'bd' then 'BD' when 'moderator' then 'Moderator' when 'agent' then 'Official Agent' else 'Verified Host' end
      || ' badge. It shows on your profile.', jsonb_build_object('type', 'profile'));
  end if;
end $$;
