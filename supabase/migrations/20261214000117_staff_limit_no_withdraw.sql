-- 1) staff coin sending: a note is required and there is a monthly limit (owner and agents are not limited here)
-- 2) no cash withdrawals from the app, ever (the setting alone could be switched back on)
insert into app_settings(key, value) values ('staff_transfer_monthly_max_coins', '100000000'::jsonb) on conflict (key) do nothing;
update app_settings set value = 'false'::jsonb where key = 'withdraw_enabled';

create or replace function public.user_transfer(p_to_public bigint, p_coins bigint, p_diamonds bigint, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); to_id uuid; w wallets;
  c bigint := greatest(coalesce(p_coins, 0), 0); d bigint := greatest(coalesce(p_diamonds, 0), 0);
  fee bigint; sent_c bigint; sent_d bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not exists (select 1 from profiles where id = me and role in ('agent', 'moderator', 'bd', 'superintendent', 'admin')) then
    raise exception 'Sending coins or diamonds to other people is only for agents and moderators. Send a gift instead.';
  end if;
  if coalesce(setting('transfer_enabled'), 'true'::jsonb) <> 'true'::jsonb then raise exception 'transfers are switched off right now'; end if;
  if d > 0 and coalesce(setting('transfer_diamonds_enabled'), 'true'::jsonb) <> 'true'::jsonb then raise exception 'diamond transfers are switched off right now'; end if;
  if c = 0 and d = 0 then raise exception 'enter an amount'; end if;
  if c > 0 and c < setting_num('transfer_min_coins', 1000) then raise exception 'minimum is % coins', setting_num('transfer_min_coins', 1000); end if;
  -- staff (not agents, not the owner): every transfer needs a reason (event / reward) and has a monthly limit
  if not is_owner() and exists (select 1 from profiles where id = me and role in ('admin', 'superintendent', 'bd', 'moderator')) then
    if length(trim(coalesce(p_note, ''))) < 3 then raise exception 'write the reason (event or reward) in the note'; end if;
    if c + coalesce((select sum(coins) from coin_transfers where from_id = me and kind = 'user'
                      and created_at >= date_trunc('month', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka'), 0)
       > setting_num('staff_transfer_monthly_max_coins', 100000000) then
      raise exception 'monthly staff limit reached (% coins a month)', setting_num('staff_transfer_monthly_max_coins', 100000000);
    end if;
  end if;
  to_id := _public_to_id(p_to_public);
  if to_id = me then raise exception 'you cannot send to yourself'; end if;
  if exists (select 1 from blocks where (blocker_id = to_id and blocked_id = me) or (blocker_id = me and blocked_id = to_id)) then raise exception 'you cannot send to this person'; end if;
  select coalesce(sum(coins), 0), coalesce(sum(diamonds), 0) into sent_c, sent_d from coin_transfers
   where from_id = me and kind = 'user' and created_at >= date_trunc('day', now());
  if sent_c + c > setting_num('transfer_daily_max_coins', 1000000000) then raise exception 'daily limit reached for coins'; end if;
  if sent_d + d > setting_num('transfer_daily_max_diamonds', 100000000) then raise exception 'daily limit reached for diamonds'; end if;
  fee := ceil(c * setting_num('transfer_fee_pct', 0) / 100.0)::bigint;
  select * into w from wallets where user_id = me for update;
  if w.coins < c + fee or w.diamonds < d then raise exception 'not enough balance'; end if;
  perform _wallet_add(me, -(c + fee), -d, 'transfer_out', to_id::text, jsonb_build_object('fee', fee));
  perform _wallet_add(to_id, c, d, 'transfer_in', me::text, '{}');
  insert into coin_transfers(from_id, to_id, coins, diamonds, fee_coins, kind, note) values (me, to_id, c, d, fee, 'user', left(p_note, 120));
  perform _notify(to_id, 'You received ' || concat_ws(' + ', case when c > 0 then c || ' coins' end, case when d > 0 then d || ' diamonds' end),
                  'From ' || (select username from profiles where id = me) || coalesce(': ' || nullif(left(p_note, 80), ''), ''),
                  jsonb_build_object('type', 'wallet'));
  return jsonb_build_object('ok', true, 'coins', w.coins - c - fee, 'diamonds', w.diamonds - d, 'fee', fee);
end $$;

create or replace function public.host_withdraw(p_bdt numeric) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  -- cash withdrawals are switched off for good: earnings are paid by hand by the owner, outside the app
  raise exception 'Withdrawals are not available in Adda. Coins and diamonds have no cash value.';
end $$;
