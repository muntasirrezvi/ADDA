-- Dec 18 2026
--  1. Unique IDs are now bought once and kept forever. Each number can be sold only one time.
--  2. Mystery boxes (Bronze / Silver / Gold): a gift whose contents are a surprise.
--  3. Ban appeals.
--  4. Maintenance mode: message and expected return time.
--  5. Support tickets.
--  6. Google / Facebook sign-in: new accounts finish their profile (username, country, phone).

-- =================================================================== 1. Unique IDs: buy once, keep forever
alter table public.fancy_ids add column if not exists price bigint;
alter table public.fancy_ids add column if not exists sold_at timestamptz;

-- "forever" is a far-away date, so every place that already reads fancy_until keeps working
create or replace function public._forever() returns timestamptz language sql immutable as $$ select timestamptz '2999-12-31 00:00:00+00' $$;

-- prices (500,000 coins = $1). One person can buy each number one time, so the short ones cost more.
update public.fancy_ids set
  currency = 'coins',
  price = case
    when tier = 'legend' and id < 10 then 300000000        -- 1, 7, 8, 9           ≈ $600
    when tier = 'legend' then 150000000                    -- 10, 99, 100          ≈ $300
    when tier = 'triple' then 100000000                    -- 111 … 999            ≈ $200
    when tier = 'quad' then 50000000                       -- 1111 … 9999          ≈ $100
    when tier = 'seven' then 20000000                      -- 1111111 … 9999999    ≈ $40
    when tier = 'special' and id < 1000 then 60000000      -- 520, 786             ≈ $120
    else 25000000                                          -- 1234, 2026, 1314 …   ≈ $50
  end
where price is null;

-- new numbers: 6 same digits, and a few easy-to-remember ones
insert into public.fancy_ids(id, tier, price_30, price, currency)
select n, t, p, p, 'coins' from (
  select (d * 111111)::bigint n, 'six' t, 30000000::bigint p from generate_series(1, 9) d
  union all select x, 'special', 30000000 from unnest(array[123456, 654321, 112233, 786786, 520520]::bigint[]) x
) c
where not exists (select 1 from profiles where public_id = c.n)
on conflict (id) do nothing;
update public.fancy_ids set price = price_30 where price is null;
alter table public.fancy_ids alter column price set not null;
do $$ begin alter table public.fancy_ids add constraint fancy_ids_price_pos check (price > 0); exception when duplicate_object then null; end $$;

-- the shop list. status: free / sold / rented (old 30-day rentals until they end) / mine
create or replace function public.fancy_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'ids', coalesce((select jsonb_agg(jsonb_build_object(
              'id', f.id, 'tier', f.tier, 'price', f.price, 'currency', f.currency,
              'status', case
                 when f.owner_id = auth.uid() and f.expires_at > now() then 'mine'
                 when f.owner_id is not null and f.expires_at >= _forever() then 'sold'
                 when f.owner_id is not null and f.expires_at > now() then 'rented'
                 when exists (select 1 from profiles p where p.public_id = f.id) then 'sold'
                 else 'free' end,
              'forever', f.expires_at >= _forever(),
              'expires_at', case when f.owner_id = auth.uid() and f.expires_at < _forever() then f.expires_at end,
              'owner', case when f.owner_id is not null and f.expires_at >= _forever() then (select username from profiles where id = f.owner_id) end)
            order by case f.tier when 'legend' then 0 when 'triple' then 1 when 'quad' then 2 when 'six' then 3 when 'seven' then 4 else 5 end, f.id)
       from fancy_ids f where f.active or f.owner_id = auth.uid()), '[]'::jsonb),
    'using', (select case when fancy_until > now() then fancy_id end from profiles where id = auth.uid()),
    'public_id', (select public_id from profiles where id = auth.uid()))
$$;

