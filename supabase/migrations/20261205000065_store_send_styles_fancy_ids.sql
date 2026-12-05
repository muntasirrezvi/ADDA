-- Store, like Viya:
--  * buy for 7, 14 or 30 days (3 and 15 still work for older apps)
--  * "Send": buy an item for someone else as a present (they get it in their bag, and wear it if they wear nothing of that kind)
--  * new kinds: mic skin (around your seat on the mic), chat bubble (your messages in rooms), floating (a little
--    animation over your photo on your profile and in rooms) — drawn by the app, no files to download
--  * Unique ID: rent a pretty number (888, 6666, 7777777 …) shown instead of your ID, for 30 days

-- ------------------------------------------------------------------ new kinds of items
create table if not exists public.style_items (
  id text primary key,
  kind text not null check (kind in ('mic', 'bubble', 'float')),
  name text not null,
  price_7 bigint not null check (price_7 >= 0),
  price_30 bigint not null check (price_30 >= 0),
  min_vip int not null default 0,
  sort int not null default 0,
  currency text not null default 'coins' check (currency in ('coins', 'diamonds')),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.style_items enable row level security;
revoke all on public.style_items from anon, authenticated;
grant select on public.style_items to authenticated;
do $$ begin
  create policy style_items_read on public.style_items for select to authenticated using (active or public.is_admin());
exception when duplicate_object then null; end $$;

create table if not exists public.user_style_items (
  user_id uuid not null references public.profiles(id) on delete cascade,
  item_id text not null references public.style_items(id) on delete cascade,
  expires_at timestamptz not null,
  bought_at timestamptz not null default now(),
  primary key (user_id, item_id)
);
alter table public.user_style_items enable row level security;
revoke all on public.user_style_items from anon, authenticated;
grant select on public.user_style_items to authenticated;
do $$ begin
  create policy user_style_items_own on public.user_style_items for select to authenticated using (user_id = auth.uid() or public.is_admin());
exception when duplicate_object then null; end $$;

alter table public.profiles add column if not exists mic_id text;
alter table public.profiles add column if not exists mic_until timestamptz;
alter table public.profiles add column if not exists bubble_id text;
alter table public.profiles add column if not exists bubble_until timestamptz;
alter table public.profiles add column if not exists float_id text;
alter table public.profiles add column if not exists float_until timestamptz;
alter table public.profiles add column if not exists fancy_id bigint;
alter table public.profiles add column if not exists fancy_until timestamptz;

insert into public.style_items(id, kind, name, price_7, price_30, min_vip, sort, currency) values
  ('mic_phoenix',  'mic', 'Golden Phoenix', 1800000, 5800000, 0, 1, 'coins'),
  ('mic_crystal',  'mic', 'Ice Crystal',    1200000, 3900000, 0, 2, 'coins'),
  ('mic_rose',     'mic', 'Rose Garden',    1000000, 3200000, 0, 3, 'coins'),
  ('mic_galaxy',   'mic', 'Galaxy Ring',    2400000, 7600000, 0, 4, 'coins'),
  ('mic_royal',    'mic', 'Royal Throne',   2500000, 8000000, 2, 5, 'diamonds'),
  ('bubble_gold',  'bubble', 'Gold Luxe',    800000, 2600000, 0, 1, 'coins'),
  ('bubble_love',  'bubble', 'Sweet Love',   600000, 1900000, 0, 2, 'coins'),
  ('bubble_neon',  'bubble', 'Neon Night',   700000, 2200000, 0, 3, 'coins'),
  ('bubble_ocean', 'bubble', 'Ocean Wave',   600000, 1900000, 0, 4, 'coins'),
  ('bubble_king',  'bubble', 'King''s Scroll', 1500000, 4800000, 1, 5, 'diamonds'),
  ('float_hearts', 'float', 'Floating Hearts', 900000, 2900000, 0, 1, 'coins'),
  ('float_stars',  'float', 'Shooting Stars',  1100000, 3500000, 0, 2, 'coins'),
  ('float_petals', 'float', 'Rose Petals',     1000000, 3200000, 0, 3, 'coins'),
  ('float_bubbles','float', 'Bubbles',          700000, 2200000, 0, 4, 'coins'),
  ('float_crown',  'float', 'Golden Crowns',   2000000, 6500000, 1, 5, 'diamonds')
on conflict (id) do nothing;

-- ------------------------------------------------------------------ Unique IDs
create table if not exists public.fancy_ids (
  id bigint primary key check (id between 1 and 9999999999),
  tier text not null default 'special',
  price_30 bigint not null check (price_30 > 0),
  currency text not null default 'coins' check (currency in ('coins', 'diamonds')),
  owner_id uuid references public.profiles(id) on delete set null,
  expires_at timestamptz,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.fancy_ids enable row level security;
revoke all on public.fancy_ids from anon, authenticated;
grant select on public.fancy_ids to authenticated;
do $$ begin
  create policy fancy_ids_read on public.fancy_ids for select to authenticated using (true);
exception when duplicate_object then null; end $$;

-- the catalogue: numbers people can't get as a normal ID (normal IDs are 5+ digits and count up)
insert into public.fancy_ids(id, tier, price_30, currency)
select n, t, p, c from (
  select (d * 111)::bigint n, 'triple' t, 60000000::bigint p, 'coins' c from generate_series(1, 9) d
  union all select (d * 1111)::bigint, 'quad', 25000000, 'coins' from generate_series(1, 9) d
  union all select (d * 1111111)::bigint, 'seven', 40000000, 'coins' from generate_series(1, 9) d
  union all select x, 'special', 15000000, 'coins' from unnest(array[520, 1314, 1234, 2580, 5200, 1688, 8899, 9988, 1001, 2020, 2026, 786, 1971, 3636, 7860]::bigint[]) x
  union all select x, 'legend', 20000000, 'diamonds' from unnest(array[1, 7, 8, 9, 10, 99, 100]::bigint[]) x
) c
where not exists (select 1 from profiles where public_id = c.n)
on conflict (id) do nothing;

-- new accounts never get a number that is in the Unique ID shop
create or replace function public._public_id_free() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  while exists (select 1 from profiles where public_id = new.public_id) or exists (select 1 from fancy_ids where id = new.public_id) loop
    new.public_id := nextval(pg_get_serial_sequence('public.profiles', 'public_id'));
  end loop;
  return new;
end $$;

-- the ID people see: the rented Unique ID while it lasts, otherwise the normal one
create or replace function public.shown_id(p profiles)
returns bigint language sql stable as $$
  select case when p.fancy_until > now() and p.fancy_id is not null then p.fancy_id else p.public_id end
$$;

create or replace function public.find_user(p_public bigint)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', id, 'username', username, 'public_id', public_id, 'avatar_url', avatar_url,
                            'avatar_preset', avatar_preset, 'wealth_level', wealth_level, 'role', role, 'verified', verified,
                            'fancy_id', case when fancy_until > now() then fancy_id end)
    from profiles
   where deleted_at is null
     and (public_id = p_public or (fancy_id = p_public and fancy_until > now()))
   order by (fancy_id = p_public and fancy_until > now()) desc nulls last
   limit 1
$$;

create or replace function public.fancy_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'ids', coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'tier', f.tier, 'price_30', f.price_30, 'currency', f.currency,
              'taken', f.owner_id is not null and f.expires_at > now() and f.owner_id <> auth.uid(),
              'mine', f.owner_id = auth.uid() and f.expires_at > now(), 'expires_at', case when f.owner_id = auth.uid() then f.expires_at end)
            order by case f.tier when 'legend' then 0 when 'triple' then 1 when 'seven' then 2 when 'quad' then 3 else 4 end, f.id)
       from fancy_ids f where f.active), '[]'::jsonb),
    'mine', (select case when fancy_until > now() then fancy_id end from profiles where id = auth.uid()),
    'public_id', (select public_id from profiles where id = auth.uid()))
