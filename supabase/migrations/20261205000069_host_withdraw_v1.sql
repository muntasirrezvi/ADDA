-- =====================================================================
-- Adda: limited host withdrawals (v1)
-- Rule: no taka ever leaves unless real taka came in first.
--
--  1. Coins are split: paid_coins (bought with real money) and free coins
--     (daily reward, games, lucky wins, events, admin grants, transfers).
--     Spending always uses free coins first.
--  2. Only the paid share of a gift to an ACTIVE host becomes a
--     "withdrawable credit", held 14 days (diamond_holds). Lucky gifts
--     earn a much smaller share because they pay coins back.
--  3. After the hold, credit moves into wallets.wd_diamonds
--     (only up to the diamonds the host still has).
--  4. Hosts request in taka, once a week, inside min/max limits, to a
--     payout number locked at approval.
--  5. Staff approve; total approved per week is capped at
--     payout_pool_pct of LAST week's real revenue (agent stock bought
--     from the owner + store payments, minus fees and refunds).
--  6. Suspicious gifts (same phone, referral link, staff sender, new
--     account, too much between one pair) are frozen for review.
-- =====================================================================

-- ---------- settings ----------
insert into app_settings(key, value) values
  ('withdraw_min_bdt', '500'),
  ('host_weekly_max_bdt', '3000'),
  ('hold_days', '14'),
  ('payout_pool_pct', '0.40'),
  ('store_fee_pct', '0.15'),
  ('gateway_fee_pct', '0.02'),
  ('lucky_wd_rate', '0.10'),
  ('flag_pair_daily_bdt', '2000'),
  ('flag_new_sender_days', '3'),
  ('flag_new_sender_bdt', '200'),
  ('payout_owner_bdt', '2000'),
  ('payout_day', '"Tuesday"')
on conflict (key) do nothing;

-- ---------- wallets: paid coins + withdrawable diamonds ----------
alter table wallets add column if not exists paid_coins bigint not null default 0;
alter table wallets add column if not exists wd_diamonds bigint not null default 0;
alter table wallets drop constraint if exists wallets_paid_le_coins;
alter table wallets add constraint wallets_paid_le_coins check (paid_coins >= 0 and paid_coins <= coins);
alter table wallets drop constraint if exists wallets_wd_le_diamonds;
alter table wallets add constraint wallets_wd_le_diamonds check (wd_diamonds >= 0 and wd_diamonds <= diamonds);

create or replace function public._wallet_clamp() returns trigger language plpgsql set search_path = public as $$
begin
  -- spending removes free coins / store diamonds first, so the special buckets only shrink when the total drops below them
  new.paid_coins := least(greatest(new.paid_coins, 0), new.coins);
  new.wd_diamonds := least(greatest(new.wd_diamonds, 0), new.diamonds);
  return new;
end $$;
drop trigger if exists wallets_clamp on wallets;
create trigger wallets_clamp before insert or update on wallets for each row execute function _wallet_clamp();

-- ---------- agent stock: paid stock ----------
alter table agent_stock add column if not exists paid_coins bigint not null default 0;
create or replace function public._stock_clamp() returns trigger language plpgsql set search_path = public as $$
begin new.paid_coins := least(greatest(new.paid_coins, 0), new.coins); return new; end $$;
drop trigger if exists agent_stock_clamp on agent_stock;
create trigger agent_stock_clamp before insert or update on agent_stock for each row execute function _stock_clamp();

create table if not exists agent_stock_purchases (
  id bigint generated always as identity primary key,
  agent_id uuid not null references profiles(id),
  coins bigint not null check (coins > 0),
  bdt numeric not null check (bdt > 0),
  method text,
  trx_id text not null unique,
  note text,
  created_by uuid,
  created_at timestamptz not null default now()
);

-- ---------- payments: refund time ----------
alter table payments add column if not exists refunded_at timestamptz;

-- ---------- hosts ----------
alter table hosts add column if not exists status text not null default 'pending';
alter table hosts drop constraint if exists hosts_status_check;
alter table hosts add constraint hosts_status_check check (status in ('pending','active','suspended','rejected'));
alter table hosts add column if not exists weekly_max_bdt numeric;
alter table hosts add column if not exists pay_method text;
alter table hosts add column if not exists pay_account text;
alter table hosts add column if not exists pay_name text;
alter table hosts add column if not exists approved_by uuid;
alter table hosts add column if not exists approved_at timestamptz;
alter table hosts add column if not exists note text;
create unique index if not exists hosts_pay_account_uq on hosts (pay_method, pay_account) where status in ('pending','active') and pay_account is not null;
-- payout numbers are private: the app can read only who is a host, never their bKash number
revoke select on hosts from anon, authenticated;
grant select (user_id, agency_id, joined_at, status) on hosts to authenticated;
revoke insert, update, delete on hosts from anon, authenticated;
drop policy if exists hosts_admin on hosts;

-- ---------- payouts ----------
alter table payouts add column if not exists week_start timestamptz;
alter table payouts add column if not exists pool_week timestamptz;
alter table payouts add column if not exists agency_id bigint;
alter table payouts add column if not exists agency_bdt numeric not null default 0;
alter table payouts add column if not exists rate jsonb;
create unique index if not exists payouts_one_per_week on payouts (user_id, week_start) where status <> 'rejected' and week_start is not null;
create index if not exists payouts_pool_idx on payouts (pool_week) where status in ('approved','paid');

-- ---------- fraud flags + holds ----------
create table if not exists fraud_flags (
  id bigint generated always as identity primary key,
  user_id uuid not null,               -- whose money is frozen (the host, or the buyer for refunds)
  other_id uuid,                       -- the sender / linked account
  kind text not null,                  -- gift | refund
  reasons text[] not null default '{}',
  detail jsonb not null default '{}',
  status text not null default 'open' check (status in ('open','cleared','confirmed')),
  created_at timestamptz not null default now(),
  resolved_by uuid,
  resolved_at timestamptz,
  note text
);
create index if not exists fraud_flags_open on fraud_flags (user_id) where status = 'open';