create or replace function public.fancy_buy(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); f fancy_ids; w wallets;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into f from fancy_ids where id = p_id and active for update;
  if not found then raise exception 'this ID is not for sale'; end if;
  if f.owner_id = me and f.expires_at >= _forever() then raise exception 'this ID is already yours'; end if;
  if f.owner_id is not null and f.owner_id <> me and f.expires_at >= _forever() then raise exception 'this ID is already sold'; end if;
  if f.owner_id is not null and f.owner_id <> me and f.expires_at > now() then raise exception 'someone else is using this ID right now'; end if;
  if exists (select 1 from profiles where public_id = p_id and id <> me) then raise exception 'this ID is already sold'; end if;
  select * into w from wallets where user_id = me for update;
  if f.currency = 'diamonds' then
    if w.diamonds < f.price then raise exception 'not enough diamonds'; end if;
    w := _wallet_add(me, 0, -f.price, 'store', 'fancy_id', jsonb_build_object('fancy_id', p_id, 'forever', true, 'currency', 'diamonds'));
  else
    if w.coins < f.price then raise exception 'insufficient coins'; end if;
    w := _wallet_add(me, -f.price, 0, 'store', 'fancy_id', jsonb_build_object('fancy_id', p_id, 'forever', true));
  end if;
  update fancy_ids set owner_id = me, expires_at = _forever(), sold_at = now() where id = p_id;
  update profiles set fancy_id = p_id, fancy_until = _forever() where id = me;
  perform _audit('fancy_buy', p_id::text, jsonb_build_object('price', f.price, 'currency', f.currency));
  return jsonb_build_object('coins', w.coins, 'diamonds', w.diamonds, 'fancy_id', p_id, 'expires_at', _forever());
end $$;

-- choose which of my IDs people see (null = my normal ID)
create or replace function public.fancy_use(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); f fancy_ids;
begin
  if me is null then raise exception 'sign in first'; end if;
  if p_id is null then
    update profiles set fancy_id = null, fancy_until = null where id = me;
    return jsonb_build_object('using', null);
  end if;
  select * into f from fancy_ids where id = p_id and owner_id = me and expires_at > now();
  if not found then raise exception 'this ID is not yours'; end if;
  update profiles set fancy_id = p_id, fancy_until = f.expires_at where id = me;
  return jsonb_build_object('using', p_id);
end $$;

-- admin: every number, who bought it, add / change / hide
create or replace function public.admin_fancy_list()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not is_super_admin() then raise exception 'admins only'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'tier', f.tier, 'price', f.price, 'currency', f.currency, 'active', f.active,
            'sold_at', f.sold_at, 'forever', f.expires_at >= _forever(), 'expires_at', f.expires_at,
            'owner', case when f.owner_id is not null and f.expires_at > now() then (select jsonb_build_object('id', p.id, 'username', p.username, 'public_id', p.public_id) from profiles p where p.id = f.owner_id) end)
          order by f.sold_at desc nulls last, f.id) from fancy_ids f), '[]'::jsonb);
end $$;

create or replace function public.admin_fancy_save(p_id bigint, p_tier text, p_price bigint, p_currency text, p_active boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_super_admin() then raise exception 'admins only'; end if;
  if p_id is null or p_id < 1 or p_id > 9999999999 then raise exception 'pick an ID from 1 to 9999999999'; end if;
  if coalesce(p_price, 0) <= 0 then raise exception 'set a price'; end if;
  if p_currency not in ('coins', 'diamonds') then raise exception 'currency must be coins or diamonds'; end if;
  if p_tier not in ('legend', 'triple', 'quad', 'six', 'seven', 'special') then raise exception 'unknown group'; end if;
  if not exists (select 1 from fancy_ids where id = p_id) and exists (select 1 from profiles where public_id = p_id) then
    raise exception 'ID % already belongs to someone', p_id;
  end if;
  insert into fancy_ids(id, tier, price_30, price, currency, active) values (p_id, p_tier, p_price, p_price, p_currency, coalesce(p_active, true))
  on conflict (id) do update set tier = excluded.tier, price = excluded.price, price_30 = excluded.price, currency = excluded.currency, active = excluded.active;
  perform _audit('fancy_save', p_id::text, jsonb_build_object('tier', p_tier, 'price', p_price, 'currency', p_currency, 'active', p_active));
end $$;

create or replace function public.admin_fancy_remove(p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_super_admin() then raise exception 'admins only'; end if;
  if exists (select 1 from fancy_ids where id = p_id and owner_id is not null and expires_at > now()) then
    raise exception 'this ID is owned by someone and cannot be removed';
  end if;
  delete from fancy_ids where id = p_id;
  perform _audit('fancy_remove', p_id::text, '{}');
end $$;

-- =================================================================== 2. Mystery boxes
create table if not exists public.mystery_boxes (
  id text primary key,
  name text not null check (char_length(name) between 2 and 30),
  price bigint not null check (price > 0),
  color text not null default 'gold',
  pool jsonb not null default '[]',        -- [{"gift": "castle", "w": 5}, …]  w = how likely
  active boolean not null default true,
  sort int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.mystery_boxes enable row level security;
revoke all on public.mystery_boxes from anon, authenticated;
grant select on public.mystery_boxes to authenticated;
do $$ begin
  create policy mystery_read on public.mystery_boxes for select to authenticated using (active or is_super_admin());
exception when duplicate_object then null; end $$;

-- gifts that can be inside a box: normal gifts only (no lucky, VIP, CP or friend gifts)
create or replace function public._mystery_items(p_pool jsonb)
returns table(gift text, name text, price bigint, w numeric)
language sql stable security definer set search_path = public as $$
  select g.id, g.name, g.price, (x->>'w')::numeric
  from jsonb_array_elements(coalesce(p_pool, '[]')) x
  join gifts g on g.id = x->>'gift'
  where g.active and g.removed_at is null and g.category = 'gift'
    and (g.starts_at is null or g.starts_at <= now()) and (g.ends_at is null or g.ends_at > now())
    and coalesce((x->>'w')::numeric, 0) > 0
$$;

-- boxes with every gift inside and its chance, so people know the odds before they pay
create or replace function public.mystery_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'price', b.price, 'color', b.color,
      'items', (select coalesce(jsonb_agg(jsonb_build_object('gift', i.gift, 'name', i.name, 'price', i.price,
                  'chance', round(i.w / nullif(i.tot, 0) * 100, 2)) order by i.price desc), '[]'::jsonb)
                from (select m.*, sum(m.w) over () tot from _mystery_items(b.pool) m) i))
    order by b.sort, b.price), '[]'::jsonb)
  from mystery_boxes b
  where b.active and exists (select 1 from _mystery_items(b.pool))
