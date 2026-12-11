-- 1) Frames and crowns are only worn when the person picks them.
--    Presents and rewards go to the backpack; frames that were put on automatically come off (still in the backpack).
-- 2) Lifetime earnings from gifts, for the live counter on mic seats.

create or replace function public.store_purchase(p_item text, p_days int, p_to uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); target uuid := coalesce(p_to, auth.uid());
  kind text; name text; p7 bigint; p30 bigint; vip int; cur text; style boolean := false;
  price bigint; w wallets; until timestamptz; t profiles; wearing boolean; buyer text;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if p_days not in (3, 7, 14, 15, 30) then raise exception 'pick 7, 14 or 30 days'; end if;
  select i.kind, i.name, i.price_7, i.price_30, i.min_vip, i.currency into kind, name, p7, p30, vip, cur from store_items i where i.id = p_item and i.active;
  if not found then
    select i.kind, i.name, i.price_7, i.price_30, i.min_vip, i.currency into kind, name, p7, p30, vip, cur from style_items i where i.id = p_item and i.active;
    if not found then raise exception 'item not found'; end if;
    style := true;
  end if;
  if p_to is not null then
    if p_to = me then raise exception 'pick someone else to send it to'; end if;
    if not active_user(p_to) then raise exception 'this person can''t receive presents right now'; end if;
    if exists (select 1 from blocks where (blocker_id = p_to and blocked_id = me) or (blocker_id = me and blocked_id = p_to)) then
      raise exception 'you can''t send presents to this person';
    end if;
  end if;
  select * into t from profiles where id = target;
  if vip > 0 and (t.vip_until is null or t.vip_until < now() or coalesce(t.vip_level, 0) < vip) then
    raise exception '%', case when p_to is null then format('this item needs VIP %s', vip) else format('this item needs VIP %s — they don''t have it', vip) end;
  end if;
  price := _store_price(p7, p30, p_days);
  select * into w from wallets where user_id = me for update;
  if cur = 'diamonds' then
    if w.diamonds < price then raise exception 'not enough diamonds — this is a premium item'; end if;
    w := _wallet_add(me, 0, -price, 'store', p_item, jsonb_build_object('days', p_days, 'currency', 'diamonds', 'to', p_to));
  else
    if w.coins < price then raise exception 'insufficient coins'; end if;
    w := _wallet_add(me, -price, 0, 'store', p_item, jsonb_build_object('days', p_days, 'to', p_to));
  end if;
  if style then
    insert into user_style_items(user_id, item_id, expires_at) values (target, p_item, now() + make_interval(days => p_days))
    on conflict (user_id, item_id) do update set expires_at = greatest(user_style_items.expires_at, now()) + make_interval(days => p_days), bought_at = now()
    returning expires_at into until;
  else
    insert into user_items(user_id, item_id, expires_at) values (target, p_item, now() + make_interval(days => p_days))
    on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now()) + make_interval(days => p_days), bought_at = now()
    returning expires_at into until;
  end if;
  -- your own purchase goes on at once; a present goes on if they wear nothing of that kind,
  -- except frames and crowns: those only go on when the person picks them (they wait in the backpack)
  wearing := case kind
    when 'frame' then t.frame_until > now() when 'crown' then t.crown_until > now() when 'entrance' then t.entrance_until > now()
    when 'mic' then t.mic_until > now() when 'bubble' then t.bubble_until > now() when 'float' then t.float_until > now() end;
  if p_to is null or (not coalesce(wearing, false) and kind not in ('frame', 'crown')) then
    perform _store_wear(target, kind, p_item, until);
  end if;
  if p_to is not null then
    select username into buyer from profiles where id = me;
    perform _notify(p_to, 'You got a present 🎁', format('%s sent you %s for %s days. Find it in the Store.', buyer, name, p_days)
                      || coalesce(' 💬 "' || nullif(left(current_setting('adda.note', true), 120), '') || '"', ''),
                    jsonb_build_object('type', 'store_gift', 'item', p_item, 'kind', kind, 'from', me));
  end if;
  return jsonb_build_object('coins', w.coins, 'diamonds', w.diamonds, 'expires_at', until, 'to', p_to);
end $$;

create or replace function public._give_item(p_user uuid, p_item text, p_days int)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare k text; until timestamptz; t profiles;
begin
  select kind into k from store_items where id = p_item;
  if k is null then return null; end if;
  insert into user_items(user_id, item_id, expires_at) values (p_user, p_item, now() + make_interval(days => p_days))
  on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now()) + make_interval(days => p_days)
  returning expires_at into until;
  select * into t from profiles where id = p_user;
  -- rewards never put a frame or crown on by themselves: they wait in the backpack until picked
  if k not in ('frame', 'crown') and not coalesce(case k when 'frame' then t.frame_until > now() when 'crown' then t.crown_until > now() when 'entrance' then t.entrance_until > now() end, false)
     or (case k when 'frame' then t.frame_id when 'crown' then t.crown_id when 'entrance' then t.entrance_id end) = p_item then
    perform _store_wear(p_user, k, p_item, until);
  end if;
  return until;
