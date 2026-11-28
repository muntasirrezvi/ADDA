-- Staff roles and the referral programme.
--  admin           everything
--  superintendent  manages moderators and agents, sees finance and management (no settings, no free coins)
--  moderator       management only: people, rooms, reports, reels, verifications
--  agent           finance only: their store, top-ups and transfers
-- Referrals: people who join with your code and buy coins earn you 10% of what they paid, in taka, paid by hand.

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role in ('admin', 'superintendent', 'moderator'))
$$;

create or replace function public.is_finance() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role in ('admin', 'superintendent'))
$$;

create or replace function public.is_superintendent() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role in ('admin', 'superintendent'))
$$;
grant execute on function public.is_finance(), public.is_superintendent() to authenticated, anon;

-- money tables: moderators no longer see them
alter policy wallets_read on public.wallets using (user_id = auth.uid() or public.is_finance());
alter policy tx_read on public.transactions using (user_id = auth.uid() or public.is_finance());
alter policy payments_read on public.payments using (user_id = auth.uid() or public.is_finance());
alter policy payouts_read on public.payouts using (user_id = auth.uid() or public.is_finance());
alter policy stock_read on public.agent_stock using (agent_id = auth.uid() or public.is_finance());
alter policy sales_read on public.agent_sales using (agent_id = auth.uid() or buyer_id = auth.uid() or public.is_finance());
alter policy topup_read on public.topup_orders using (user_id = auth.uid() or agent_id = auth.uid() or public.is_finance());
alter policy payacc_read on public.agent_pay_accounts using (agent_id = auth.uid() or public.is_finance());
alter policy transfers_read on public.coin_transfers using (from_id = auth.uid() or to_id = auth.uid() or public.is_finance());

-- admin sets any role; a superintendent hires and removes moderators, agents and hosts
create or replace function public.admin_set_role(p_user uuid, p_role public.user_role)
returns void language plpgsql security definer set search_path = public as $$
declare cur public.user_role;
begin
  select role into cur from profiles where id = p_user;
  if not is_super_admin() then
    if not is_superintendent() then raise exception 'only the admin or a superintendent can change roles'; end if;
    if cur in ('admin', 'superintendent') or p_role in ('admin', 'superintendent') then
      raise exception 'only the admin can make or change superintendents and admins';
    end if;
  end if;
  if p_user = auth.uid() and p_role <> cur then raise exception 'you cannot change your own role'; end if;
  update profiles set role = p_role where id = p_user;
  if p_role = 'agent' then insert into agent_stock(agent_id) values (p_user) on conflict do nothing; end if;
  if p_role = 'host' then insert into hosts(user_id) values (p_user) on conflict do nothing; end if;
  perform _audit('set_role', p_user::text, jsonb_build_object('role', p_role, 'was', cur));
end $$;

-- staff list for the console
create or replace function public.admin_staff()
returns jsonb language sql stable security definer set search_path = public as $$
  select case when not is_admin() then '[]'::jsonb else coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'public_id', p.public_id,
           'username', p.username, 'role', p.role, 'avatar_url', p.avatar_url, 'created_at', p.created_at) order by
           array_position(array['admin','superintendent','moderator','agent','host']::text[], p.role::text), p.username)
     from profiles p where p.role in ('admin', 'superintendent', 'moderator', 'agent', 'host') and p.deleted_at is null), '[]'::jsonb) end
$$;

-- =====================================================================  referrals
insert into public.app_settings(key, value) values
  ('referral_pct', '0.10'),
  ('coin_bdt_rate', '0.00004')   -- 15M coins = 600 taka; used when a purchase has no taka price
on conflict (key) do nothing;

alter table public.profiles add column if not exists referred_by uuid references public.profiles(id) on delete set null;
alter table public.profiles add column if not exists referred_at timestamptz;

create table if not exists public.referral_earnings (
  id bigint generated always as identity primary key,
  referrer_id uuid not null references public.profiles(id) on delete cascade,
  buyer_id uuid not null references public.profiles(id) on delete cascade,
  tx_id bigint,
  coins bigint not null,
  paid_bdt numeric(12, 2) not null,
  bdt numeric(12, 2) not null,
  status text not null default 'pending' check (status in ('pending', 'paid', 'void')),
  created_at timestamptz not null default now(),
  paid_at timestamptz,
  paid_by uuid references public.profiles(id) on delete set null,
  note text
);
create index if not exists referral_earnings_ref_idx on public.referral_earnings(referrer_id, status, id desc);
alter table public.referral_earnings enable row level security;
do $$ begin
  create policy referral_read on public.referral_earnings for select to authenticated using (referrer_id = auth.uid() or public.is_finance());
exception when duplicate_object then null; end $$;
revoke all on public.referral_earnings from anon, authenticated;
grant select on public.referral_earnings to authenticated;