$$;

-- send a mystery box: the sender pays the box price, a random gift from the box goes to the receivers.
-- receivers earn diamonds for the gift that came out (bigger or smaller than the box price).
create or replace function public.send_mystery(p_room bigint, p_receivers uuid[], p_box text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); b mystery_boxes; g gifts; n int := coalesce(array_length(p_receivers, 1), 0);
  total bigint; per bigint; r uuid; w wallets; rate numeric := setting_num('diamond_rate', 0.5);
  old_lv int; new_lv int; sender_name text; roll numeric; acc numeric := 0; tot_w numeric; pick text; it record;
  paid_before bigint; paid_used bigint; share numeric; dia bigint; elig bigint; ev bigint;
begin
  if me is null then raise exception 'not signed in'; end if;
  if not active_user(me) then raise exception 'account restricted'; end if;
  select * into b from mystery_boxes where id = p_box and active;
  if not found then raise exception 'this box is not available'; end if;
  if n < 1 or n > 17 then raise exception 'invalid receivers'; end if;
  if me = any(p_receivers) then raise exception 'you cannot gift yourself'; end if;
  if (select count(distinct x2) from unnest(p_receivers) x2) <> n then raise exception 'invalid receivers'; end if;
  select sum(i.w) into tot_w from _mystery_items(b.pool) i;
  if coalesce(tot_w, 0) <= 0 then raise exception 'this box is empty right now'; end if;
  roll := _rand() * tot_w;
  for it in select * from _mystery_items(b.pool) order by gift loop
    acc := acc + it.w;
    pick := it.gift;
    exit when roll < acc;
  end loop;
  select * into g from gifts where id = pick;

  total := b.price * n;
  select * into w from wallets where user_id = me for update;
  if w.coins < total then raise exception 'insufficient coins'; end if;
  paid_before := w.paid_coins;
  w := _wallet_add(me, -total, 0, 'gift_sent', g.id, jsonb_build_object('room', p_room, 'qty', 1, 'receivers', p_receivers, 'mystery', b.id, 'box_price', b.price));
  paid_used := paid_before - w.paid_coins;
  share := paid_used::numeric / total;
  per := g.price;                         -- what the receiver gets is worth the gift that came out
  select username into sender_name from profiles where id = me;
  foreach r in array p_receivers loop
    if exists (select 1 from blocks where blocker_id = r and blocked_id = me) then raise exception 'a receiver is unavailable'; end if;
    dia := floor(per * rate)::bigint;
    perform _wallet_add(r, 0, dia, 'gift_received', g.id, jsonb_build_object('from', me, 'room', p_room, 'qty', 1, 'mystery', b.id));
    update profiles set charm_xp = charm_xp + per where id = r;
    -- rankings, rocket fuel and the rest count what was actually paid (the box price)
    insert into gift_events(room_id, sender_id, receiver_id, gift_id, qty, total) values (p_room, me, r, g.id, 1, b.price) returning id into ev;
    if share > 0 and exists (select 1 from hosts where user_id = r and status = 'active') then
      elig := least(dia, floor(b.price * share * rate)::bigint);
      if elig > 0 then perform _hold_create(me, r, ev, elig); end if;
    end if;
    perform _notify(r, sender_name || ' sent you a ' || b.name, 'It was ' || g.name || '! You earned ' || dia || ' diamonds', jsonb_build_object('type', 'gift', 'room', p_room));
  end loop;
  if p_room is not null then
    insert into room_messages(room_id, user_id, kind, body)
    values (p_room, me, 'system', left('opened a ' || b.name || ' 🎁 → ' || g.name || ' for '
      || case when n = 1 then coalesce((select username from profiles where id = p_receivers[1]), 'someone') else n || ' people' end, 200));
  end if;
  select wealth_level into old_lv from profiles where id = me;
  update profiles set wealth_xp = wealth_xp + total, wealth_level = level_for(wealth_xp + total) where id = me
   returning wealth_level into new_lv;
  if p_room is not null then update rooms set score_today = score_today + total where id = p_room; end if;
  return jsonb_build_object('coins', w.coins, 'total', total, 'level', new_lv, 'level_up', new_lv > old_lv,
                            'box', b.id, 'gift', jsonb_build_object('id', g.id, 'name', g.name, 'price', g.price),
                            'win', g.price > b.price);