create table if not exists diamond_holds (
  id bigint generated always as identity primary key,
  host_id uuid not null,
  sender_id uuid not null,
  gift_event_id bigint,
  diamonds bigint not null check (diamonds > 0),
  bdt numeric not null default 0,
  status text not null default 'pending' check (status in ('pending','flagged','released','void')),
  flag_id bigint references fraud_flags(id),
  unlock_at timestamptz not null,
  released bigint not null default 0,
  released_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists holds_host_open on diamond_holds (host_id, unlock_at) where status in ('pending','flagged');
create index if not exists holds_sender on diamond_holds (sender_id, created_at);

create table if not exists payout_weeks (week_start timestamptz primary key);

alter table fraud_flags enable row level security;
alter table diamond_holds enable row level security;
alter table agent_stock_purchases enable row level security;
alter table payout_weeks enable row level security;
drop policy if exists flags_read on fraud_flags;
create policy flags_read on fraud_flags for select to authenticated using (is_finance());
drop policy if exists holds_read on diamond_holds;
create policy holds_read on diamond_holds for select to authenticated using (host_id = auth.uid() or is_finance());
drop policy if exists stock_buys_read on agent_stock_purchases;
create policy stock_buys_read on agent_stock_purchases for select to authenticated using (agent_id = auth.uid() or is_finance());

-- =====================================================================
-- helpers
-- =====================================================================
create or replace function public._dia_bdt(p_dia bigint) returns numeric language sql stable set search_path = public as $$
  select trunc(coalesce(p_dia, 0) * setting_num('usd_to_bdt', 122) / setting_num('diamonds_per_usd', 625000), 2)
$$;
create or replace function public._bdt_dia(p_bdt numeric) returns bigint language sql stable set search_path = public as $$
  select ceil(p_bdt * setting_num('diamonds_per_usd', 625000) / setting_num('usd_to_bdt', 122))::bigint
$$;

-- the only writer of wallets. 'refund' takes paid coins back first; 'payout' moves withdrawable diamonds.
create or replace function public._wallet_add(p_user uuid, p_coins bigint, p_dia bigint, p_kind text, p_ref text, p_meta jsonb default '{}')
returns wallets language plpgsql security definer set search_path = public as $$
declare w wallets;
begin
  select * into w from wallets where user_id = p_user for update;
  if not found then raise exception 'wallet not found'; end if;
  if p_kind = 'payout' and p_dia < 0 and w.wd_diamonds + p_dia < 0 then raise exception 'not enough withdrawable diamonds'; end if;
  update wallets set
    coins = coins + p_coins,
    diamonds = diamonds + p_dia,
    paid_coins = case when p_kind = 'refund' and p_coins < 0 then paid_coins + p_coins else paid_coins end,
    wd_diamonds = case when p_kind = 'payout' then wd_diamonds + p_dia else wd_diamonds end,
    updated_at = now()
   where user_id = p_user returning * into w;
  insert into transactions(user_id, kind, coins, diamonds, ref, meta) values (p_user, p_kind, p_coins, p_dia, p_ref, p_meta);
  return w;
end $$;

create or replace function public._mark_paid(p_user uuid, p_coins bigint) returns void language sql security definer set search_path = public as $$
  update wallets set paid_coins = paid_coins + greatest(coalesce(p_coins, 0), 0) where user_id = p_user
$$;

-- real taka that reached the company in [p_from, p_to)
create or replace function public._revenue_bdt(p_from timestamptz, p_to timestamptz) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare rate numeric := setting_num('usd_to_bdt', 122); sf numeric := setting_num('store_fee_pct', 0.15); gf numeric := setting_num('gateway_fee_pct', 0.02);
        stock numeric; store numeric; refunds numeric;
begin
  select coalesce(sum(bdt), 0) into stock from agent_stock_purchases where created_at >= p_from and created_at < p_to;
  select coalesce(sum(case when upper(currency) = 'USD' then amount * rate else amount end
                      * (1 - case when provider = 'sslcommerz' then gf else sf end)), 0)
    into store from payments where provider in ('google_play','apple','sslcommerz') and paid_at >= p_from and paid_at < p_to and status in ('paid','refunded');
  select coalesce(sum(case when upper(currency) = 'USD' then amount * rate else amount end), 0)
    into refunds from payments where provider in ('google_play','apple','sslcommerz') and status = 'refunded' and refunded_at >= p_from and refunded_at < p_to;
  return jsonb_build_object('stock_bdt', round(stock, 2), 'store_bdt', round(store, 2), 'refunds_bdt', round(refunds, 2),
                            'net_bdt', round(greatest(stock + store - refunds, 0), 2));
end $$;

create or replace function public._pool(p_week timestamptz) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare rev jsonb; pool numeric; used numeric;
begin
  rev := _revenue_bdt(p_week - interval '7 days', p_week);
  pool := floor((rev->>'net_bdt')::numeric * setting_num('payout_pool_pct', 0.40));
  select coalesce(sum(amount_bdt + agency_bdt), 0) into used from payouts where pool_week = p_week and status in ('approved','paid');
  return jsonb_build_object('week_start', p_week, 'revenue_last_week', rev, 'pool_bdt', pool, 'used_bdt', used, 'left_bdt', greatest(pool - used, 0));
end $$;

-- move held credit into withdrawable diamonds once the hold is over
create or replace function public._release_holds(p_user uuid) returns bigint
language plpgsql security definer set search_path = public as $$
declare h diamond_holds; w wallets; amt bigint; total bigint := 0;
begin
  if not exists (select 1 from hosts where user_id = p_user and status = 'active') then return 0; end if;
  for h in select * from diamond_holds where host_id = p_user and status = 'pending' and unlock_at <= now() order by id for update loop
    select * into w from wallets where user_id = p_user for update;
    amt := greatest(least(h.diamonds, w.diamonds - w.wd_diamonds), 0);
    update wallets set wd_diamonds = wd_diamonds + amt where user_id = p_user;
    update diamond_holds set status = 'released', released = amt, released_at = now() where id = h.id;
    total := total + amt;
  end loop;
  return total;
end $$;

-- create a hold for the paid share of a gift; freeze it when something looks wrong
create or replace function public._hold_create(p_sender uuid, p_host uuid, p_event bigint, p_dia bigint) returns void
language plpgsql security definer set search_path = public as $$
declare s profiles; hst profiles; reasons text[] := '{}'; v_bdt numeric := _dia_bdt(p_dia); pair_today numeric; fid bigint; agency_owner uuid;
begin
  select * into s from profiles where id = p_sender;
  select * into hst from profiles where id = p_host;
  select a.owner_id into agency_owner from hosts h join agencies a on a.id = h.agency_id where h.user_id = p_host;
  if _same_phone(p_sender, p_host) then reasons := array_append(reasons, 'same_device'); end if;
  if s.referred_by = p_host or hst.referred_by = p_sender then reasons := array_append(reasons, 'referral_link'); end if;
  if s.role in ('agent','moderator','superintendent','admin') then reasons := array_append(reasons, 'staff_sender'); end if;
  if agency_owner = p_sender then reasons := array_append(reasons, 'agency_owner_sender'); end if;
  if s.created_at > now() - make_interval(days => setting_num('flag_new_sender_days', 3)::int) and v_bdt >= setting_num('flag_new_sender_bdt', 200) then
    reasons := array_append(reasons, 'new_sender');
  end if;
  select coalesce(sum(dh.bdt), 0) + v_bdt into pair_today from diamond_holds dh
   where dh.sender_id = p_sender and dh.host_id = p_host and dh.status <> 'void' and dh.created_at >= date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka';
  if pair_today > setting_num('flag_pair_daily_bdt', 2000) then reasons := array_append(reasons, 'pair_daily_high'); end if;

  if array_length(reasons, 1) > 0 then
    select id into fid from fraud_flags where user_id = p_host and other_id = p_sender and kind = 'gift' and status = 'open' order by id limit 1;
    if fid is null then
      insert into fraud_flags(user_id, other_id, kind, reasons, detail) values (p_host, p_sender, 'gift', reasons, jsonb_build_object('first_event', p_event))
      returning id into fid;
    else
      update fraud_flags set reasons = (select array_agg(distinct r) from unnest(fraud_flags.reasons || reasons) r) where id = fid;
    end if;
  end if;
  insert into diamond_holds(host_id, sender_id, gift_event_id, diamonds, bdt, status, flag_id, unlock_at)
  values (p_host, p_sender, p_event, p_dia, v_bdt, case when fid is null then 'pending' else 'flagged' end, fid,
          now() + make_interval(days => setting_num('hold_days', 14)::int));
end $$;

-- =====================================================================
-- money in: mark what is really paid
-- =====================================================================
create or replace function public.complete_payment(p_id uuid, p_ref text, p_raw jsonb, p_amount numeric default null, p_currency text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare p payments; usd numeric;
begin
  select * into p from payments where id = p_id for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'payment not found'); end if;
  if p.status = 'paid' then return jsonb_build_object('ok', true, 'already', true); end if;
  if p.status <> 'pending' then return jsonb_build_object('ok', false, 'error', 'payment not pending'); end if;
  if p_amount is not null and (round(p_amount, 2) <> p.amount or upper(p_currency) <> upper(p.currency)) then
    update payments set status = 'failed', raw = p_raw where id = p_id;
    return jsonb_build_object('ok', false, 'error', 'amount mismatch');
  end if;
  update payments set status = 'paid', provider_ref = coalesce(p_ref, provider_ref), raw = p_raw, paid_at = now() where id = p_id;
  perform _wallet_add(p.user_id, p.coins, 0, 'topup', p_id::text, jsonb_build_object('provider', p.provider));
  -- only store/gateway money is real money here; 'admin' and 'agent' rows are not
  if p.provider in ('google_play','apple','sslcommerz') then perform _mark_paid(p.user_id, p.coins); end if;
  select c.usd into usd from coin_packs c where c.id = p.pack_id;
  update profiles set lifetime_usd = lifetime_usd + coalesce(usd, 0) where id = p.user_id;
  perform _notify(p.user_id, 'Top-up successful', p.coins || ' coins were added to your wallet', jsonb_build_object('type', 'topup'));
  return jsonb_build_object('ok', true, 'coins', p.coins);
end $$;

-- owner records taka received from an agent; only this creates paid stock
create or replace function public.admin_stock_sale(p_agent uuid, p_coins bigint, p_bdt numeric, p_method text, p_trx text, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare s agent_stock;
begin
  if not is_owner() then raise exception 'only the owner can record agent stock payments'; end if;
  if coalesce(p_coins, 0) <= 0 or coalesce(p_bdt, 0) <= 0 then raise exception 'enter coins and taka'; end if;
  if coalesce(trim(p_trx), '') = '' then raise exception 'transaction ID is required'; end if;
  if not exists (select 1 from profiles where id = p_agent and role in ('agent','admin')) then raise exception 'make this person an agent first'; end if;
  insert into agent_stock_purchases(agent_id, coins, bdt, method, trx_id, note, created_by) values (p_agent, p_coins, p_bdt, p_method, trim(p_trx), p_note, auth.uid());
  insert into agent_stock(agent_id) values (p_agent) on conflict do nothing;
  update agent_stock set coins = coins + p_coins, paid_coins = paid_coins + p_coins where agent_id = p_agent returning * into s;
  insert into coin_transfers(from_id, to_id, coins, diamonds, kind, note) values (auth.uid(), p_agent, p_coins, 0, 'stock', coalesce(p_note, 'paid stock ' || p_bdt || ' BDT'));
  perform _audit('agent_stock_sale', p_agent::text, jsonb_build_object('coins', p_coins, 'bdt', p_bdt, 'trx', p_trx));
  return jsonb_build_object('coins', s.coins, 'paid_coins', s.paid_coins);
end $$;

create or replace function public.agent_sell(p_buyer_public bigint, p_coins bigint, p_method text, p_amount numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); buyer uuid; per_usd numeric := setting_num('coins_per_usd', 500000); s agent_stock; paid bigint;
begin
  if not exists (select 1 from profiles where id = me and role in ('agent','admin')) then raise exception 'agents only'; end if;
  select id into buyer from profiles where public_id = p_buyer_public and deleted_at is null;
  if buyer is null then raise exception 'user not found'; end if;
  if p_coins < 100000 or p_coins > 5000000000 then raise exception 'amount out of range'; end if;
  select * into s from agent_stock where agent_id = me for update;
  if not found or s.coins < p_coins then raise exception 'not enough coin stock'; end if;
  paid := s.paid_coins;
  update agent_stock set coins = coins - p_coins where agent_id = me returning * into s;   -- free stock goes out first (clamp)
  paid := paid - s.paid_coins;
  perform _wallet_add(buyer, p_coins, 0, 'agent_buy', me::text, jsonb_build_object('method', p_method, 'paid', paid));
  perform _mark_paid(buyer, paid);
  update profiles set lifetime_usd = lifetime_usd + round(p_coins / per_usd, 2) where id = buyer;
  insert into agent_sales(agent_id, buyer_id, coins, method, amount_local) values (me, buyer, p_coins, p_method, p_amount);
  perform _notify(buyer, 'Coins received', p_coins || ' coins from a verified coin agent', jsonb_build_object('type', 'topup'));
  return jsonb_build_object('ok', true, 'stock_left', s.coins);
end $$;

create or replace function public.approve_topup(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare o topup_orders; usd numeric; pid uuid; s agent_stock; paid bigint := 0;
begin
  select * into o from topup_orders where id = p_order for update;
  if not found then raise exception 'order not found'; end if;
  if not can_handle_topup(o) then raise exception 'this order is assigned to another agent'; end if;
  if o.status not in ('submitted','awaiting_payment','expired') then raise exception 'this order is already %', o.status; end if;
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
  insert into payments(user_id, provider, pack_id, amount, currency, coins, status, provider_ref, raw, paid_at)
  values (o.user_id, 'agent', o.pack_id, o.amount, o.currency, o.coins, 'paid', o.id::text,
          jsonb_build_object('method', o.method, 'trx_id', o.trx_id, 'sender', o.sender_number, 'agent', o.agent_id, 'kind', o.kind, 'diamonds', o.diamonds), now())
  returning id into pid;
  if o.coins > 0 then
    insert into agent_sales(agent_id, buyer_id, coins, method, amount_local) values (o.agent_id, o.user_id, o.coins, o.method, o.amount);
  end if;
  update topup_orders set status = 'approved', handled_at = now(), handled_by = auth.uid() where id = p_order;
  perform _notify(o.user_id, 'Top-up successful',
    case when o.kind = 'diamonds' then o.diamonds || ' diamonds were added to your wallet' else o.coins || ' coins were added to your wallet' end,
    jsonb_build_object('type', 'topup', 'order', o.id));
  if is_super_admin() and o.agent_id <> auth.uid() then perform _audit('approve_topup', o.id::text, jsonb_build_object('agent', o.agent_id)); end if;
  return jsonb_build_object('ok', true, 'payment', pid);
end $$;

create or replace function public.store_transfer(p_to_public bigint, p_coins bigint, p_diamonds bigint, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); role_ user_role; to_id uuid; c bigint := greatest(coalesce(p_coins, 0), 0); d bigint := greatest(coalesce(p_diamonds, 0), 0);
        s agent_stock; paid bigint := 0;
begin
  select role into role_ from profiles where id = me;
  if role_ not in ('agent','admin') then raise exception 'only agents can send from a store'; end if;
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

-- refunds take the paid coins back and cancel anything the buyer gifted since
create or replace function public.admin_refund_payment(p_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare p payments; take bigint; voided int; released_n int; fid bigint;
begin
  if not is_super_admin() then raise exception 'super admins only'; end if;
  select * into p from payments where id = p_id and status = 'paid' for update;
  if not found then raise exception 'only paid payments can be refunded'; end if;
  select least(coins, p.coins) into take from wallets where user_id = p.user_id for update;
  if take > 0 then perform _wallet_add(p.user_id, -take, 0, 'refund', p_id::text, jsonb_build_object('reason', p_reason)); end if;
  update payments set status = 'refunded', refunded_at = now() where id = p_id;
  update diamond_holds set status = 'void' where sender_id = p.user_id and status in ('pending','flagged') and created_at >= coalesce(p.paid_at, p.created_at);
  get diagnostics voided = row_count;
  select count(*) into released_n from diamond_holds where sender_id = p.user_id and status = 'released' and created_at >= coalesce(p.paid_at, p.created_at);
  insert into fraud_flags(user_id, kind, reasons, detail) values (p.user_id, 'refund', array['payment_refunded'],
    jsonb_build_object('payment', p_id, 'coins_taken', take, 'holds_voided', voided, 'holds_already_released', released_n))
  returning id into fid;
  perform _audit('refund_payment', p_id::text, jsonb_build_object('reason', p_reason, 'coins_taken', take, 'holds_voided', voided));
  return jsonb_build_object('ok', true, 'coins_taken', take, 'holds_voided', voided, 'holds_already_released', released_n, 'flag', fid);
end $$;

-- =====================================================================
-- gifts: same as before, plus the hold for the paid share sent to active hosts
-- =====================================================================
create or replace function public.send_gift(p_room bigint, p_receivers uuid[], p_gift text, p_qty integer)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); g gifts; n int := coalesce(array_length(p_receivers, 1), 0);
  total bigint; per bigint; r uuid; w wallets; rate numeric := setting_num('diamond_rate', 0.5);
  old_lv int; new_lv int; sender_name text; my_vip int; mult int := 0; won bigint := 0; roll double precision; acc numeric := 0; x jsonb;
  paid_before bigint; paid_used bigint; share numeric; wd_rate numeric; dia bigint; elig bigint; ev bigint;
begin
  if me is null then raise exception 'not signed in'; end if;
  if not active_user(me) then raise exception 'account restricted'; end if;
  select * into g from gifts where id = p_gift and active
     and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now());
  if not found then raise exception 'gift unavailable'; end if;
  if p_qty not in (1, 10, 99, 777) or (g.tier = 'exclusive' and p_qty <> 1) then raise exception 'invalid quantity'; end if;
  if n < 1 or n > 17 then raise exception 'invalid receivers'; end if;
  if me = any(p_receivers) then raise exception 'you cannot gift yourself'; end if;
  if (select count(distinct x2) from unnest(p_receivers) x2) <> n then raise exception 'invalid receivers'; end if;
  if g.category = 'vip' then
    select case when vip_until > now() then vip_level else 0 end into my_vip from profiles where id = me;
    if coalesce(my_vip, 0) < greatest(g.min_vip, 1) then raise exception 'This gift needs an active VIP % — buy coins to get VIP premium', greatest(g.min_vip, 1); end if;
  end if;
  if g.category in ('cp', 'friend') then
    foreach r in array p_receivers loop
      if not _related(me, r, g.category) then
        raise exception '% gifts can only be sent to your %', case when g.category = 'cp' then 'CP' else 'Friend' end,
          case when g.category = 'cp' then 'CP partner' else 'close friends or CP' end;
      end if;
    end loop;
  end if;
  per := g.price * p_qty; total := per * n;
  select * into w from wallets where user_id = me for update;
  if w.coins < total then raise exception 'insufficient coins'; end if;
  paid_before := w.paid_coins;
  w := _wallet_add(me, -total, 0, 'gift_sent', p_gift, jsonb_build_object('room', p_room, 'qty', p_qty, 'receivers', p_receivers));
  paid_used := paid_before - w.paid_coins;               -- free coins are spent first
  share := paid_used::numeric / total;
  wd_rate := case when g.category = 'lucky' then setting_num('lucky_wd_rate', 0.10) else rate end;
  select username into sender_name from profiles where id = me;
  foreach r in array p_receivers loop
    if exists (select 1 from blocks where blocker_id = r and blocked_id = me) then raise exception 'a receiver is unavailable'; end if;
    dia := floor(per * rate)::bigint;
    perform _wallet_add(r, 0, dia, 'gift_received', p_gift, jsonb_build_object('from', me, 'room', p_room, 'qty', p_qty));
    update profiles set charm_xp = charm_xp + per where id = r;
    insert into gift_events(room_id, sender_id, receiver_id, gift_id, qty, total) values (p_room, me, r, p_gift, p_qty, per) returning id into ev;
    if share > 0 and exists (select 1 from hosts where user_id = r and status = 'active') then
      elig := least(dia, floor(per * share * wd_rate)::bigint);
      if elig > 0 then perform _hold_create(me, r, ev, elig); end if;
    end if;
    perform _notify(r, sender_name || ' sent you ' || g.name || ' x' || p_qty, 'You earned ' || dia || ' diamonds', jsonb_build_object('type', 'gift', 'room', p_room));
  end loop;
  if p_room is not null then
    insert into room_messages(room_id, user_id, kind, body)
    values (p_room, me, 'system', left('sent 🎁 ' || g.name || ' x' || p_qty || ' to '
      || case when n = 1 then coalesce((select username from profiles where id = p_receivers[1]), 'someone') else n || ' people' end, 200));
  end if;
  if g.category = 'lucky' then
    roll := _rand();
    for x in select * from jsonb_array_elements(setting_json('lucky_gift_table', '[]')) order by (value->>0)::numeric desc loop
      acc := acc + (x->>1)::numeric;
      if roll < acc then mult := (x->>0)::int; exit; end if;
    end loop;
    if mult > 0 then
      won := total * mult;
      perform _wallet_add(me, won, 0, 'lucky_gift_win', p_gift, jsonb_build_object('room', p_room, 'mult', mult));   -- free coins
      if p_room is not null and mult >= 10 then
        insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'won x' || mult || ' (' || won || ' coins) with a lucky gift 🍀');
      end if;
    end if;
  end if;
  select wealth_level into old_lv from profiles where id = me;
  update profiles set wealth_xp = wealth_xp + total, wealth_level = level_for(wealth_xp + total) where id = me
   returning wealth_level into new_lv;
  if p_room is not null then update rooms set score_today = score_today + total where id = p_room; end if;
  return jsonb_build_object('coins', w.coins + won, 'total', total, 'level', new_lv, 'level_up', new_lv > old_lv,
                            'lucky_mult', mult, 'lucky_win', won);
end $$;

-- =====================================================================
-- hosts
-- =====================================================================
create or replace function public.host_apply(p_method text, p_account text, p_name text, p_agency bigint default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); h hosts;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if p_method is null or not (coalesce(setting('withdraw_methods'), '["bkash","nagad","rocket"]'::jsonb) ? p_method) then raise exception 'choose a payout method'; end if;
  if coalesce(trim(p_account), '') !~ '^[0-9+]{8,20}$' then raise exception 'enter a valid account number'; end if;
  if coalesce(trim(p_name), '') = '' then raise exception 'enter the account holder name'; end if;
  if p_agency is not null and not exists (select 1 from agencies where id = p_agency) then raise exception 'agency not found'; end if;
  select * into h from hosts where user_id = me for update;
  if found and h.status = 'active' then raise exception 'you are already a host. Ask support to change your payout number'; end if;
  if found and h.status = 'suspended' then raise exception 'your host account is suspended'; end if;
  insert into hosts(user_id, agency_id, status, pay_method, pay_account, pay_name)
  values (me, p_agency, 'pending', p_method, trim(p_account), trim(p_name))
  on conflict (user_id) do update set agency_id = excluded.agency_id, status = 'pending', pay_method = excluded.pay_method,
     pay_account = excluded.pay_account, pay_name = excluded.pay_name, note = null;
  perform _notify_owners('New host application', (select username from profiles where id = me) || ' applied to be a host', jsonb_build_object('type', 'host_apply', 'user', me));
  return jsonb_build_object('ok', true, 'status', 'pending', 'verified', (select verified from profiles where id = me));
exception when unique_violation then raise exception 'this payout number is already used by another host';
end $$;

create or replace function public.admin_host_decide(p_user uuid, p_approve boolean, p_weekly_max numeric default null, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare h hosts; pr profiles;
begin
  if not is_finance() then raise exception 'admin or superintendent only'; end if;
  if p_user = auth.uid() then raise exception 'you cannot approve yourself'; end if;
  select * into h from hosts where user_id = p_user for update;
  if not found then raise exception 'no host application'; end if;
  select * into pr from profiles where id = p_user;
  if p_approve then
    if not coalesce(pr.verified, false) then raise exception 'verify this person''s ID first'; end if;
    if h.pay_account is null then raise exception 'host has no payout number'; end if;
    if not is_owner() and (pr.referred_by = auth.uid() or _same_phone(auth.uid(), p_user)
        or exists (select 1 from agencies a where a.id = h.agency_id and a.owner_id = auth.uid())) then
      raise exception 'this person is linked to you — ask the owner';
    end if;
    if p_weekly_max is not null and p_weekly_max > setting_num('host_weekly_max_bdt', 3000) and not is_owner() then
      raise exception 'only the owner can set a limit above the default';
    end if;
  end if;
  update hosts set status = case when p_approve then 'active' else 'rejected' end, weekly_max_bdt = coalesce(p_weekly_max, weekly_max_bdt),
         approved_by = auth.uid(), approved_at = now(), note = p_note where user_id = p_user;
  if p_approve then update profiles set role = 'host' where id = p_user and role = 'user'; end if;
  perform _notify(p_user, case when p_approve then 'You are now a host 🎙' else 'Host application not approved' end,
    case when p_approve then 'Gifts bought with real coins now count toward your withdrawable earnings.' else coalesce(p_note, 'Contact support for details.') end,
    jsonb_build_object('type', 'host'));
  perform _audit(case when p_approve then 'host_approve' else 'host_reject' end, p_user::text, jsonb_build_object('weekly_max', p_weekly_max, 'note', p_note));
  return jsonb_build_object('ok', true);
end $$;

-- owner-only: change limit, payout number, suspend or reactivate
create or replace function public.admin_host_update(p_user uuid, p_status text default null, p_weekly_max numeric default null,
  p_method text default null, p_account text default null, p_name text default null, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if p_status = 'suspended' and is_finance() then
    update hosts set status = 'suspended', note = coalesce(p_note, note) where user_id = p_user;
    perform _audit('host_suspend', p_user::text, jsonb_build_object('note', p_note));
    return jsonb_build_object('ok', true);
  end if;
  if not is_owner() then raise exception 'only the owner can change limits or payout numbers'; end if;
  if p_status is not null and p_status not in ('active','suspended','rejected') then raise exception 'bad status'; end if;
  update hosts set status = coalesce(p_status, status), weekly_max_bdt = coalesce(p_weekly_max, weekly_max_bdt),
         pay_method = coalesce(p_method, pay_method), pay_account = coalesce(nullif(trim(p_account), ''), pay_account),
         pay_name = coalesce(nullif(trim(p_name), ''), pay_name), note = coalesce(p_note, note)
   where user_id = p_user;
  if not found then raise exception 'host not found'; end if;
  perform _audit('host_update', p_user::text, jsonb_build_object('status', p_status, 'weekly_max', p_weekly_max, 'account', p_account));
  return jsonb_build_object('ok', true);
exception when unique_violation then raise exception 'this payout number is already used by another host';
end $$;

create or replace function public.admin_hosts(p_status text default 'pending') returns jsonb
language sql stable security definer set search_path = public as $$
  select case when not is_finance() then null else coalesce(jsonb_agg(jsonb_build_object(
    'user_id', h.user_id, 'username', p.username, 'public_id', p.public_id, 'verified', p.verified, 'status', h.status,
    'agency_id', h.agency_id, 'weekly_max_bdt', coalesce(h.weekly_max_bdt, setting_num('host_weekly_max_bdt', 3000)),
    'pay_method', h.pay_method, 'pay_account', h.pay_account, 'pay_name', h.pay_name, 'joined_at', h.joined_at, 'note', h.note,
    'linked_to_me', p.referred_by = auth.uid() or _same_phone(auth.uid(), h.user_id),
    'shared_phone_accounts', (select count(distinct d2.user_id) - 1 from user_devices d1 join user_devices d2 on d2.device_id = d1.device_id where d1.user_id = h.user_id))
    order by h.joined_at), '[]') end
  from hosts h join profiles p on p.id = h.user_id where h.status = p_status
$$;

-- =====================================================================
-- withdraw: checks, wallet screen, request
-- =====================================================================
create or replace function public._host_checks(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare pr profiles; h hosts; w wallets; res jsonb := '[]'; wk timestamptz := _salary_week(now());
        mn numeric := setting_num('withdraw_min_bdt', 500); mx numeric; used numeric; ready numeric;
        days int := setting_num('withdraw_min_account_days', 7)::int;
begin
  select * into pr from profiles where id = p_user;
  select * into h from hosts where user_id = p_user;
  select * into w from wallets where user_id = p_user;
  mx := coalesce(h.weekly_max_bdt, setting_num('host_weekly_max_bdt', 3000));
  select coalesce(sum(amount_bdt), 0) into used from payouts where user_id = p_user and week_start = wk and status <> 'rejected';
  ready := _dia_bdt(coalesce(w.wd_diamonds, 0));
  res := res || jsonb_build_object('key', 'enabled', 'label', 'Withdrawals are open', 'ok', coalesce(setting('withdraw_enabled'), 'false'::jsonb) = 'true'::jsonb);
  res := res || jsonb_build_object('key', 'host', 'label', 'Approved host', 'ok', coalesce(h.status, '') = 'active');
  res := res || jsonb_build_object('key', 'active', 'label', 'Account in good standing', 'ok', pr.deleted_at is null and (pr.banned_until is null or pr.banned_until < now()));
  res := res || jsonb_build_object('key', 'verified', 'label', 'Identity verified', 'ok', coalesce(pr.verified, false));
  res := res || jsonb_build_object('key', 'age', 'label', 'Account at least ' || days || ' days old', 'ok', pr.created_at <= now() - make_interval(days => days));
  res := res || jsonb_build_object('key', 'review', 'label', 'No earnings under review',
           'ok', not exists (select 1 from fraud_flags where user_id = p_user and status = 'open'));
  res := res || jsonb_build_object('key', 'pending', 'label', 'No other withdrawal in progress',
           'ok', not exists (select 1 from payouts where user_id = p_user and status in ('pending','approved')));
  res := res || jsonb_build_object('key', 'week', 'label', 'One withdrawal per week',
           'ok', not exists (select 1 from payouts where user_id = p_user and week_start = wk and status <> 'rejected'));
  res := res || jsonb_build_object('key', 'balance', 'label', 'At least ৳' || mn || ' ready', 'ok', ready >= mn);
  res := res || jsonb_build_object('key', 'limit', 'label', 'Weekly limit not reached', 'ok', mx - used >= mn);
  return res;
end $$;

create or replace function public.host_wallet() returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); h hosts; w wallets; checks jsonb; wk timestamptz := _salary_week(now());
        hold_d bigint; flagged_d bigint; next_at timestamptz; used numeric; mx numeric;
begin
  if me is null then raise exception 'sign in first'; end if;
  perform _release_holds(me);
  select * into h from hosts where user_id = me;
  select * into w from wallets where user_id = me;
  select coalesce(sum(diamonds) filter (where status = 'pending'), 0), coalesce(sum(diamonds) filter (where status = 'flagged'), 0),
         min(unlock_at) filter (where status = 'pending')
    into hold_d, flagged_d, next_at from diamond_holds where host_id = me and status in ('pending','flagged');
  select coalesce(sum(amount_bdt), 0) into used from payouts where user_id = me and week_start = wk and status <> 'rejected';
  mx := coalesce(h.weekly_max_bdt, setting_num('host_weekly_max_bdt', 3000));
  checks := _host_checks(me);
  return jsonb_build_object(
    'is_host', h.user_id is not null, 'host_status', h.status,
    'ready_bdt', _dia_bdt(w.wd_diamonds), 'ready_diamonds', w.wd_diamonds,
    'hold_bdt', _dia_bdt(hold_d + flagged_d), 'hold_diamonds', hold_d + flagged_d, 'next_unlock_at', next_at,
    'under_review', flagged_d > 0,
    'store_diamonds', greatest(w.diamonds - w.wd_diamonds - hold_d - flagged_d, 0),
    'diamonds', w.diamonds,
    'week_limit_bdt', mx, 'week_used_bdt', used, 'min_bdt', setting_num('withdraw_min_bdt', 500),
    'max_now_bdt', greatest(least(mx - used, _dia_bdt(w.wd_diamonds)), 0),
    'pay_method', h.pay_method, 'pay_account', case when h.pay_account is null then null else left(h.pay_account, 3) || '•••••' || right(h.pay_account, 2) end,
    'payout_day', setting('payout_day'),
    'can_withdraw', not exists (select 1 from jsonb_array_elements(checks) c where (c->>'ok')::boolean is not true),
    'checks', checks,
    'requests', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'bdt', amount_bdt, 'status', status, 'created_at', created_at,
                     'processed_at', processed_at, 'note', case when status = 'rejected' then note end, 'ref', paid_ref) order by id desc)
                 from (select * from payouts where user_id = me order by id desc limit 10) p), '[]'));
