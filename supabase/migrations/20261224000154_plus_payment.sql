-- Adda Plus can be bought with bKash, bank or card: the same "pay, send the TrxID, we check it" order
-- as a coin top-up, paid into the company's (owner's) account and approved by the Super Admin only.
insert into public.coin_packs(id, usd, bdt, coins, discount_pct, active, sort) values
  ('plus1', 4.99, 599, 1, 0, false, 1000),
  ('plus3', 12.99, 1559, 1, 0, false, 1001)
on conflict (id) do nothing;

create or replace function public.create_plus_order(p_plan text, p_method text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); pk coin_packs; acc agent_pay_accounts; o topup_orders; amt numeric;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if p_plan not in ('plus1', 'plus3') then raise exception 'plan not found'; end if;
  perform _expire_topups();
  if (select count(*) from topup_orders where user_id = me and status = 'awaiting_payment') >= 3 then
    raise exception 'finish or cancel your open orders first';
  end if;
  select * into pk from coin_packs where id = p_plan;
  -- subscription money is the company's: only the owner's accounts receive it
  select a.* into acc from agent_pay_accounts a join profiles p on p.id = a.agent_id
   where a.active and a.method = p_method and p.role = 'admin' order by random() limit 1;
  if not found then raise exception 'this payment method is not open yet, try another one'; end if;
  amt := case when acc.currency = 'USD' then pk.usd else pk.bdt end;
  insert into topup_orders(user_id, pack_id, coins, diamonds, kind, amount, usd, currency, method, pay_account_id, pay_to, agent_id)
  values (me, p_plan, 0, 0, 'plus', amt, pk.usd, acc.currency, p_method, acc.id, acc.account_number, acc.agent_id)
  returning * into o;
  return jsonb_build_object('id', o.id, 'coins', 0, 'kind', 'plus', 'pack_id', p_plan, 'amount', o.amount, 'currency', o.currency,
    'method', o.method, 'pay_to', acc.account_number, 'account_name', acc.account_name, 'account_type', acc.account_type,
    'instructions', acc.instructions, 'discount_pct', 0,
    'expires_at', o.created_at + make_interval(mins => setting_num('topup_order_minutes', 30)::int));
end $$;

-- 100,000 bonus coins, once in every 30 days of membership
create or replace function public.plus_claim_bonus()
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); last timestamptz;
begin
  if me is null or not _is_plus(me) then raise exception 'for Adda Plus members'; end if;
  perform 1 from wallets where user_id = me for update;
  select max(created_at) into last from transactions where user_id = me and kind = 'plus_bonus';
  if last > now() - interval '30 days' then
    raise exception 'your next bonus is ready on %', to_char(last + interval '30 days', 'DD Mon');
  end if;
  perform _wallet_add(me, 100000, 0, 'plus_bonus', 'monthly', '{}');
  return jsonb_build_object('coins', 100000);
end $$;
revoke all on function public.create_plus_order(text,text), public.plus_claim_bonus() from public, anon;
grant execute on function public.create_plus_order(text,text), public.plus_claim_bonus() to authenticated;

create or replace function public.approve_topup(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o topup_orders; usd numeric; pid uuid; s agent_stock; paid bigint := 0; months int;
begin
  select * into o from topup_orders where id = p_order for update;
  if not found then raise exception 'order not found'; end if;
  if o.kind = 'plus' and not is_super_admin() then raise exception 'only the Super Admin approves Adda Plus'; end if;
  if not can_handle_topup(o) then raise exception 'this order is assigned to another agent'; end if;
  if o.status not in ('submitted','awaiting_payment','expired') then raise exception 'this order is already %', o.status; end if;

  if o.kind = 'plus' then
    months := case when o.pack_id = 'plus3' then 3 else 1 end;
    update profiles set plus_until = greatest(coalesce(plus_until, now()), now()) + make_interval(days => 30 * months),
      lifetime_usd = lifetime_usd + coalesce(o.usd, 0) where id = o.user_id;
  else
    if o.agent_id is null then raise exception 'assign an agent first'; end if;
    select * into s from agent_stock where agent_id = o.agent_id for update;
    if o.kind = 'diamonds' then
      if not found or s.diamonds < o.diamonds then raise exception 'the agent does not have enough % in stock', o.kind; end if;
      update agent_stock set diamonds = diamonds - o.diamonds where agent_id = o.agent_id;
    else
      if not found or s.coins < o.coins then raise exception 'the agent does not have enough % in stock', o.kind; end if;
      paid := s.paid_coins;
      update agent_stock set coins = coins - o.coins where agent_id = o.agent_id returning * into s;
      paid := paid - s.paid_coins;
    end if;
    perform _wallet_add(o.user_id, o.coins, o.diamonds, 'topup', o.id::text, jsonb_build_object('provider', 'agent', 'method', o.method, 'agent', o.agent_id, 'kind', o.kind, 'paid', paid));
    perform _mark_paid(o.user_id, paid);
    usd := coalesce(o.usd, (select c.usd from coin_packs c where c.id = o.pack_id));
    update profiles set lifetime_usd = lifetime_usd + coalesce(usd, 0) where id = o.user_id;
  end if;

  insert into payments(user_id, provider, pack_id, amount, currency, coins, status, provider_ref, raw, paid_at)
  values (o.user_id, 'agent', o.pack_id, o.amount, o.currency, o.coins, 'paid', o.id::text,
          jsonb_build_object('method', o.method, 'trx_id', o.trx_id, 'sender', o.sender_number, 'agent', o.agent_id, 'kind', o.kind, 'diamonds', o.diamonds), now())
  returning id into pid;
  if o.coins > 0 then
    insert into agent_sales(agent_id, buyer_id, coins, method, amount_local) values (o.agent_id, o.user_id, o.coins, o.method, o.amount);
  end if;
  update topup_orders set status = 'approved', handled_at = now(), handled_by = auth.uid() where id = p_order;
  perform _notify(o.user_id, case when o.kind = 'plus' then 'Welcome to Adda Plus' else 'Top-up successful' end,
    case when o.kind = 'plus' then 'Your membership is on. Claim your bonus coins on the Adda Plus page.'
         when o.kind = 'diamonds' then o.diamonds || ' diamonds were added to your wallet' else o.coins || ' coins were added to your wallet' end,
    jsonb_build_object('type', 'topup', 'order', o.id));
  if is_super_admin() and o.agent_id <> auth.uid() then perform _audit('approve_topup', o.id::text, jsonb_build_object('agent', o.agent_id)); end if;
  return jsonb_build_object('ok', true, 'payment', pid);
end $$;