end $$;

-- admin: boxes with their average pay-back (how much of the price comes out, on average)
create or replace function public.admin_mystery_list()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not is_super_admin() then raise exception 'admins only'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', b.id, 'name', b.name, 'price', b.price, 'color', b.color, 'active', b.active, 'sort', b.sort,
      'pool', b.pool,
      'payback', (select round(sum(i.w * i.price) / nullif(sum(i.w), 0) / b.price * 100, 1) from _mystery_items(b.pool) i))
    order by b.sort, b.price) from mystery_boxes b), '[]'::jsonb);
end $$;

create or replace function public.admin_mystery_save(p_id text, p_name text, p_price bigint, p_color text, p_pool jsonb, p_active boolean, p_sort int default 0)
returns jsonb language plpgsql security definer set search_path = public as $$
declare x jsonb; clean jsonb := '[]'; bad text;
begin
  if not is_super_admin() then raise exception 'admins only'; end if;
  if coalesce(p_id, '') !~ '^[a-z0-9_]{2,30}$' then raise exception 'box id: 2-30 small letters, numbers or _'; end if;
  if coalesce(p_price, 0) <= 0 then raise exception 'set a price'; end if;
  for x in select * from jsonb_array_elements(coalesce(p_pool, '[]')) loop
    if coalesce((x->>'w')::numeric, 0) <= 0 then continue; end if;
    if not exists (select 1 from gifts where id = x->>'gift' and category = 'gift' and removed_at is null) then
      bad := x->>'gift'; raise exception 'gift % cannot go in a box (only normal gifts)', bad;
    end if;
    clean := clean || jsonb_build_array(jsonb_build_object('gift', x->>'gift', 'w', (x->>'w')::numeric));
  end loop;
  if jsonb_array_length(clean) < 2 then raise exception 'put at least 2 gifts in the box'; end if;
  insert into mystery_boxes(id, name, price, color, pool, active, sort)
  values (p_id, p_name, p_price, coalesce(nullif(p_color, ''), 'gold'), clean, coalesce(p_active, true), coalesce(p_sort, 0))
  on conflict (id) do update set name = excluded.name, price = excluded.price, color = excluded.color, pool = excluded.pool, active = excluded.active, sort = excluded.sort;
  perform _audit('mystery_save', p_id, jsonb_build_object('price', p_price, 'pool', clean, 'active', p_active));
  return jsonb_build_object('ok', true);
end $$;

-- starting boxes: about 90% of the price comes back on average, with a small chance of a much bigger gift
do $$
declare
  bx record; lo jsonb; hi jsonb; avg_lo numeric; avg_hi numeric; n_lo int; n_hi int; p_hi numeric; pool jsonb;