$$;

create or replace function public.fancy_buy(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); f fancy_ids; w wallets; until timestamptz;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into f from fancy_ids where id = p_id and active for update;
  if not found then raise exception 'this ID is not for sale'; end if;
  if f.owner_id is not null and f.owner_id <> me and f.expires_at > now() then raise exception 'someone else has this ID right now'; end if;
  if exists (select 1 from profiles where public_id = p_id and id <> me) then raise exception 'this ID is taken'; end if;
  select * into w from wallets where user_id = me for update;
  if f.currency = 'diamonds' then
    if w.diamonds < f.price_30 then raise exception 'not enough diamonds'; end if;
    w := _wallet_add(me, 0, -f.price_30, 'store', 'fancy_id', jsonb_build_object('fancy_id', p_id, 'days', 30, 'currency', 'diamonds'));
  else
    if w.coins < f.price_30 then raise exception 'insufficient coins'; end if;
    w := _wallet_add(me, -f.price_30, 0, 'store', 'fancy_id', jsonb_build_object('fancy_id', p_id, 'days', 30));
  end if;
  -- renting a second number ends the first one
  update fancy_ids set owner_id = null, expires_at = null where owner_id = me and id <> p_id;
  until := greatest(case when f.owner_id = me then f.expires_at end, now()) + interval '30 days';
  update fancy_ids set owner_id = me, expires_at = until where id = p_id;
  update profiles set fancy_id = p_id, fancy_until = until where id = me;
  return jsonb_build_object('coins', w.coins, 'diamonds', w.diamonds, 'fancy_id', p_id, 'expires_at', until);
