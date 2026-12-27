-- Every price ends in 9 (99, 59, 79K, 4.9M, $0.99, 119 taka), stepping down, never up.

-- the number the app shows for a price (99, 79K, 4.9M) is exact and its last digit is 9
create or replace function public._ends_nine(v bigint) returns boolean language plpgsql immutable as $$
declare u bigint; x numeric; d int; m numeric;
begin
  if v <= 0 then return false; end if;
  u := case when v >= 1000000000 then 1000000000 when v >= 1000000 then 1000000 when v >= 1000 then 1000 else 1 end;
  x := v::numeric / u;
  d := case when u = 1 or x >= 100 then 0 when x >= 10 then 1 else 2 end;
  m := v::numeric * (10 ^ d)::int / u;
  if m <> trunc(m) then return false; end if;
  while d > 0 and mod(m, 10) = 0 loop m := m / 10; d := d - 1; end loop;
  return mod(m, 10) = 9;
end $$;

-- the nearest such price at or below n: the biggest step that costs at most 5% less, else the closest one
create or replace function public._nine(n bigint) returns bigint language plpgsql immutable as $$
declare step bigint := 1000000000000; v bigint; best bigint := null;
begin
  if n is null or n < 10 or _ends_nine(n) then return n; end if;
  while step >= 1 loop
    v := ((n / step + 1) / 10) * 10 * step - step;
    if v > 0 and v <= n and _ends_nine(v) then
      if v >= n * 0.95 then return v; end if;
      best := greatest(coalesce(best, v), v);
    end if;
    step := step / 10;
  end loop;
  return coalesce(best, n);
end $$;

-- 3, 14 and 15 days and "forever" are worked out from the 7 day price: they end in 9 too
create or replace function public._store_price(p7 bigint, p30 bigint, days int)
returns bigint language sql immutable as $$
  select public._nine(case days when 3 then ceil(p7 * 0.5) when 7 then p7 when 14 then ceil(p7 * 1.9) when 15 then ceil(p7 * 2)
    when 3650 then p7 * 12 else p30 end::bigint)
$$;

update public.gifts set price = _nine(price) where price >= 10;
update public.store_items set price_7 = _nine(price_7), price_30 = _nine(price_30) where price_7 >= 10;
update public.style_items set price_7 = _nine(price_7), price_30 = _nine(price_30) where price_7 >= 10;
update public.room_themes set price = _nine(price) where price >= 10;
update public.fancy_ids set price_30 = _nine(price_30) where price_30 >= 10;
update public.app_settings set value = to_jsonb(_nine((value #>> '{}')::bigint))
 where key in ('meme_premium_price', 'meme_nowm_price', 'wheel_cost', 'family_create_cost');
-- thresholds that sat exactly on an old price follow it down
update public.app_settings set value = to_jsonb(_nine((value #>> '{}')::bigint))
 where key in ('banner_gift_min', 'lucky_jackpot_min', 'custom_min_coins');

-- money: $1 -> $0.99, 120 taka -> 119 taka (coins in the package stay the same)
update public.coin_packs set usd = usd - 0.01 where id <> 'custom' and usd >= 1 and mod(usd * 100, 10) = 0;
update public.coin_packs set bdt = bdt - 1 where id <> 'custom' and bdt >= 10 and mod(bdt, 10) = 0;

-- a custom amount is priced from the packages, then rounded up to the next ...9
create or replace function public.custom_price(p_coins bigint, out bdt numeric, out usd numeric)
language plpgsql stable security definer set search_path = public as $$
declare pk coin_packs;
begin
  select * into pk from coin_packs where active and id <> 'custom' and coins <= p_coins order by coins desc limit 1;
  if not found then select * into pk from coin_packs where active and id <> 'custom' order by coins limit 1; end if;
  if not found then raise exception 'no packages are set up'; end if;
  bdt := ceil((ceil(p_coins * pk.bdt / pk.coins) + 1) / 10) * 10 - 1;
  usd := round((ceil((ceil(p_coins * pk.usd / pk.coins * 100) + 1) / 10) * 10 - 1) / 100.0, 2);
end $$;