end $$;

-- the old screen keeps working
create or replace function public.withdraw_status() returns jsonb language plpgsql security definer set search_path = public as $$
declare hw jsonb := host_wallet(); room numeric;
begin
  room := least((hw->>'week_limit_bdt')::numeric - (hw->>'week_used_bdt')::numeric, (hw->>'ready_bdt')::numeric);
  return hw || jsonb_build_object(
    'diamonds', (hw->>'ready_diamonds')::bigint,            -- older app: only withdrawable diamonds
    'min', _bdt_dia(setting_num('withdraw_min_bdt', 500)),
    'daily_max', _bdt_dia((hw->>'week_limit_bdt')::numeric), 'used_today', _bdt_dia((hw->>'week_used_bdt')::numeric),
    'diamonds_per_usd', setting_num('diamonds_per_usd', 625000), 'usd_to_bdt', setting_num('usd_to_bdt', 122), 'fee_pct', 0,
    'methods', case when hw->>'pay_method' is null then '[]'::jsonb else jsonb_build_array(hw->>'pay_method') end,
    'can', (hw->>'can_withdraw')::boolean and room >= setting_num('withdraw_min_bdt', 500));
end $$;

create or replace function public.host_withdraw(p_bdt numeric) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); h hosts; w wallets; checks jsonb; bad text; wk timestamptz := _salary_week(now());
        amt numeric := floor(coalesce(p_bdt, 0)); d bigint; mx numeric; used numeric; ag agencies; ag_bdt numeric := 0; p payouts;