begin
  for bx in select * from (values ('bronze', 'Bronze Box', 100000::bigint, 'bronze', 1), ('silver', 'Silver Box', 1000000, 'silver', 2), ('gold', 'Gold Box', 10000000, 'gold', 3)) v(id, name, price, color, sort) loop
    if exists (select 1 from mystery_boxes where id = bx.id) then continue; end if;
    select jsonb_agg(id), avg(price), count(*) into lo, avg_lo, n_lo from (
      select id, price from gifts where active and removed_at is null and category = 'gift' and price between bx.price * 0.3 and bx.price order by price desc limit 5) s;
    select jsonb_agg(id), avg(price), count(*) into hi, avg_hi, n_hi from (
      select id, price from gifts where active and removed_at is null and category = 'gift' and price > bx.price and price <= bx.price * 8 order by price limit 4) s;
    if coalesce(n_lo, 0) = 0 or coalesce(n_hi, 0) = 0 then continue; end if;
    -- chance of a gift bigger than the box, so that the average comes out at 90% of the price
    p_hi := greatest(0.03, least(0.30, (bx.price * 0.9 - avg_lo) / nullif(avg_hi - avg_lo, 0)));
    select jsonb_agg(jsonb_build_object('gift', g, 'w', round((1 - p_hi) / n_lo * 10000))) into pool from jsonb_array_elements_text(lo) g;
    select pool || jsonb_agg(jsonb_build_object('gift', g, 'w', greatest(1, round(p_hi / n_hi * 10000)))) into pool from jsonb_array_elements_text(hi) g;
    insert into mystery_boxes(id, name, price, color, pool, sort) values (bx.id, bx.name, bx.price, bx.color, pool, bx.sort);
  end loop;
end $$;

-- =================================================================== 3. Ban appeals
create table if not exists public.ban_appeals (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  message text not null check (char_length(message) between 10 and 1000),
  status text not null default 'submitted' check (status in ('submitted', 'under_review', 'approved', 'rejected')),
  admin_note text,
  banned_until timestamptz,
  reviewed_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  reviewed_at timestamptz
);
create index if not exists ban_appeals_status_idx on public.ban_appeals(status, created_at);
create index if not exists ban_appeals_user_idx on public.ban_appeals(user_id, created_at desc);
alter table public.ban_appeals enable row level security;
revoke all on public.ban_appeals from anon, authenticated;

-- why and until when I am restricted, and my latest appeal (works while restricted)
create or replace function public.appeal_status()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'banned_until', (select banned_until from profiles where id = auth.uid()),
    'reason', (select a.meta->>'reason' from audit_log a where a.target = auth.uid()::text and a.action = 'ban' order by a.id desc limit 1),
    'appeal', (select jsonb_build_object('id', x.id, 'status', x.status, 'message', x.message, 'admin_note', x.admin_note, 'created_at', x.created_at, 'reviewed_at', x.reviewed_at)
                 from ban_appeals x where x.user_id = auth.uid() order by x.id desc limit 1))
$$;

create or replace function public.submit_appeal(p_message text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); until timestamptz; last ban_appeals; msg text := trim(coalesce(p_message, '')); nid bigint;
begin
  if me is null then raise exception 'sign in first'; end if;
  select banned_until into until from profiles where id = me;
  if until is null or until < now() then raise exception 'your account is not restricted'; end if;
  if char_length(msg) < 10 then raise exception 'please explain in at least 10 characters'; end if;
  if char_length(msg) > 1000 then raise exception 'please keep it under 1000 characters'; end if;
  select * into last from ban_appeals where user_id = me order by id desc limit 1;
  if found and last.status in ('submitted', 'under_review') then raise exception 'your appeal is already being reviewed'; end if;
  if found and last.status = 'rejected' and last.reviewed_at > now() - interval '3 days' then
    raise exception 'you can appeal again after %', to_char(last.reviewed_at + interval '3 days', 'DD Mon HH24:MI');
  end if;
  insert into ban_appeals(user_id, message, banned_until) values (me, msg, until) returning id into nid;
  perform _notify_owners('New appeal ⚖️', (select username from profiles where id = me) || ' asked to lift their restriction', jsonb_build_object('appeal', nid));
  return jsonb_build_object('ok', true, 'id', nid);
end $$;

create or replace function public.admin_appeals(p_status text default 'open')
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'staff only'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'status', x.status, 'message', x.message, 'admin_note', x.admin_note,
            'created_at', x.created_at, 'reviewed_at', x.reviewed_at,
            'user', jsonb_build_object('id', p.id, 'username', p.username, 'public_id', p.public_id, 'banned_until', p.banned_until),
            'reason', (select a.meta->>'reason' from audit_log a where a.target = p.id::text and a.action = 'ban' order by a.id desc limit 1),
            'reviewer', (select username from profiles where id = x.reviewed_by))
          order by x.id desc)
     from ban_appeals x join profiles p on p.id = x.user_id
    where case when p_status = 'open' then x.status in ('submitted', 'under_review') else x.status = p_status end), '[]'::jsonb);
