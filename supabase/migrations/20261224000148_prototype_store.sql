-- Store as in the approved prototype: its frames and rides at its prices, and 7 days / 30 days / Forever
-- (30 days = 3.5 times the 7 day price, Forever = 12 times).
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('frame_phoenix_flame', 'frame', 'Phoenix Flame', 400000, 1400000, 0, -20, true, 'coins'),
  ('frame_black_dragon', 'frame', 'Black Dragon', 500000, 1750000, 0, -19, true, 'coins'),
  ('frame_galaxy_amethyst', 'frame', 'Galaxy Amethyst', 350000, 1225000, 0, -18, true, 'coins'),
  ('frame_neon_pulse', 'frame', 'Neon Pulse', 250000, 875000, 0, -17, true, 'coins'),
  ('frame_frost_sapphire', 'frame', 'Frost Sapphire', 200000, 700000, 0, -16, true, 'coins'),
  ('frame_emerald_wreath', 'frame', 'Emerald Laurel', 150000, 525000, 0, -15, true, 'coins'),
  ('frame_rose_love', 'frame', 'Rose Love', 125000, 437500, 0, -14, true, 'coins'),
  ('frame_arabian_gold', 'frame', 'Arabian Gold', 450000, 1575000, 0, -13, true, 'coins'),
  ('ent_p_supercar', 'entrance', 'Black Supercar', 1500000, 5250000, 0, -20, true, 'coins'),
  ('ent_p_carriage', 'entrance', 'Royal Carriage', 2000000, 7000000, 0, -19, true, 'coins'),
  ('ent_p_jet', 'entrance', 'Private Jet', 4000000, 14000000, 0, -18, true, 'coins'),
  ('ent_p_yacht', 'entrance', 'Luxury Yacht', 3000000, 10500000, 0, -17, true, 'coins'),
  ('ent_p_chopper', 'entrance', 'Gold Chopper', 500000, 1750000, 0, -16, true, 'coins'),
  ('ent_p_pink', 'entrance', 'Pink Convertible', 800000, 2800000, 0, -15, true, 'coins'),
  ('ent_p_balloon', 'entrance', 'Gold Balloon', 500000, 1750000, 0, -14, true, 'coins'),
  ('ent_p_suv', 'entrance', 'Black SUV', 1000000, 3500000, 0, -13, true, 'coins')
on conflict (id) do update set name = excluded.name, price_7 = excluded.price_7, price_30 = excluded.price_30, sort = excluded.sort, active = true;

update public.store_items set price_30 = ceil(price_7 * 3.5);
update public.style_items set price_30 = ceil(price_7 * 3.5);

create or replace function public._store_price(p7 bigint, p30 bigint, days int)
returns bigint language sql immutable as $$
  select case days when 3 then ceil(p7 * 0.5) when 7 then p7 when 14 then ceil(p7 * 1.9) when 15 then ceil(p7 * 2)
    when 3650 then p7 * 12 else p30 end::bigint
$$;

CREATE OR REPLACE FUNCTION public.store_purchase(p_item text, p_days integer, p_to uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  me uuid := auth.uid(); target uuid := coalesce(p_to, auth.uid());
  kind text; name text; p7 bigint; p30 bigint; vip int; cur text; style boolean := false;
  price bigint; w wallets; until timestamptz; t profiles; wearing boolean; buyer text;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if p_days not in (3, 7, 14, 15, 30, 3650) then raise exception 'pick 7 days, 30 days or Forever'; end if;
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
    perform _notify(p_to, 'You got a present 🎁', format('%s sent you %s %s. Find it in the Store.', buyer, name, case when p_days = 3650 then 'forever' else 'for ' || p_days || ' days' end)
                      || coalesce(' 💬 "' || nullif(left(current_setting('adda.note', true), 120), '') || '"', ''),
                    jsonb_build_object('type', 'store_gift', 'item', p_item, 'kind', kind, 'from', me));
  end if;
  return jsonb_build_object('coins', w.coins, 'diamonds', w.diamonds, 'expires_at', until, 'to', p_to);
end $function$;