end $$;

-- ------------------------------------------------------------------ catalogue, buy, send, wear
create or replace function public.store_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'items', coalesce((select jsonb_agg(x order by x->>'kind', (x->>'sort')::int) from (
        select jsonb_build_object('id', i.id, 'kind', i.kind, 'name', i.name, 'price_7', i.price_7, 'price_30', i.price_30,
                 'min_vip', i.min_vip, 'currency', i.currency, 'expires_at', u.expires_at, 'sort', i.sort) x
          from store_items i left join user_items u on u.item_id = i.id and u.user_id = auth.uid() where i.active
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

-- price for a number of days: 7 = the weekly price, 14 = a little under two weeks, 30 = the monthly price
create or replace function public._store_price(p7 bigint, p30 bigint, days int)
returns bigint language sql immutable as $$
  select case days when 3 then ceil(p7 * 0.5) when 7 then p7 when 14 then ceil(p7 * 1.9) when 15 then ceil(p7 * 2) else p30 end::bigint
$$;

-- puts an item on someone (frame/crown/entrance/mic/bubble/float)
create or replace function public._store_wear(p_user uuid, p_kind text, p_item text, p_until timestamptz)
returns void language plpgsql security definer set search_path = public as $$
begin
  case p_kind
    when 'frame' then update profiles set frame_id = p_item, frame_until = p_until where id = p_user;
    when 'crown' then update profiles set crown_id = p_item, crown_until = p_until where id = p_user;
    when 'entrance' then update profiles set entrance_id = p_item, entrance_until = p_until where id = p_user;
    when 'mic' then update profiles set mic_id = p_item, mic_until = p_until where id = p_user;
    when 'bubble' then update profiles set bubble_id = p_item, bubble_until = p_until where id = p_user;
    when 'float' then update profiles set float_id = p_item, float_until = p_until where id = p_user;
    else raise exception 'unknown kind';
  end case;
end $$;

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
  -- your own purchase goes on at once; a present goes on if they wear nothing of that kind
  wearing := case kind
    when 'frame' then t.frame_until > now() when 'crown' then t.crown_until > now() when 'entrance' then t.entrance_until > now()
    when 'mic' then t.mic_until > now() when 'bubble' then t.bubble_until > now() when 'float' then t.float_until > now() end;
  if p_to is null or not coalesce(wearing, false) then
    perform _store_wear(target, kind, p_item, until);
  end if;
  if p_to is not null then
    select username into buyer from profiles where id = me;
    perform _notify(p_to, 'You got a present 🎁', format('%s sent you %s for %s days. Find it in the Store.', buyer, name, p_days),
                    jsonb_build_object('type', 'store_gift', 'item', p_item, 'kind', kind, 'from', me));
  end if;
  return jsonb_build_object('coins', w.coins, 'diamonds', w.diamonds, 'expires_at', until, 'to', p_to);
end $$;

-- older apps
create or replace function public.store_buy(p_item text, p_days int)
returns jsonb language sql security definer set search_path = public as $$
  select store_purchase(p_item, p_days, null)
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
    if until is null then raise exception 'buy this item first'; end if;
  end if;
  perform _store_wear(me, p_kind, p_item, until);
  return jsonb_build_object('ok', true, 'expires_at', until);
end $$;

revoke all on function public._store_wear(uuid, text, text, timestamptz), public._store_price(bigint, bigint, int) from public, anon, authenticated;
revoke all on function public.store_purchase(text, int, uuid), public.fancy_list(), public.fancy_buy(bigint) from public, anon;
grant execute on function public.store_purchase(text, int, uuid), public.fancy_list(), public.fancy_buy(bigint) to authenticated;
