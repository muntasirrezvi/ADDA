-- Diamonds -> coins exchange switched on, with rules: minimum per exchange and a daily limit.
insert into public.app_settings(key, value) values
  ('diamond_exchange_daily_max', '2000000')
on conflict (key) do nothing;
update public.app_settings set value = 'true'::jsonb where key = 'diamond_exchange_enabled';

create or replace function public.exchange_diamonds(p_diamonds bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); w wallets; rate numeric := setting_num('diamond_to_coins', 1);
        lim bigint := setting_num('diamond_exchange_daily_max', 2000000)::bigint; today bigint;
begin
  if coalesce(setting('diamond_exchange_enabled'), 'false'::jsonb) <> 'true'::jsonb then
    raise exception 'Diamond exchange is switched off right now';
  end if;
  if p_diamonds < 1000 then raise exception 'minimum is 1000 diamonds'; end if;
  select coalesce(-sum(diamonds), 0) into today from transactions
   where user_id = me and kind = 'exchange' and ref = 'diamonds' and created_at >= date_trunc('day', now());
  if today + p_diamonds > lim then
    raise exception 'daily limit is % diamonds (% left today)', lim, greatest(lim - today, 0);
  end if;
  select * into w from wallets where user_id = me for update;
  if w.diamonds < p_diamonds then raise exception 'not enough diamonds'; end if;
  perform _wallet_add(me, floor(p_diamonds * rate)::bigint, -p_diamonds, 'exchange', 'diamonds');
  return jsonb_build_object('coins', w.coins + floor(p_diamonds * rate), 'diamonds', w.diamonds - p_diamonds);
end $$;
create or replace function public.wallet_info()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'transfer_enabled', coalesce(setting('transfer_enabled'), 'true'::jsonb) = 'true'::jsonb,
    'transfer_diamonds_enabled', coalesce(setting('transfer_diamonds_enabled'), 'true'::jsonb) = 'true'::jsonb,
    'transfer_min_coins', setting_num('transfer_min_coins', 1000),
    'transfer_fee_pct', setting_num('transfer_fee_pct', 0),
    'coins_per_diamond', setting_num('coins_per_diamond', 2500000),
    'coin_exchange_enabled', coalesce(setting('coin_exchange_enabled'), 'true'::jsonb) = 'true'::jsonb,
    'diamond_to_coins', setting_num('diamond_to_coins', 1),
    'diamond_exchange_enabled', coalesce(setting('diamond_exchange_enabled'), 'false'::jsonb) = 'true'::jsonb,
    'diamond_exchange_daily_max', setting_num('diamond_exchange_daily_max', 2000000),
    'custom_topup_enabled', coalesce(setting('custom_topup_enabled'), 'true'::jsonb) = 'true'::jsonb,
    'custom_diamonds_enabled', coalesce(setting('custom_diamonds_enabled'), 'true'::jsonb) = 'true'::jsonb,
    'custom_min_coins', setting_num('custom_min_coins', 10000),
    'recent', coalesce((select jsonb_agg(t order by t.id desc) from (
        select ct.id, ct.coins, ct.diamonds, ct.fee_coins, ct.kind, ct.note, ct.created_at, ct.from_id = auth.uid() as sent,
               pf.username as from_name, pt.username as to_name
          from coin_transfers ct left join profiles pf on pf.id = ct.from_id left join profiles pt on pt.id = ct.to_id
         where (ct.from_id = auth.uid() or ct.to_id = auth.uid()) and ct.kind <> 'stock'
         order by ct.id desc limit 40) t), '[]'))
$$;
