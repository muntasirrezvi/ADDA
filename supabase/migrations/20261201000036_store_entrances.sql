-- Room entrances you buy in the store: the more premium, the stronger the entrance.
alter table public.store_items drop constraint if exists store_items_kind_check;
alter table public.store_items add constraint store_items_kind_check check (kind in ('frame', 'crown', 'entrance'));

alter table public.profiles add column if not exists entrance_id text;
alter table public.profiles add column if not exists entrance_until timestamptz;

insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, currency) values
  ('ent_spark',  'entrance', 'Star Shine',     500000,  1600000,  0, 21, 'coins'),
  ('ent_silver', 'entrance', 'Silver Racer',   1500000, 5000000,  0, 22, 'coins'),
  ('ent_ruby',   'entrance', 'Ruby Storm',     2500000, 8000000,  0, 23, 'coins'),
  ('ent_black',  'entrance', 'Black Gold',     4000000, 13000000, 0, 24, 'coins'),
  ('ent_gold',   'entrance', 'Golden Legend',  3000000, 10000000, 0, 25, 'diamonds'),
  ('ent_royal',  'entrance', 'Royal Emperor',  5000000, 16000000, 3, 26, 'diamonds')
on conflict (id) do nothing;

create or replace function public.store_buy(p_item text, p_days int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); i store_items; price bigint; w wallets; until timestamptz; p profiles;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into i from store_items where id = p_item and active;
  if not found then raise exception 'item not found'; end if;
  if p_days not in (7, 30) then raise exception 'pick 7 or 30 days'; end if;
  select * into p from profiles where id = me;
  if i.min_vip > 0 and (p.vip_until is null or p.vip_until < now() or coalesce(p.vip_level, 0) < i.min_vip) then
    raise exception 'this item needs VIP %', i.min_vip;
  end if;
  price := case when p_days = 7 then i.price_7 else i.price_30 end;
  select * into w from wallets where user_id = me for update;
  if i.currency = 'diamonds' then
    if w.diamonds < price then raise exception 'not enough diamonds — this is a premium item'; end if;
    w := _wallet_add(me, 0, -price, 'store', p_item, jsonb_build_object('days', p_days, 'currency', 'diamonds'));
  else
    if w.coins < price then raise exception 'insufficient coins'; end if;
    w := _wallet_add(me, -price, 0, 'store', p_item, jsonb_build_object('days', p_days));
  end if;
  insert into user_items(user_id, item_id, expires_at) values (me, p_item, now() + make_interval(days => p_days))
  on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now()) + make_interval(days => p_days), bought_at = now()
  returning expires_at into until;
  if i.kind = 'frame' then update profiles set frame_id = p_item, frame_until = until where id = me;
  elsif i.kind = 'entrance' then update profiles set entrance_id = p_item, entrance_until = until where id = me;
  else update profiles set crown_id = p_item, crown_until = until where id = me; end if;
  return jsonb_build_object('coins', w.coins, 'diamonds', w.diamonds, 'expires_at', until);
end $$;

create or replace function public.store_equip(p_kind text, p_item text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); until timestamptz;
begin
  if p_kind not in ('frame', 'crown', 'entrance') then raise exception 'unknown kind'; end if;
  if p_item is not null then
    select u.expires_at into until from user_items u join store_items i on i.id = u.item_id
     where u.user_id = me and u.item_id = p_item and i.kind = p_kind and u.expires_at > now();
    if until is null then raise exception 'buy this item first'; end if;
  end if;
  if p_kind = 'frame' then update profiles set frame_id = p_item, frame_until = until where id = me;
  elsif p_kind = 'entrance' then update profiles set entrance_id = p_item, entrance_until = until where id = me;
  else update profiles set crown_id = p_item, crown_until = until where id = me; end if;
  return jsonb_build_object('ok', true, 'expires_at', until);
end $$;

create or replace function public.store_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'kind', i.kind, 'name', i.name, 'price_7', i.price_7, 'price_30', i.price_30,
               'min_vip', i.min_vip, 'currency', i.currency, 'expires_at', u.expires_at) order by i.kind, i.sort)
             from store_items i left join user_items u on u.item_id = i.id and u.user_id = auth.uid() where i.active), '[]'::jsonb),
    'frame', (select case when frame_until > now() then frame_id end from profiles where id = auth.uid()),
    'crown', (select case when crown_until > now() then crown_id end from profiles where id = auth.uid()),
    'entrance', (select case when entrance_until > now() then entrance_id end from profiles where id = auth.uid()),
    'vip', (select case when vip_until > now() then coalesce(vip_level, 0) else 0 end from profiles where id = auth.uid()),
    'diamonds', (select diamonds from wallets where user_id = auth.uid()))
$$;