-- link a new account to whoever invited them (code = the inviter's ID number)
create or replace function public._apply_referral(p_user uuid, p_code text)
returns boolean language plpgsql security definer set search_path = public as $$
declare ref uuid;
begin
  if p_code is null or trim(p_code) !~ '^[0-9]{4,12}$' then return false; end if;
  select id into ref from profiles where public_id = trim(p_code)::bigint and deleted_at is null;
  if ref is null or ref = p_user then return false; end if;
  update profiles set referred_by = ref, referred_at = now() where id = p_user and referred_by is null;
  if found then
    perform _notify(ref, 'New referral 🎉', (select username from profiles where id = p_user) || ' joined Adda with your code. You earn 10% of everything they buy.',
                    jsonb_build_object('type', 'referral'));
  end if;
  return found;
end $$;

-- typed after sign-up (within 7 days)
create or replace function public.set_referrer(p_code text)
returns void language plpgsql security definer set search_path = public as $$
declare me profiles;
begin
  select * into me from profiles where id = auth.uid();
  if me.referred_by is not null then raise exception 'You already have a referrer'; end if;
  if me.created_at < now() - interval '7 days' then raise exception 'Referral codes can only be added in your first 7 days'; end if;
  if exists (select 1 from transactions where user_id = me.id and coins > 0 and kind in ('topup', 'agent_buy', 'store_transfer')) then
    raise exception 'Referral codes must be added before your first purchase';
  end if;
  if not _apply_referral(me.id, p_code) then raise exception 'That referral code is not valid'; end if;
end $$;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  uname text := left(coalesce(nullif(trim(new.raw_user_meta_data->>'username'), ''), 'user' || substr(replace(new.id::text, '-', ''), 1, 8)), 20);
  bonus bigint := setting_num('welcome_bonus', 0)::bigint;
begin
  if char_length(uname) < 3 then uname := uname || '_' || substr(replace(new.id::text, '-', ''), 1, 4); end if;
  insert into profiles(id, username, country) values (new.id, uname, new.raw_user_meta_data->>'country');
  insert into profile_private(user_id, email, phone) values (new.id, new.email, coalesce(nullif(new.phone, ''), new.raw_user_meta_data->>'phone'));
  insert into wallets(user_id, coins) values (new.id, bonus);
  if bonus > 0 then
    insert into transactions(user_id, kind, coins, ref) values (new.id, 'reward', bonus, 'welcome');
  end if;
  perform _apply_referral(new.id, new.raw_user_meta_data->>'ref');
  return new;
end $$;

-- purchases: VIP + referral commission
create or replace function public._tx_hooks() returns trigger
language plpgsql security definer set search_path = public as $$
declare rid bigint; amt bigint := -new.coins; lvl int; days int; ref uuid; paid numeric; o topup_orders;
begin
  if new.kind in ('gift_sent', 'game_bet', 'party_stake') and amt > 0 then
    rid := nullif(new.meta->>'room', '')::bigint;
    if rid is null and new.kind <> 'gift_sent' then rid := _my_room(new.user_id); end if;
    if rid is not null and exists (select 1 from rooms where id = rid) then
      insert into room_contrib(room_id, user_id, day, gifts, games)
      values (rid, new.user_id, _game_day(), case when new.kind = 'gift_sent' then amt else 0 end, case when new.kind = 'gift_sent' then 0 else amt end)
      on conflict (room_id, day, user_id) do update
        set gifts = room_contrib.gifts + excluded.gifts, games = room_contrib.games + excluded.games;
    end if;
  elsif new.coins > 0 and (new.kind in ('topup', 'agent_buy') or new.kind = 'store_transfer') then
    update profiles set vip_coins = vip_coins + new.coins, vip_level = vip_for(vip_coins + new.coins) where id = new.user_id
      returning vip_level, referred_by into lvl, ref;
    days := _vip_days(new.coins);
    if days > 0 then
      days := days + floor(coalesce(lvl, 0) / 2.0)::int;
      update profiles set vip_until = greatest(coalesce(vip_until, now()), now()) + make_interval(days => days) where id = new.user_id;
      perform _notify(new.user_id, 'VIP ' || greatest(lvl, 1) || ' premium active 👑',
        'You got ' || days || ' days of premium: see who visited your profile, VIP gifts and your VIP badge.', jsonb_build_object('type', 'vip'));
    end if;
    -- referral commission, in taka
    if ref is not null and ref <> new.user_id then
      paid := null;
      if new.kind = 'topup' and new.ref ~ '^[0-9a-f-]{36}$' then
        select * into o from topup_orders where id = new.ref::uuid;
        if found and o.currency = 'BDT' then paid := o.amount; end if;
      end if;
      paid := coalesce(paid, round(new.coins * setting_num('coin_bdt_rate', 0.00004), 2));
      insert into referral_earnings(referrer_id, buyer_id, tx_id, coins, paid_bdt, bdt)
      values (ref, new.user_id, new.id, new.coins, paid, round(paid * setting_num('referral_pct', 0.10), 2));
    end if;
  end if;
  return new;
end $$;

-- my code, my people, my earnings
create or replace function public.my_referrals()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'code', (select public_id from profiles where id = auth.uid()),
    'pct', setting_num('referral_pct', 0.10),
    'joined', (select count(*) from profiles where referred_by = auth.uid()),
    'pending', coalesce((select sum(bdt) from referral_earnings where referrer_id = auth.uid() and status = 'pending'), 0),
    'paid', coalesce((select sum(bdt) from referral_earnings where referrer_id = auth.uid() and status = 'paid'), 0),
    'referred_by', (select jsonb_build_object('username', r.username, 'public_id', r.public_id) from profiles me join profiles r on r.id = me.referred_by where me.id = auth.uid()),
    'can_add', (select referred_by is null and created_at > now() - interval '7 days' from profiles where id = auth.uid()),
    'people', coalesce((select jsonb_agg(x order by x->>'joined_at' desc) from (
        select jsonb_build_object('user_id', p.id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset,
               'public_id', p.public_id, 'joined_at', p.referred_at,
               'bought_bdt', coalesce((select sum(paid_bdt) from referral_earnings e where e.buyer_id = p.id and e.referrer_id = auth.uid()), 0),
               'earned', coalesce((select sum(bdt) from referral_earnings e where e.buyer_id = p.id and e.referrer_id = auth.uid()), 0)) x
          from profiles p where p.referred_by = auth.uid() limit 200) t), '[]'::jsonb),
    'history', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'username', p.username, 'coins', e.coins, 'paid_bdt', e.paid_bdt, 'bdt', e.bdt,
               'status', e.status, 'created_at', e.created_at, 'paid_at', e.paid_at) order by e.id desc)
          from (select * from referral_earnings where referrer_id = auth.uid() order by id desc limit 100) e join profiles p on p.id = e.buyer_id), '[]'::jsonb))