begin
  if me is null then raise exception 'sign in first'; end if;
  perform _release_holds(me);
  select * into h from hosts where user_id = me for update;
  checks := _host_checks(me);
  select c->>'label' into bad from jsonb_array_elements(checks) c where (c->>'ok')::boolean is not true limit 1;
  if bad is not null then raise exception 'Cannot withdraw yet: %', bad; end if;
  if amt < setting_num('withdraw_min_bdt', 500) then raise exception 'minimum is ৳%', setting_num('withdraw_min_bdt', 500); end if;
  mx := coalesce(h.weekly_max_bdt, setting_num('host_weekly_max_bdt', 3000));
  select coalesce(sum(amount_bdt), 0) into used from payouts where user_id = me and week_start = wk and status <> 'rejected';
  if amt > mx - used then raise exception 'weekly limit: you can withdraw up to ৳% this week', greatest(mx - used, 0); end if;
  d := _bdt_dia(amt);
  select * into w from wallets where user_id = me for update;
  if d > w.wd_diamonds then raise exception 'you have ৳% ready to withdraw', _dia_bdt(w.wd_diamonds); end if;
  if h.agency_id is not null then
    select * into ag from agencies where id = h.agency_id;
    if ag.owner_id is distinct from me then ag_bdt := round(amt * least(greatest(ag.commission_pct, 0), 50) / 100.0, 2); end if;
  end if;
  perform _wallet_add(me, 0, -d, 'payout', 'request', jsonb_build_object('bdt', amt));
  insert into payouts(user_id, diamonds, amount_usd, amount_bdt, method, account, holder_name, week_start, agency_id, agency_bdt, rate)
  values (me, d, round(amt / setting_num('usd_to_bdt', 122), 2), amt, h.pay_method, h.pay_account, h.pay_name, wk, h.agency_id, ag_bdt,
          jsonb_build_object('diamonds_per_usd', setting_num('diamonds_per_usd', 625000), 'usd_to_bdt', setting_num('usd_to_bdt', 122)))
  returning * into p;
  perform _notify_owners('Withdrawal request', (select username from profiles where id = me) || ' asked for ৳' || amt, jsonb_build_object('type', 'payout', 'id', p.id));
  return jsonb_build_object('ok', true, 'id', p.id, 'bdt', amt, 'diamonds', d);