end $$;

-- take off frames / crowns the person never bought for themselves (they came as a present or reward)
update profiles p set frame_id = null, frame_until = null
 where p.frame_until > now()
   and not exists (select 1 from transactions t where t.user_id = p.id and t.kind = 'store' and t.ref = p.frame_id and (t.meta->>'to') is null);
update profiles p set crown_id = null, crown_until = null
 where p.crown_until > now()
   and not exists (select 1 from transactions t where t.user_id = p.id and t.kind = 'store' and t.ref = p.crown_id and (t.meta->>'to') is null);

create index if not exists transactions_gift_received_idx on public.transactions (user_id) include (diamonds) where kind = 'gift_received';

-- diamonds each person has earned from gifts, ever (and the diamond rate, so the app can add new gifts live)
create or replace function public.seat_earned(p_users uuid[])
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'rate', setting_num('diamond_rate', 0.5),
    'earned', coalesce((select jsonb_object_agg(user_id, d) from (
        select user_id, sum(diamonds)::bigint d from transactions
         where kind = 'gift_received' and user_id = any(p_users[1:60]) group by user_id) x), '{}'::jsonb))
$$;
grant execute on function public.seat_earned(uuid[]) to authenticated;

-- the frame that comes with SVIP (only worn when the person picks it)
create or replace function public._vip_frame(p_user uuid) returns text
language sql stable security definer set search_path = public as $$
  select case when vip_until > now() and coalesce(vip_level, 0) > 0 then
           case when vip_level >= 7 then 'pframe_imperial' when vip_level >= 5 then 'frame_diamond' when vip_level >= 3 then 'frame_royal' else 'frame_laurel' end
         end
    from profiles where id = p_user
$$;

create or replace function public.store_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'items', coalesce((select jsonb_agg(x order by x->>'kind', (x->>'sort')::int) from (
        select jsonb_build_object('id', i.id, 'kind', i.kind, 'name', i.name, 'price_7', i.price_7, 'price_30', i.price_30,
                 'min_vip', i.min_vip, 'currency', i.currency, 'sort', i.sort,
                 -- the VIP frame of your level is yours to wear while VIP is on
                 'expires_at', coalesce(u.expires_at, case when i.id = _vip_frame(auth.uid()) then (select vip_until from profiles where id = auth.uid()) end)) x
          from store_items i left join user_items u on u.item_id = i.id and u.user_id = auth.uid()
         where i.active or u.expires_at > now()
        union all
        select jsonb_build_object('id', i.id, 'kind', i.kind, 'name', i.name, 'price_7', i.price_7, 'price_30', i.price_30,
                 'min_vip', i.min_vip, 'currency', i.currency, 'expires_at', u.expires_at, 'sort', i.sort)
          from style_items i left join user_style_items u on u.item_id = i.id and u.user_id = auth.uid() where i.active) s), '[]'::jsonb),
    'frame', (select case when frame_until > now() then frame_id end from profiles where id = auth.uid()),
    'crown', (select case when crown_until > now() then crown_id end from profiles where id = auth.uid()),
    'entrance', (select case when entrance_until > now() then entrance_id end from profiles where id = auth.uid()),
    'mic', (select case when mic_until > now() then mic_id end from profiles where id = auth.uid()),
    'bubble', (select case when bubble_until > now() then bubble_id end from profiles where id = auth.uid()),
    'float', (select case when float_until > now() then float_id end from profiles where id = auth.uid()),
    'vip', (select case when vip_until > now() then coalesce(vip_level, 0) else 0 end from profiles where id = auth.uid()),
    'diamonds', (select diamonds from wallets where user_id = auth.uid()))
$$;

create or replace function public.store_equip(p_kind text, p_item text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); until timestamptz;
begin
  if p_kind not in ('frame', 'crown', 'entrance', 'mic', 'bubble', 'float') then raise exception 'unknown kind'; end if;
  if p_item is not null then
    if p_kind in ('mic', 'bubble', 'float') then
      select u.expires_at into until from user_style_items u join style_items i on i.id = u.item_id
       where u.user_id = me and u.item_id = p_item and i.kind = p_kind and u.expires_at > now();
    else
      select u.expires_at into until from user_items u join store_items i on i.id = u.item_id
       where u.user_id = me and u.item_id = p_item and i.kind = p_kind and u.expires_at > now();
    end if;
    if until is null and p_kind = 'frame' and p_item = _vip_frame(me) then
      select vip_until into until from profiles where id = me;
    end if;
    if until is null then raise exception 'buy this item first'; end if;
  end if;
  perform _store_wear(me, p_kind, p_item, until);
  return jsonb_build_object('ok', true, 'expires_at', until);
end $$;

-- admins get the Super Admin frame in their backpack, to wear when they want
insert into user_items(user_id, item_id, expires_at)
select id, 'frame_super_admin', now() + interval '3650 days' from profiles where role = 'admin'
on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, excluded.expires_at);