end $$;

create or replace function public.admin_appeal_decide(p_id bigint, p_status text, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare a ban_appeals;
begin
  if not is_admin() then raise exception 'staff only'; end if;
  if p_status not in ('under_review', 'approved', 'rejected') then raise exception 'bad status'; end if;
  select * into a from ban_appeals where id = p_id for update;
  if not found then raise exception 'appeal not found'; end if;
  if a.status in ('approved', 'rejected') then raise exception 'this appeal is already decided'; end if;
  if not is_owner() and _rank(a.user_id) >= _rank(auth.uid()) then raise exception 'you can only decide for people below your level'; end if;
  update ban_appeals set status = p_status, admin_note = nullif(trim(coalesce(p_note, '')), ''), reviewed_by = auth.uid(), reviewed_at = now() where id = p_id;
  if p_status = 'approved' then
    update profiles set banned_until = null where id = a.user_id;
    perform _audit('unban', a.user_id::text, jsonb_build_object('reason', 'appeal approved', 'appeal', p_id));
    perform _notify(a.user_id, 'Appeal approved ✅', 'Your account is active again. ' || coalesce(p_note, ''), '{}');
  elsif p_status = 'rejected' then
    perform _notify(a.user_id, 'Appeal rejected', coalesce(nullif(trim(p_note), ''), 'Your restriction stays in place.'), '{}');
  end if;
  perform _audit('appeal_' || p_status, a.user_id::text, jsonb_build_object('appeal', p_id, 'note', p_note));
end $$;

-- =================================================================== 4. Maintenance mode
insert into public.app_settings(key, value) values
  ('maintenance_message', '"We are upgrading Adda to make it faster and better."'),
  ('maintenance_until', '""')
on conflict (key) do nothing;

-- =================================================================== 5. Support tickets
create table if not exists public.support_tickets (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  subject text not null check (char_length(subject) between 3 and 80),
  category text not null default 'other' check (category in ('account', 'coins', 'payment', 'bug', 'report', 'other')),
  status text not null default 'open' check (status in ('open', 'pending', 'solved')),   -- open = waiting for us, pending = waiting for the user
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.support_messages (
  id bigint generated always as identity primary key,
  ticket_id bigint not null references public.support_tickets(id) on delete cascade,
  sender_id uuid references public.profiles(id) on delete set null,
  staff boolean not null default false,
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index if not exists support_tickets_user_idx on public.support_tickets(user_id, updated_at desc);
create index if not exists support_tickets_status_idx on public.support_tickets(status, updated_at);
create index if not exists support_messages_ticket_idx on public.support_messages(ticket_id, id);
alter table public.support_tickets enable row level security;
alter table public.support_messages enable row level security;
revoke all on public.support_tickets, public.support_messages from anon, authenticated;

create or replace function public.ticket_create(p_subject text, p_category text, p_body text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); tid bigint; s text := trim(coalesce(p_subject, '')); b text := trim(coalesce(p_body, ''));
begin
  if me is null then raise exception 'sign in first'; end if;
  if char_length(s) < 3 then raise exception 'write a short title (3+ characters)'; end if;
  if char_length(b) < 5 then raise exception 'describe the problem (5+ characters)'; end if;
  if (select count(*) from support_tickets where user_id = me and status <> 'solved') >= 3 then raise exception 'you already have 3 open tickets — please wait for our reply'; end if;
  if (select count(*) from support_tickets where user_id = me and created_at > now() - interval '1 day') >= 5 then raise exception 'too many tickets today, try again tomorrow'; end if;
  insert into support_tickets(user_id, subject, category) values (me, left(s, 80), coalesce(nullif(p_category, ''), 'other')) returning id into tid;
  insert into support_messages(ticket_id, sender_id, staff, body) values (tid, me, false, left(b, 2000));
  return jsonb_build_object('id', tid);
end $$;

create or replace function public.ticket_reply(p_ticket bigint, p_body text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); t support_tickets; b text := trim(coalesce(p_body, ''));
begin
  select * into t from support_tickets where id = p_ticket for update;
  if not found or t.user_id is distinct from me then raise exception 'ticket not found'; end if;
  if b = '' then raise exception 'write a message'; end if;
  if (select count(*) from support_messages where ticket_id = p_ticket and sender_id = me and created_at > now() - interval '1 hour') >= 20 then
    raise exception 'too many messages, please wait a little';
  end if;
  insert into support_messages(ticket_id, sender_id, staff, body) values (p_ticket, me, false, left(b, 2000));
  update support_tickets set status = 'open', updated_at = now() where id = p_ticket;
end $$;

create or replace function public.ticket_solve(p_ticket bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  update support_tickets set status = 'solved', updated_at = now() where id = p_ticket and user_id = auth.uid();
  if not found then raise exception 'ticket not found'; end if;
end $$;

create or replace function public.my_tickets()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'subject', t.subject, 'category', t.category, 'status', t.status,
      'created_at', t.created_at, 'updated_at', t.updated_at,
      'last', (select jsonb_build_object('body', left(m.body, 120), 'staff', m.staff) from support_messages m where m.ticket_id = t.id order by m.id desc limit 1))
    order by (t.status = 'solved'), t.updated_at desc), '[]'::jsonb)
  from support_tickets t where t.user_id = auth.uid()
$$;

create or replace function public.ticket_thread(p_ticket bigint)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare t support_tickets;
begin
  select * into t from support_tickets where id = p_ticket;
  if not found or (t.user_id is distinct from auth.uid() and not is_admin()) then raise exception 'ticket not found'; end if;
  return jsonb_build_object(
    'ticket', jsonb_build_object('id', t.id, 'subject', t.subject, 'category', t.category, 'status', t.status, 'created_at', t.created_at,
              'user', (select jsonb_build_object('id', p.id, 'username', p.username, 'public_id', p.public_id, 'vip', p.vip_until > now()) from profiles p where p.id = t.user_id)),
    'messages', coalesce((select jsonb_agg(jsonb_build_object('id', m.id, 'body', m.body, 'staff', m.staff, 'created_at', m.created_at,
                  'by', case when m.staff then 'Adda Support' else (select username from profiles where id = m.sender_id) end,
                  'staff_name', case when m.staff and is_admin() then (select username from profiles where id = m.sender_id) end)
                order by m.id) from support_messages m where m.ticket_id = t.id), '[]'::jsonb));
end $$;

-- staff: VIP people first, then the longest waiting
create or replace function public.admin_tickets(p_status text default 'open')
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'staff only'; end if;
  return coalesce((select jsonb_agg(row order by (row->>'vip')::boolean desc, row->>'updated_at') from (
    select jsonb_build_object('id', t.id, 'subject', t.subject, 'category', t.category, 'status', t.status,
             'created_at', t.created_at, 'updated_at', t.updated_at, 'vip', coalesce(p.vip_until > now(), false),
             'user', jsonb_build_object('id', p.id, 'username', p.username, 'public_id', p.public_id),
             'last', (select left(m.body, 140) from support_messages m where m.ticket_id = t.id order by m.id desc limit 1),
             'count', (select count(*) from support_messages m where m.ticket_id = t.id)) row
      from support_tickets t join profiles p on p.id = t.user_id
     where t.status = p_status
     order by t.updated_at limit 300) s), '[]'::jsonb);
end $$;

create or replace function public.admin_ticket_reply(p_ticket bigint, p_body text, p_status text default 'pending')
returns void language plpgsql security definer set search_path = public as $$
declare t support_tickets; b text := trim(coalesce(p_body, ''));
begin
  if not is_admin() then raise exception 'staff only'; end if;
  if p_status not in ('open', 'pending', 'solved') then raise exception 'bad status'; end if;
  select * into t from support_tickets where id = p_ticket for update;
  if not found then raise exception 'ticket not found'; end if;
  if b <> '' then
    insert into support_messages(ticket_id, sender_id, staff, body) values (p_ticket, auth.uid(), true, left(b, 2000));
    perform _notify(t.user_id, 'Support replied 💬', left(b, 120), jsonb_build_object('type', 'support', 'ticket', p_ticket));
  end if;
  update support_tickets set status = p_status, updated_at = now() where id = p_ticket;
  if b = '' and p_status = 'solved' then
    perform _notify(t.user_id, 'Ticket solved ✅', t.subject, jsonb_build_object('type', 'support', 'ticket', p_ticket));
  end if;
end $$;

-- =================================================================== 6. Google / Facebook sign-in
alter table public.profiles add column if not exists setup_needed boolean not null default false;
insert into public.app_settings(key, value) values ('login_google_enabled', 'false'), ('login_facebook_enabled', 'false') on conflict (key) do nothing;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare
  provider text := coalesce(new.raw_app_meta_data->>'provider', 'email');
  social boolean := provider in ('google', 'facebook');
  social_name text := left(trim(regexp_replace(coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name', ''), '[^[:alnum:]_ .]', '', 'g')), 20);
  uname text := left(coalesce(nullif(trim(new.raw_user_meta_data->>'username'), ''), nullif(social_name, ''), 'user' || substr(replace(new.id::text, '-', ''), 1, 8)), 20);
  bonus bigint := setting_num('welcome_bonus', 0)::bigint;
  tv int := case when coalesce(new.raw_user_meta_data->>'terms_v', '') ~ '^[0-9]{1,4}$' then (new.raw_user_meta_data->>'terms_v')::int end;
  adult boolean := coalesce(new.raw_user_meta_data->>'adult', '') = 'true';
  pic text := coalesce(new.raw_user_meta_data->>'avatar_url', new.raw_user_meta_data->>'picture');
begin
  if char_length(uname) < 3 then uname := uname || '_' || substr(replace(new.id::text, '-', ''), 1, 4); end if;
  insert into profiles(id, username, country) values (new.id, uname, new.raw_user_meta_data->>'country');
  insert into profile_private(user_id, email, phone) values (new.id, new.email, coalesce(nullif(new.phone, ''), new.raw_user_meta_data->>'phone'));
  insert into wallets(user_id, coins) values (new.id, 0);
  update profiles set welcome_pending = bonus > 0,
         terms_version = case when tv is not null and adult then tv end,
         terms_accepted_at = case when tv is not null and adult then now() end,
         adult_confirmed_at = case when adult then now() end,
         setup_needed = social,
         avatar_url = case when social and pic ~ '^https://' then pic else avatar_url end
   where id = new.id;
  -- welcome gift: the Welcome frame, worn at once, for 7 days; then it is gone by itself (frame_until / expires_at pass)
  if setting_num('welcome_frame_days', 7) > 0 then
    insert into user_items(user_id, item_id, expires_at)
    values (new.id, 'frame_newbie', now() + make_interval(days => setting_num('welcome_frame_days', 7)::int))
    on conflict (user_id, item_id) do nothing;
    perform _store_wear(new.id, 'frame', 'frame_newbie', now() + make_interval(days => setting_num('welcome_frame_days', 7)::int));
  end if;
  perform _apply_referral(new.id, new.raw_user_meta_data->>'ref');
  return new;
end $function$;

-- after Google / Facebook sign-in: choose a username, country and phone number (one time)
create or replace function public.complete_profile(p_username text, p_country text, p_phone text, p_ref text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); u text := trim(coalesce(p_username, '')); ph text := regexp_replace(coalesce(p_phone, ''), '[\s\-()]', '', 'g');
begin
  if me is null then raise exception 'sign in first'; end if;
  if not exists (select 1 from profiles where id = me and setup_needed) then raise exception 'your profile is already set up'; end if;
  if char_length(u) < 3 or char_length(u) > 20 then raise exception 'Username must be 3 to 20 characters'; end if;
  if ph !~ '^\+\d{8,15}$' then raise exception 'Enter your phone number with the country code'; end if;
  if not _phone_valid(ph) then raise exception 'Use a real mobile number for your country'; end if;
  if exists (select 1 from profile_private where phone = ph and user_id <> me) then raise exception 'This phone number already has an account'; end if;
  update profile_private set phone = ph where user_id = me;
  update profiles set username = u, country = nullif(trim(coalesce(p_country, '')), ''), setup_needed = false where id = me;
  perform _apply_referral(me, p_ref);
  return jsonb_build_object('ok', true);
end $$;

-- =================================================================== access
do $$
declare f text;
begin
  foreach f in array array[
    'fancy_list()', 'fancy_buy(bigint)', 'fancy_use(bigint)', 'admin_fancy_list()', 'admin_fancy_save(bigint,text,bigint,text,boolean)', 'admin_fancy_remove(bigint)',
    'mystery_list()', 'send_mystery(bigint,uuid[],text)', 'admin_mystery_list()', 'admin_mystery_save(text,text,bigint,text,jsonb,boolean,integer)',
    'appeal_status()', 'submit_appeal(text)', 'admin_appeals(text)', 'admin_appeal_decide(bigint,text,text)',
    'ticket_create(text,text,text)', 'ticket_reply(bigint,text)', 'ticket_solve(bigint)', 'my_tickets()', 'ticket_thread(bigint)',
    'admin_tickets(text)', 'admin_ticket_reply(bigint,text,text)', 'complete_profile(text,text,text,text)']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke all on function public._mystery_items(jsonb) from public, anon, authenticated;
revoke execute on function public.handle_new_user() from public, anon, authenticated;