exception when unique_violation then raise exception 'you already asked for a withdrawal this week';
end $$;

-- old app calls: amount in diamonds, account fields ignored (payout number is locked on the host)
create or replace function public.request_withdrawal(p_diamonds bigint, p_method text, p_account text, p_name text default null)
returns payouts language plpgsql security definer set search_path = public as $$
declare r jsonb; p payouts;
begin
  r := host_withdraw(floor(_dia_bdt(p_diamonds)));
  select * into p from payouts where id = (r->>'id')::bigint;
  return p;
end $$;
create or replace function public.request_payout(p_diamonds bigint, p_method text, p_account text)
returns payouts language sql security definer set search_path = public as $$ select * from request_withdrawal(p_diamonds, p_method, p_account, null) $$;

-- =====================================================================
-- staff: approve / pay / reject inside the weekly pool
-- =====================================================================
create or replace function public.admin_update_payout(p_id bigint, p_status text, p_note text default null, p_ref text default null)
returns void language plpgsql security definer set search_path = public as $$
declare p payouts; wk timestamptz := _salary_week(now()); pool jsonb; pr profiles;
begin
  if not is_finance() then raise exception 'admin or superintendent only'; end if;
  if p_status not in ('approved','paid','rejected') then raise exception 'bad status'; end if;
  select * into p from payouts where id = p_id for update;
  if not found then raise exception 'not found'; end if;
  if p.status in ('paid','rejected') then raise exception 'already closed'; end if;
  if p.status = 'approved' and p_status = 'approved' then raise exception 'already approved'; end if;
  if p.user_id = auth.uid() then raise exception 'you cannot handle your own withdrawal'; end if;

  if p_status in ('approved','paid') then
    select * into pr from profiles where id = p.user_id;
    if not is_owner() then
      if p.amount_bdt > setting_num('payout_owner_bdt', 2000) then raise exception 'withdrawals above ৳% need the owner', setting_num('payout_owner_bdt', 2000); end if;
      if pr.referred_by = auth.uid() or _same_phone(auth.uid(), p.user_id)
         or exists (select 1 from agencies a where a.id = p.agency_id and a.owner_id = auth.uid()) then
        raise exception 'this host is linked to you — ask the owner';
      end if;
    end if;
    if not active_user(p.user_id) then raise exception 'this account is banned or deleted'; end if;
    if exists (select 1 from fraud_flags where user_id = p.user_id and status = 'open') then raise exception 'this host has earnings under review — resolve the flag first'; end if;
    if p_status = 'paid' and coalesce(trim(p_ref), '') = '' then raise exception 'enter the bKash/Nagad transaction ID'; end if;
    if p.status = 'pending' then
      -- the pool check: lock the week so two staff cannot both spend the last taka
      insert into payout_weeks(week_start) values (wk) on conflict do nothing;
      perform 1 from payout_weeks where week_start = wk for update;
      pool := _pool(wk);
      if p.amount_bdt + p.agency_bdt > (pool->>'left_bdt')::numeric then
        raise exception 'not enough in this week''s payout pool (৳% left). It stays pending for next week.', pool->>'left_bdt';
      end if;
      update payouts set pool_week = wk where id = p_id;
    end if;
  end if;

  update payouts set status = p_status, processed_at = now(), processed_by = auth.uid(),
         note = coalesce(nullif(p_note, ''), note), paid_ref = coalesce(nullif(trim(p_ref), ''), paid_ref)
   where id = p_id;
  if p_status = 'rejected' then perform _wallet_add(p.user_id, 0, p.diamonds, 'payout', 'refund', jsonb_build_object('payout', p_id)); end if;
  perform _notify(p.user_id,
    case p_status when 'paid' then 'Withdrawal sent 💸' when 'approved' then 'Withdrawal approved' else 'Withdrawal rejected' end,
    case p_status when 'rejected' then coalesce(nullif(p_note, ''), 'Your diamonds were returned.')
         else p.amount_bdt || ' BDT via ' || p.method || case when coalesce(p_ref, '') <> '' then ' · ref ' || p_ref else '' end end,
    jsonb_build_object('type', 'payout', 'id', p_id));
  perform _audit('payout_' || p_status, p_id::text, jsonb_build_object('note', p_note, 'ref', p_ref, 'bdt', p.amount_bdt));