$$;

-- console: who is owed what
create or replace function public.admin_referrals()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not is_finance() then raise exception 'admins only'; end if;
  return coalesce((select jsonb_agg(x order by (x->>'pending')::numeric desc) from (
    select jsonb_build_object('referrer_id', r.id, 'username', r.username, 'public_id', r.public_id,
           'phone', (select phone from profile_private where user_id = r.id),
           'joined', (select count(*) from profiles where referred_by = r.id),
           'pending', coalesce(sum(e.bdt) filter (where e.status = 'pending'), 0),
           'paid', coalesce(sum(e.bdt) filter (where e.status = 'paid'), 0),
           'sales', coalesce(sum(e.paid_bdt) filter (where e.status <> 'void'), 0),
           'last', max(e.created_at)) x
      from referral_earnings e join profiles r on r.id = e.referrer_id
     group by r.id) t), '[]'::jsonb);
end $$;

create or replace function public.admin_referral_pay(p_referrer uuid, p_note text default null)
returns numeric language plpgsql security definer set search_path = public as $$
declare total numeric;
begin
  if not is_finance() then raise exception 'admins only'; end if;
  update referral_earnings set status = 'paid', paid_at = now(), paid_by = auth.uid(), note = p_note
   where referrer_id = p_referrer and status = 'pending';
  select coalesce(sum(bdt), 0) into total from referral_earnings where referrer_id = p_referrer and paid_at > now() - interval '5 seconds' and status = 'paid';
  perform _audit('referral_paid', p_referrer::text, jsonb_build_object('bdt', total, 'note', p_note));
  perform _notify(p_referrer, 'Referral commission paid 💸', total || ' taka has been paid to you. Thank you for inviting friends!', jsonb_build_object('type', 'referral'));
  return total;
end $$;

revoke all on function public._apply_referral(uuid, text) from public, anon, authenticated;
revoke all on function public.set_referrer(text), public.my_referrals(), public.admin_referrals(), public.admin_referral_pay(uuid, text), public.admin_staff() from public, anon;
grant execute on function public.set_referrer(text), public.my_referrals(), public.admin_referrals(), public.admin_referral_pay(uuid, text), public.admin_staff() to authenticated;

-- coin and diamond transfers between people: staff only (agents, moderators, superintendents, admin)

create or replace function public.user_transfer(p_to_public bigint, p_coins bigint, p_diamonds bigint, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); to_id uuid; w wallets;
  c bigint := greatest(coalesce(p_coins, 0), 0); d bigint := greatest(coalesce(p_diamonds, 0), 0);
  fee bigint; sent_c bigint; sent_d bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not exists (select 1 from profiles where id = me and role in ('agent', 'moderator', 'superintendent', 'admin')) then
    raise exception 'Sending coins or diamonds to other people is only for agents and moderators. Send a gift instead.';
  end if;
  if coalesce(setting('transfer_enabled'), 'true'::jsonb) <> 'true'::jsonb then raise exception 'transfers are switched off right now'; end if;
  if d > 0 and coalesce(setting('transfer_diamonds_enabled'), 'true'::jsonb) <> 'true'::jsonb then raise exception 'diamond transfers are switched off right now'; end if;
  if c = 0 and d = 0 then raise exception 'enter an amount'; end if;
  if c > 0 and c < setting_num('transfer_min_coins', 1000) then raise exception 'minimum is % coins', setting_num('transfer_min_coins', 1000); end if;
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
