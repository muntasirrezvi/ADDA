-- Store: avatar frames and crowns bought with coins for 7 or 30 days, plus four new premium room themes.

create table if not exists public.store_items (
  id text primary key,
  kind text not null check (kind in ('frame', 'crown')),
  name text not null,
  price_7 bigint not null check (price_7 >= 0),
  price_30 bigint not null check (price_30 >= 0),
  min_vip int not null default 0,
  sort int not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.store_items enable row level security;
do $$ begin
  create policy store_items_read on public.store_items for select to authenticated using (active or public.is_admin());
exception when duplicate_object then null; end $$;
do $$ begin
  create policy store_items_admin on public.store_items for all to authenticated using (public.is_superintendent()) with check (public.is_superintendent());
exception when duplicate_object then null; end $$;
grant select, insert, update on public.store_items to authenticated;

create table if not exists public.user_items (
  user_id uuid not null references public.profiles(id) on delete cascade,
  item_id text not null references public.store_items(id) on delete cascade,
  expires_at timestamptz not null,
  bought_at timestamptz not null default now(),
  primary key (user_id, item_id)
);
alter table public.user_items enable row level security;
do $$ begin
  create policy user_items_read on public.user_items for select to authenticated using (user_id = auth.uid() or public.is_admin());
exception when duplicate_object then null; end $$;
revoke all on public.user_items from anon, authenticated;
grant select on public.user_items to authenticated;

alter table public.profiles add column if not exists frame_id text;
alter table public.profiles add column if not exists frame_until timestamptz;
alter table public.profiles add column if not exists crown_id text;
alter table public.profiles add column if not exists crown_until timestamptz;

insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort) values
  ('frame_royal',   'frame', 'Royal Jewels',   300000,  1000000, 0, 1),
  ('frame_laurel',  'frame', 'Emerald Laurel', 400000,  1300000, 0, 2),
  ('frame_rose',    'frame', 'Rose Garden',    500000,  1600000, 0, 3),
  ('frame_ice',     'frame', 'Frozen Crystal', 600000,  2000000, 0, 4),
  ('frame_fire',    'frame', 'Phoenix Fire',   800000,  2600000, 0, 5),
  ('frame_galaxy',  'frame', 'Galaxy',         900000,  3000000, 0, 6),
  ('frame_angel',   'frame', 'Angel Halo',     1200000, 4000000, 1, 7),
  ('frame_diamond', 'frame', 'Diamond Glory',  2000000, 6500000, 2, 8),
  ('crown_gold',    'crown', 'Golden Crown',   1000000, 3200000, 0, 11),
  ('crown_rose',    'crown', 'Rose Crown',     1200000, 3800000, 0, 12),
  ('crown_emerald', 'crown', 'Emerald Crown',  1500000, 4800000, 0, 13),
  ('crown_silver',  'crown', 'Diamond Crown',  2500000, 8000000, 1, 14),
  ('crown_onyx',    'crown', 'Black Onyx Crown', 3000000, 9500000, 2, 15),
  ('crown_imperial','crown', 'Imperial Crown', 5000000, 16000000, 3, 16)
on conflict (id) do nothing;

-- new premium room themes (animated in the app)
insert into public.room_themes(id, name, price, sort) values
  ('love', 'Love Hearts', 10000000, 9), ('aurora', 'Aurora', 12000000, 10), ('neon', 'Neon Night', 12000000, 11), ('diamond', 'Diamond Hall', 20000000, 12)
on conflict (id) do nothing;

create or replace function public.store_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'kind', i.kind, 'name', i.name, 'price_7', i.price_7, 'price_30', i.price_30,
               'min_vip', i.min_vip, 'expires_at', u.expires_at) order by i.kind, i.sort)
             from store_items i left join user_items u on u.item_id = i.id and u.user_id = auth.uid() where i.active), '[]'::jsonb),
    'frame', (select case when frame_until > now() then frame_id end from profiles where id = auth.uid()),
    'crown', (select case when crown_until > now() then crown_id end from profiles where id = auth.uid()),
    'vip', (select case when vip_until > now() then coalesce(vip_level, 0) else 0 end from profiles where id = auth.uid()))
$$;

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
  if w.coins < price then raise exception 'insufficient coins'; end if;
  w := _wallet_add(me, -price, 0, 'store', p_item, jsonb_build_object('days', p_days));
  insert into user_items(user_id, item_id, expires_at) values (me, p_item, now() + make_interval(days => p_days))
  on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now()) + make_interval(days => p_days), bought_at = now()
  returning expires_at into until;
  -- wear it straight away
  if i.kind = 'frame' then update profiles set frame_id = p_item, frame_until = until where id = me;
  else update profiles set crown_id = p_item, crown_until = until where id = me; end if;
  return jsonb_build_object('coins', w.coins, 'expires_at', until);
end $$;

-- wear an owned item, or take it off (p_item null)
create or replace function public.store_equip(p_kind text, p_item text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); until timestamptz;
begin
  if p_kind not in ('frame', 'crown') then raise exception 'unknown kind'; end if;
  if p_item is not null then
    select u.expires_at into until from user_items u join store_items i on i.id = u.item_id
     where u.user_id = me and u.item_id = p_item and i.kind = p_kind and u.expires_at > now();
    if until is null then raise exception 'buy this item first'; end if;
  end if;
  if p_kind = 'frame' then update profiles set frame_id = p_item, frame_until = until where id = me;
  else update profiles set crown_id = p_item, crown_until = until where id = me; end if;
  return jsonb_build_object('ok', true, 'expires_at', until);
end $$;

revoke all on function public.store_list(), public.store_buy(text, int), public.store_equip(text, text) from public, anon;
grant execute on function public.store_list(), public.store_buy(text, int), public.store_equip(text, text) to authenticated;