end $$;

create or replace function public.admin_process_payout(p_id bigint, p_status text) returns void
language sql security definer set search_path = public as $$ select admin_update_payout(p_id, p_status, null, null) $$;

create or replace function public.admin_payout_summary() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare wk timestamptz := _salary_week(now());
begin
  if not is_finance() then raise exception 'admin or superintendent only'; end if;
  return _pool(wk) || jsonb_build_object(
    'pending', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'user_id', p.user_id, 'username', pr.username, 'public_id', pr.public_id,
        'bdt', p.amount_bdt, 'agency_bdt', p.agency_bdt, 'method', p.method, 'account', p.account, 'name', p.holder_name, 'status', p.status,
        'created_at', p.created_at, 'open_flags', (select count(*) from fraud_flags f where f.user_id = p.user_id and f.status = 'open'),
        'top_senders', (select jsonb_agg(t) from (select sp.username, sp.public_id, sum(dh.bdt) bdt from diamond_holds dh join profiles sp on sp.id = dh.sender_id
                          where dh.host_id = p.user_id and dh.status = 'released' group by sp.username, sp.public_id order by 3 desc limit 5) t))
        order by p.id) from payouts p join profiles pr on pr.id = p.user_id where p.status in ('pending','approved')), '[]'),
    'agencies_due', coalesce((select jsonb_agg(jsonb_build_object('agency_id', a.id, 'name', a.name, 'bdt', s.bdt)) from agencies a
        join (select agency_id, sum(agency_bdt) bdt from payouts where status = 'paid' and pool_week = wk and agency_bdt > 0 group by agency_id) s on s.agency_id = a.id), '[]'),
    'open_flags', (select count(*) from fraud_flags where status = 'open'),
    'pending_hosts', (select count(*) from hosts where status = 'pending'));
