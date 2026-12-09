-- Diamond exchange: no daily limit (0 = unlimited) and people get 30% of the diamonds back as coins
update public.app_settings set value = '0.3'::jsonb where key = 'diamond_to_coins';
update public.app_settings set value = '0'::jsonb where key = 'diamond_exchange_daily_max';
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
  if lim > 0 and today + p_diamonds > lim then
    raise exception 'daily limit is % diamonds (% left today)', lim, greatest(lim - today, 0);
  end if;
  select * into w from wallets where user_id = me for update;
  if w.diamonds < p_diamonds then raise exception 'not enough diamonds'; end if;
  perform _wallet_add(me, floor(p_diamonds * rate)::bigint, -p_diamonds, 'exchange', 'diamonds');
  return jsonb_build_object('coins', w.coins + floor(p_diamonds * rate), 'diamonds', w.diamonds - p_diamonds);
end $$;
