-- Close the last ways a non-owner admin could make coins out of nothing:
--   "Admin store" sends, topping up an agent's store, approving a payment by hand, and approving referral/salary payouts.
-- Admins now send coins from their own wallet (Send coins: note + monthly limit), like other staff.

create or replace function public.store_transfer(p_to_public bigint, p_coins bigint, p_diamonds bigint, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); role_ user_role; to_id uuid; c bigint := greatest(coalesce(p_coins, 0), 0); d bigint := greatest(coalesce(p_diamonds, 0), 0);
        s agent_stock; paid bigint := 0;
begin
  select role into role_ from profiles where id = me;
  if role_ not in ('agent','admin') then raise exception 'only agents can send from a store'; end if;
  if role_ = 'admin' and not is_owner() then raise exception 'Admins send coins from their own wallet (Send coins, with a note). Only the owner can send from the Adda store.'; end if;
  if c = 0 and d = 0 then raise exception 'enter an amount'; end if;
  to_id := _public_to_id(p_to_public);
  if to_id = me and role_ <> 'admin' then raise exception 'you cannot send from your store to yourself'; end if;
  if role_ = 'agent' and exists (select 1 from profiles where id = to_id and role in ('agent','admin')) then
    raise exception 'agents cannot send store coins to other agents or admins';
  end if;
  if role_ = 'agent' then
    select * into s from agent_stock where agent_id = me for update;
    if not found or s.coins < c or s.diamonds < d then raise exception 'not enough in your store'; end if;
    paid := s.paid_coins;
    update agent_stock set coins = coins - c, diamonds = diamonds - d where agent_id = me returning * into s;
    paid := paid - s.paid_coins;
  end if;
  -- admin sends are made out of nothing: never paid
  perform _wallet_add(to_id, c, d, 'store_transfer', me::text, jsonb_build_object('from', me, 'role', role_, 'paid', paid));
  perform _mark_paid(to_id, paid);
  insert into coin_transfers(from_id, to_id, coins, diamonds, kind, note) values (me, to_id, c, d, case when role_ = 'admin' then 'admin' else 'agent' end, p_note);
  perform _notify(to_id, 'You received ' || concat_ws(' + ', case when c > 0 then c || ' coins' end, case when d > 0 then d || ' diamonds' end),
                  'From ' || (select username from profiles where id = me) || case when role_ = 'agent' then ' (coin agent)' else ' (Adda team)' end,
                  jsonb_build_object('type', 'wallet'));
  return jsonb_build_object('ok', true, 'store_coins', s.coins, 'store_diamonds', s.diamonds);
end $$;

create or replace function public.admin_stock(p_agent uuid, p_coins bigint, p_diamonds bigint, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare s agent_stock;
begin
  if not is_owner() then raise exception 'only the owner can change an agent''s stock'; end if;
  if not exists (select 1 from profiles where id = p_agent and role in ('agent','admin')) then raise exception 'make this person an agent first'; end if;
  insert into agent_stock(agent_id) values (p_agent) on conflict do nothing;
  select * into s from agent_stock where agent_id = p_agent for update;
  if s.coins + coalesce(p_coins, 0) < 0 or s.diamonds + coalesce(p_diamonds, 0) < 0 then raise exception 'store would go below zero'; end if;
  update agent_stock set coins = coins + coalesce(p_coins, 0), diamonds = diamonds + coalesce(p_diamonds, 0) where agent_id = p_agent returning * into s;
  insert into coin_transfers(from_id, to_id, coins, diamonds, kind, note) values (auth.uid(), p_agent, coalesce(p_coins, 0), coalesce(p_diamonds, 0), 'stock', p_note);
  perform _audit('agent_stock', p_agent::text, jsonb_build_object('coins', p_coins, 'diamonds', p_diamonds));
  return jsonb_build_object('coins', s.coins, 'diamonds', s.diamonds);
end $$;

create or replace function public.admin_approve_payment(p_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb;
begin
  if not is_owner() then raise exception 'only the owner can approve a payment by hand'; end if;
  r := complete_payment(p_id, null, (select coalesce(raw, '{}') || jsonb_build_object('approved_by', auth.uid()) from payments where id = p_id));
  perform _audit('approve_payment', p_id::text, r);
  return r;
end $$;

create or replace function public.admin_finance_decide(p_id bigint, p_approve boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r finance_requests; payee uuid; res jsonb;
begin
  if not is_owner() then raise exception 'only the owner can approve payments'; end if;
  select * into r from finance_requests where id = p_id for update;
  if not found or r.status <> 'pending' then raise exception 'this request is already closed'; end if;
  if r.requested_by = auth.uid() then raise exception 'you cannot approve your own request'; end if;
  if p_approve then
    payee := case when r.kind = 'referral_pay' then r.target::uuid else (select user_id from salary_sheets where id = r.target::bigint) end;
    if payee = auth.uid() then raise exception 'you cannot approve a payment to yourself'; end if;
    if r.kind = 'referral_pay' then res := to_jsonb(_referral_pay_do(payee, coalesce(r.note, 'approved by owner')));
    else res := _salary_pay_do(r.target::bigint, coalesce(r.note, 'approved by owner')); end if;
  end if;
  update finance_requests set status = case when p_approve then 'approved' else 'rejected' end, decided_by = auth.uid(), decided_at = now() where id = p_id;
  if r.requested_by is not null then
    perform _notify(r.requested_by, case when p_approve then 'Payment approved ✅' else 'Payment not approved' end,
      r.amount_bdt || ' taka (' || replace(r.kind, '_', ' ') || ')', jsonb_build_object('type', 'owner_alert'));
  end if;
  perform _audit('finance_' || case when p_approve then 'approved' else 'rejected' end, p_id::text, jsonb_build_object('kind', r.kind, 'bdt', r.amount_bdt));
  return jsonb_build_object('ok', true, 'result', res);
end $$;

create or replace function public.my_store()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'role', p.role,
    'unlimited', p.role = 'admin' and p.is_owner,
    'coins', coalesce(s.coins, 0),
    'diamonds', coalesce(s.diamonds, 0),
    'recent', coalesce((select jsonb_agg(t order by t.id desc) from (
        select ct.id, ct.coins, ct.diamonds, ct.kind, ct.note, ct.created_at, ct.from_id = auth.uid() as sent,
               pf.username as from_name, pt.username as to_name, pt.public_id as to_public
          from coin_transfers ct left join profiles pf on pf.id = ct.from_id left join profiles pt on pt.id = ct.to_id
         where (ct.from_id = auth.uid() and ct.kind in ('agent','admin')) or (ct.to_id = auth.uid() and ct.kind = 'stock')
         order by ct.id desc limit 40) t), '[]'))
  from profiles p left join agent_stock s on s.agent_id = p.id
  where p.id = auth.uid()
$$;