end $$;

create or replace function public.admin_flags(p_status text default 'open') returns jsonb
language sql stable security definer set search_path = public as $$
  select case when not is_finance() then null else coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'kind', f.kind, 'reasons', f.reasons, 'status', f.status,
     'user', jsonb_build_object('id', f.user_id, 'username', u.username, 'public_id', u.public_id),
     'other', jsonb_build_object('id', f.other_id, 'username', o.username, 'public_id', o.public_id),
     'frozen_bdt', (select coalesce(sum(bdt), 0) from diamond_holds where flag_id = f.id and status = 'flagged'),
     'detail', f.detail, 'created_at', f.created_at) order by f.id desc), '[]') end
  from fraud_flags f left join profiles u on u.id = f.user_id left join profiles o on o.id = f.other_id where f.status = p_status
$$;

-- clear = the gifts were fine (holds continue their 14 days); confirm = fraud (holds cancelled, host suspended)
create or replace function public.admin_flag_resolve(p_id bigint, p_confirm boolean, p_note text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare f fraud_flags; n int;
begin
  if not is_finance() then raise exception 'admin or superintendent only'; end if;
  select * into f from fraud_flags where id = p_id and status = 'open' for update;
  if not found then raise exception 'flag not open'; end if;
  if f.user_id = auth.uid() or f.other_id = auth.uid() then raise exception 'you are part of this flag — ask the owner'; end if;
  if not p_confirm and not is_owner() and (_same_phone(auth.uid(), f.user_id) or _same_phone(auth.uid(), f.other_id)) then
    raise exception 'this flag is linked to you — ask the owner';
  end if;
  if p_confirm then
    update diamond_holds set status = 'void' where flag_id = p_id and status = 'flagged';
    get diagnostics n = row_count;
    if f.kind = 'gift' then update hosts set status = 'suspended', note = coalesce(p_note, 'fraud confirmed') where user_id = f.user_id; end if;
  else
    update diamond_holds set status = 'pending' where flag_id = p_id and status = 'flagged';
    get diagnostics n = row_count;
  end if;
  update fraud_flags set status = case when p_confirm then 'confirmed' else 'cleared' end, resolved_by = auth.uid(), resolved_at = now(), note = p_note where id = p_id;
  perform _audit(case when p_confirm then 'flag_confirm' else 'flag_clear' end, p_id::text, jsonb_build_object('holds', n, 'note', p_note));
  return jsonb_build_object('ok', true, 'holds', n);
end $$;

-- =====================================================================
-- permissions: internals are never callable from the app
-- =====================================================================
revoke execute on function public._wallet_clamp(), public._stock_clamp(), public._dia_bdt(bigint), public._bdt_dia(numeric),
  public._wallet_add(uuid, bigint, bigint, text, text, jsonb), public._mark_paid(uuid, bigint),
  public._revenue_bdt(timestamptz, timestamptz), public._pool(timestamptz), public._release_holds(uuid),
  public._hold_create(uuid, uuid, bigint, bigint), public._host_checks(uuid),
  public.complete_payment(uuid, text, jsonb, numeric, text)
  from public, anon, authenticated;
revoke execute on function public.admin_stock_sale(uuid, bigint, numeric, text, text, text), public.agent_sell(bigint, bigint, text, numeric),
  public.approve_topup(uuid), public.store_transfer(bigint, bigint, bigint, text), public.admin_refund_payment(uuid, text),
  public.send_gift(bigint, uuid[], text, integer), public.host_apply(text, text, text, bigint), public.admin_host_decide(uuid, boolean, numeric, text),
  public.admin_host_update(uuid, text, numeric, text, text, text, text), public.host_wallet(), public.withdraw_status(), public.host_withdraw(numeric),
  public.request_withdrawal(bigint, text, text, text), public.request_payout(bigint, text, text), public.admin_update_payout(bigint, text, text, text),
  public.admin_process_payout(bigint, text), public.admin_payout_summary(), public.admin_flags(text), public.admin_flag_resolve(bigint, boolean, text), public.admin_hosts(text)
  from public, anon;
grant execute on function public.admin_stock_sale(uuid, bigint, numeric, text, text, text), public.agent_sell(bigint, bigint, text, numeric),
  public.approve_topup(uuid), public.store_transfer(bigint, bigint, bigint, text), public.admin_refund_payment(uuid, text),
  public.send_gift(bigint, uuid[], text, integer), public.host_apply(text, text, text, bigint), public.admin_host_decide(uuid, boolean, numeric, text),
  public.admin_host_update(uuid, text, numeric, text, text, text, text), public.host_wallet(), public.withdraw_status(), public.host_withdraw(numeric),
  public.request_withdrawal(bigint, text, text, text), public.request_payout(bigint, text, text), public.admin_update_payout(bigint, text, text, text),
  public.admin_process_payout(bigint, text), public.admin_payout_summary(), public.admin_flags(text), public.admin_flag_resolve(bigint, boolean, text), public.admin_hosts(text)
  to authenticated;
