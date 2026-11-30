-- Anti-abuse and money safety:
--  * one phone = at most 2 accounts that get free rewards (welcome bonus, check-in, diamond tasks, lucky bags)
--  * no referral commission between accounts on the same phone; commission and salary are paid only to ID-verified people
--  * a superintendent's big payments wait for the owner; nobody pays or approves themselves; the owner gets alerts
--  * diamonds are premium-only (diamond -> coin exchange off by default)
--  * daily money check for the console

insert into public.app_settings(key, value) values
  ('device_reward_accounts', '2'),
  ('finance_owner_bdt', '5000'),
  ('big_topup_bdt', '5000'),
  ('diamond_exchange_enabled', 'false'),
  ('agent_bdt_per_million', '244'),
  ('device_check_from', to_jsonb(now()::text))
on conflict (key) do nothing;

-- ---------------------------------------------------------------- phones
create table if not exists public.user_devices (
  device_id text not null,
  user_id uuid not null references public.profiles(id) on delete cascade,
  model text,
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  primary key (device_id, user_id)
);
create index if not exists user_devices_user_idx on public.user_devices(user_id);
create index if not exists user_devices_dev_idx on public.user_devices(device_id, first_seen);
alter table public.user_devices enable row level security;
do $$ begin
  create policy user_devices_admin on public.user_devices for select to authenticated using (public.is_admin());
exception when duplicate_object then null; end $$;
revoke all on public.user_devices from anon, authenticated;
grant select on public.user_devices to authenticated;

alter table public.profiles add column if not exists welcome_pending boolean not null default false;

-- may this account get free rewards? Only the first N accounts on each of its phones. Staff always may.
create or replace function public._reward_ok(p_user uuid) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare n int := setting_num('device_reward_accounts', 2)::int;
begin
  if exists (select 1 from profiles where id = p_user and role in ('admin', 'superintendent', 'moderator', 'agent')) then return true; end if;
  if not exists (select 1 from user_devices where user_id = p_user) then
    -- accounts made before this check existed keep their rewards until their app reports a phone
    return exists (select 1 from profiles where id = p_user and created_at < coalesce((setting('device_check_from') #>> '{}')::timestamptz, now()));
  end if;
  return not exists (
    select 1 from user_devices d
     where d.user_id = p_user
       and (select count(*) from user_devices o where o.device_id = d.device_id
              and (o.first_seen, o.user_id::text) < (d.first_seen, d.user_id::text)) >= n);
end $$;

create or replace function public._same_phone(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select a is not null and b is not null and exists (
    select 1 from user_devices x join user_devices y on y.device_id = x.device_id where x.user_id = a and y.user_id = b)
$$;

-- the app calls this after every sign-in
create or replace function public.register_device(p_device text, p_model text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); pr profiles; bonus bigint := setting_num('welcome_bonus', 0)::bigint; ok boolean; paid bigint := 0;
begin
  if me is null then raise exception 'sign in first'; end if;
  if p_device is null or length(trim(p_device)) < 6 or length(p_device) > 128 then raise exception 'bad device'; end if;
  insert into user_devices(device_id, user_id, model) values (trim(p_device), me, left(p_model, 80))
  on conflict (device_id, user_id) do update set last_seen = now(), model = coalesce(excluded.model, user_devices.model);
  ok := _reward_ok(me);
  select * into pr from profiles where id = me for update;
  -- a referral from another account on this phone does not count
  if pr.referred_by is not null and _same_phone(me, pr.referred_by) then
    update profiles set referred_by = null, referred_at = null where id = me;
    update referral_earnings set status = 'void', note = 'same phone' where buyer_id = me and status = 'pending';
  end if;
  if pr.welcome_pending then
    update profiles set welcome_pending = false where id = me;
    if ok and bonus > 0 then
      perform _wallet_add(me, bonus, 0, 'reward', 'welcome', '{}');
      paid := bonus;
      perform _notify(me, 'Welcome to Adda 🎁', bonus || ' coins were added to your wallet. Have fun!', jsonb_build_object('type', 'wallet'));
    elsif not ok then
      perform _notify(me, 'Welcome to Adda', 'Free coins and daily rewards are given to the first ' || setting_num('device_reward_accounts', 2)::int ||
        ' accounts on a phone. You can still use everything else.', jsonb_build_object('type', 'wallet'));
    end if;
  end if;
  return jsonb_build_object('rewards', ok, 'welcome', paid);
end $$;
revoke all on function public.register_device(text, text) from public, anon;
grant execute on function public.register_device(text, text) to authenticated;
revoke all on function public._reward_ok(uuid), public._same_phone(uuid, uuid) from public, anon, authenticated;

-- commission between two accounts on one phone is void from the start
create or replace function public._ref_same_phone() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if _same_phone(new.referrer_id, new.buyer_id) then new.status := 'void'; new.note := 'same phone'; end if;
  return new;
end $$;

create or replace trigger ref_same_phone before insert on public.referral_earnings for each row execute function public._ref_same_phone();

-- ---------------------------------------------------------------- owner alerts
create or replace function public._notify_owners(p_title text, p_body text, p_data jsonb default '{}')
returns void language plpgsql security definer set search_path = public as $$
declare o uuid;
begin
  for o in select id from profiles where role = 'admin' and deleted_at is null loop
    if o is distinct from auth.uid() then perform _notify(o, p_title, p_body, p_data || jsonb_build_object('type', 'owner_alert')); end if;
  end loop;
end $$;
revoke all on function public._notify_owners(text, text, jsonb) from public, anon, authenticated;

-- role changes made by anyone but the owner
create or replace function public._role_alert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.role is distinct from old.role and not is_super_admin() then
    perform _notify_owners('Role changed 👤', coalesce((select username from profiles where id = auth.uid()), 'system') || ' made ' || new.username ||
      ' (ID ' || new.public_id || ') ' || new.role::text || ' (was ' || old.role::text || ')', jsonb_build_object('user', new.id));
  end if;
  return new;
end $$;

create or replace trigger role_alert after update of role on public.profiles for each row execute function public._role_alert();

-- top-ups: nobody approves their own order; big ones are reported to the owner
create or replace function public._topup_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'approved' and old.status is distinct from 'approved' then
    if new.user_id = auth.uid() then raise exception 'you cannot approve your own top-up'; end if;
    if new.currency = 'BDT' and new.amount >= setting_num('big_topup_bdt', 5000) and not is_super_admin() then
      perform _notify_owners('Big top-up approved 💰', new.amount || ' ' || new.currency || ' · ' ||
        coalesce(new.coins, 0) || ' coins by ' || coalesce((select username from profiles where id = auth.uid()), '?'),
        jsonb_build_object('order', new.id));
    end if;
  end if;
  return new;
end $$;

create or replace trigger topup_guard before update of status on public.topup_orders for each row execute function public._topup_guard();

-- ---------------------------------------------------------------- finance approvals
create table if not exists public.finance_requests (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('referral_pay', 'salary_pay')),
  target text not null,
  amount_bdt numeric(12, 2) not null default 0,
  note text,
  requested_by uuid references public.profiles(id) on delete set null,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  decided_by uuid references public.profiles(id) on delete set null,
  decided_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index if not exists finance_requests_open on public.finance_requests(kind, target) where status = 'pending';
alter table public.finance_requests enable row level security;
do $$ begin
  create policy finance_requests_read on public.finance_requests for select to authenticated using (public.is_finance());
exception when duplicate_object then null; end $$;
revoke all on public.finance_requests from anon, authenticated;
grant select on public.finance_requests to authenticated;

-- who may pay this person? not themselves, not someone they invited, not their own inviter
create or replace function public._pay_check(p_user uuid) returns void
language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if p_user = me then raise exception 'you cannot pay yourself — ask the owner'; end if;
  if exists (select 1 from profiles where id = p_user and referred_by = me) or exists (select 1 from profiles where id = me and referred_by = p_user) then
    raise exception 'you cannot pay someone in your own referral chain — ask the owner';
  end if;
  if _same_phone(me, p_user) then raise exception 'this account shares a phone with you — ask the owner'; end if;
  if not exists (select 1 from profiles where id = p_user and verified) then raise exception 'this person has not verified their ID yet'; end if;
end $$;
revoke all on function public._pay_check(uuid) from public, anon, authenticated;

create or replace function public._referral_pay_do(p_referrer uuid, p_note text)
returns numeric language plpgsql security definer set search_path = public as $$
declare total numeric;
begin
  with x as (
    update referral_earnings set status = 'paid', paid_at = now(), paid_by = auth.uid(), note = p_note
     where referrer_id = p_referrer and status = 'pending' returning bdt)
  select coalesce(sum(bdt), 0) into total from x;
  perform _audit('referral_paid', p_referrer::text, jsonb_build_object('bdt', total, 'note', p_note));
  perform _notify(p_referrer, 'Referral commission paid 💸', total || ' taka has been paid to you. Thank you for inviting friends!', jsonb_build_object('type', 'referral'));
  return total;
end $$;

create or replace function public._salary_pay_do(p_id bigint, p_note text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare s salary_sheets;
begin
  select * into s from salary_sheets where id = p_id for update;
  if not found then raise exception 'sheet line not found'; end if;
  if s.status = 'paid' then raise exception 'already paid'; end if;
  update referral_earnings set status = 'paid', paid_at = now(), paid_by = auth.uid(), note = coalesce(p_note, 'weekly salary')
   where referrer_id = s.user_id and status = 'pending' and created_at >= s.week_start and created_at < s.week_start + interval '7 days';
  update salary_sheets set status = 'paid', paid_at = now(), paid_by = auth.uid(), note = p_note where id = p_id returning * into s;
  perform _audit('salary_paid', s.user_id::text, jsonb_build_object('week', s.week_start, 'bdt', s.total_bdt, 'note', p_note));
  perform _notify(s.user_id, 'Weekly salary paid 💸',
    s.total_bdt || ' taka has been paid to you for the week of ' || to_char(s.week_start at time zone 'Asia/Dhaka', 'DD Mon') ||
    case when s.level > 0 then ' (Level ' || s.level || ' bonus included)' else '' end || '.', jsonb_build_object('type', 'referral'));
  return to_jsonb(s);
end $$;
revoke all on function public._referral_pay_do(uuid, text), public._salary_pay_do(bigint, text) from public, anon, authenticated;

-- returns the taka paid, or -1 when it was sent to the owner for approval
create or replace function public.admin_referral_pay(p_referrer uuid, p_note text default null)
returns numeric language plpgsql security definer set search_path = public as $$
declare owed numeric; rid bigint;
begin
  if not is_finance() then raise exception 'admins only'; end if;
  perform _pay_check(p_referrer);
  select coalesce(sum(bdt), 0) into owed from referral_earnings where referrer_id = p_referrer and status = 'pending';
  if owed <= 0 then raise exception 'nothing is owed'; end if;
  if not is_super_admin() and owed >= setting_num('finance_owner_bdt', 5000) then
    insert into finance_requests(kind, target, amount_bdt, note, requested_by) values ('referral_pay', p_referrer::text, owed, p_note, auth.uid())
    on conflict (kind, target) where status = 'pending' do update set amount_bdt = excluded.amount_bdt, note = excluded.note returning id into rid;
    perform _notify_owners('Payment needs your OK ✋', 'Referral commission ' || owed || ' taka to ' ||
      (select username from profiles where id = p_referrer) || ' — asked by ' || (select username from profiles where id = auth.uid()), jsonb_build_object('request', rid));
    return -1;
  end if;
  return _referral_pay_do(p_referrer, p_note);
end $$;

create or replace function public.admin_salary_pay(p_id bigint, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare s salary_sheets; rid bigint;
begin
  if not is_finance() then raise exception 'admins only'; end if;
  select * into s from salary_sheets where id = p_id;
  if not found then raise exception 'sheet line not found'; end if;
  if s.status = 'paid' then raise exception 'already paid'; end if;
  if s.week_start + interval '7 days' > now() then raise exception 'this week is not finished yet'; end if;
  perform _pay_check(s.user_id);
  if not is_super_admin() and s.total_bdt >= setting_num('finance_owner_bdt', 5000) then
    insert into finance_requests(kind, target, amount_bdt, note, requested_by) values ('salary_pay', p_id::text, s.total_bdt, p_note, auth.uid())
    on conflict (kind, target) where status = 'pending' do update set amount_bdt = excluded.amount_bdt, note = excluded.note returning id into rid;
    perform _notify_owners('Payment needs your OK ✋', 'Weekly salary ' || s.total_bdt || ' taka to ' ||
      (select username from profiles where id = s.user_id) || ' — asked by ' || (select username from profiles where id = auth.uid()), jsonb_build_object('request', rid));
    return to_jsonb(s) || jsonb_build_object('pending_approval', true);
  end if;
  return _salary_pay_do(p_id, p_note);
end $$;

create or replace function public.admin_finance_requests()
returns jsonb language sql stable security definer set search_path = public as $$
  select case when not is_finance() then '[]'::jsonb else coalesce((select jsonb_agg(jsonb_build_object(
      'id', r.id, 'kind', r.kind, 'target', r.target, 'amount', r.amount_bdt, 'note', r.note, 'status', r.status,
      'created_at', r.created_at, 'decided_at', r.decided_at,
      'requested_by', (select username from profiles where id = r.requested_by),
      'decided_by', (select username from profiles where id = r.decided_by),
      'payee', (select jsonb_build_object('username', p.username, 'public_id', p.public_id, 'verified', p.verified,
                       'phone', (select phone from profile_private where user_id = p.id))
                  from profiles p where p.id = case when r.kind = 'referral_pay' then r.target::uuid
                                                     else (select user_id from salary_sheets where id = r.target::bigint) end))
      order by (r.status = 'pending') desc, r.id desc)
    from (select * from finance_requests order by id desc limit 200) r), '[]'::jsonb) end
$$;

create or replace function public.admin_finance_decide(p_id bigint, p_approve boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r finance_requests; payee uuid; res jsonb;
begin
  if not is_super_admin() then raise exception 'only the owner can approve payments'; end if;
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

revoke all on function public.admin_referral_pay(uuid, text), public.admin_salary_pay(bigint, text),
  public.admin_finance_requests(), public.admin_finance_decide(bigint, boolean) from public, anon;
grant execute on function public.admin_referral_pay(uuid, text), public.admin_salary_pay(bigint, text),
  public.admin_finance_requests(), public.admin_finance_decide(bigint, boolean) to authenticated;

-- ID checks: moderators can only reject; nobody reviews their own; approving needs finance staff
create or replace function public.admin_review_verification(p_id bigint, p_approve boolean, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v verifications;
begin
  if not is_admin() then raise exception 'admins only'; end if;
  if p_approve and not is_finance() then raise exception 'only the admin or a superintendent can approve an ID'; end if;
  select * into v from verifications where id = p_id;
  if v.user_id = auth.uid() then raise exception 'you cannot review your own ID'; end if;
  if p_approve and not is_super_admin() and (exists (select 1 from profiles where id = v.user_id and referred_by = auth.uid()) or _same_phone(auth.uid(), v.user_id)) then
    raise exception 'this person is linked to you — ask the owner';
  end if;
  update verifications set status = case when p_approve then 'approved' else 'rejected' end, note = p_note, reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_id and status = 'pending' returning * into v;
  if not found then raise exception 'not pending'; end if;
  if p_approve then update profiles set verified = true where id = v.user_id; end if;
  perform _notify(v.user_id, case when p_approve then 'You are verified' else 'Verification not approved' end,
    case when p_approve then 'You can now receive payouts and referral commission.' else coalesce(p_note, 'Please upload clearer photos and try again.') end, '{}');
  perform _audit('review_verification', p_id::text, jsonb_build_object('approve', p_approve));
end $$;

-- ---------------------------------------------------------------- diamonds are premium-only
create or replace function public.exchange_diamonds(p_diamonds bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); w wallets; rate numeric := setting_num('diamond_to_coins', 1);
begin
  if coalesce(setting('diamond_exchange_enabled'), 'false'::jsonb) <> 'true'::jsonb then
    raise exception 'Diamonds are for the premium store — they cannot be changed into coins';
  end if;
  if p_diamonds < 1000 then raise exception 'minimum is 1000 diamonds'; end if;
  select * into w from wallets where user_id = me for update;
  if w.diamonds < p_diamonds then raise exception 'not enough diamonds'; end if;
  perform _wallet_add(me, floor(p_diamonds * rate)::bigint, -p_diamonds, 'exchange', 'diamonds');
  return jsonb_build_object('coins', w.coins + floor(p_diamonds * rate), 'diamonds', w.diamonds - p_diamonds);
end $$;

-- ---------------------------------------------------------------- daily money check
create or replace function public.admin_money_check(p_days int default 7)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare since timestamptz := date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka' - make_interval(days => greatest(p_days, 1) - 1);
        per_m numeric := setting_num('agent_bdt_per_million', 244);
begin
  if not is_finance() then raise exception 'admins only'; end if;
  return jsonb_build_object(
    'since', since,
    'days', coalesce((select jsonb_agg(d order by d->>'day' desc) from (
      select jsonb_build_object('day', dday,
        'coins_bought', sum(coins) filter (where kind in ('topup', 'agent_buy', 'store_transfer') and coins > 0),
        'coins_free', sum(coins) filter (where kind = 'reward' and coins > 0),
        'coins_gifted', -sum(coins) filter (where kind = 'gift_sent'),
        'coins_bet', -sum(coins) filter (where kind in ('game_bet', 'party_stake') and coins < 0),
        'coins_won', sum(coins) filter (where kind in ('game_win', 'party_win') and coins > 0),
        'diamonds_earned', sum(diamonds) filter (where diamonds > 0 and kind <> 'exchange'),
        'diamonds_tasks', sum(diamonds) filter (where kind = 'diamond_task'),
        'diamonds_spent', -sum(diamonds) filter (where diamonds < 0)) d
      from (select (created_at at time zone 'Asia/Dhaka')::date::text as dday, * from transactions where created_at >= since) t
      group by dday) z), '[]'::jsonb),
    'taka', jsonb_build_object(
      'topups_bdt', (select coalesce(sum(amount), 0) from topup_orders where status = 'approved' and currency = 'BDT' and handled_at >= since),
      'referral_owed', (select coalesce(sum(bdt), 0) from referral_earnings where status = 'pending'),
      'referral_paid', (select coalesce(sum(bdt), 0) from referral_earnings where status = 'paid' and paid_at >= since),
      'salary_paid', (select coalesce(sum(total_bdt), 0) from salary_sheets where status = 'paid' and paid_at >= since),
      'waiting_owner', (select count(*) from finance_requests where status = 'pending')),
    'agents', coalesce((select jsonb_agg(a order by (a->>'coins')::numeric desc) from (
      select jsonb_build_object('agent_id', s.agent_id, 'username', p.username, 'public_id', p.public_id,
        'sales', count(*), 'coins', sum(s.coins), 'taka', sum(s.amount_local),
        'expected', round(sum(s.coins) / 1000000.0 * per_m, 2),
        'stock', (select coins from agent_stock where agent_id = s.agent_id),
        'low_price', sum(s.amount_local) < round(sum(s.coins) / 1000000.0 * per_m, 2) * 0.7) a
      from agent_sales s join profiles p on p.id = s.agent_id where s.created_at >= since group by s.agent_id, p.username, p.public_id) y), '[]'::jsonb),
    'shared_phones', coalesce((select jsonb_agg(x order by (x->>'accounts')::int desc) from (
      select jsonb_build_object('device', left(device_id, 10) || '…', 'model', max(model), 'accounts', count(*),
        'users', jsonb_agg(jsonb_build_object('username', p.username, 'public_id', p.public_id) order by d.first_seen)) x
      from user_devices d join profiles p on p.id = d.user_id group by device_id having count(*) > 2 limit 50) w), '[]'::jsonb)
  );
end $$;
revoke all on function public.admin_money_check(int) from public, anon;
grant execute on function public.admin_money_check(int) to authenticated;



-- ---------------------------------------------------------------- free rewards: first accounts on a phone only


create or replace function public.daily_checkin()
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); s record; reward bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _reward_ok(me) then return jsonb_build_object('ok', false, 'error', 'Free rewards are for the first ' || setting_num('device_reward_accounts', 2)::int || ' accounts on a phone'); end if;
  perform pg_advisory_xact_lock(hashtext('checkin' || me::text));
  select * into s from _checkin_state(me);
  if s.o_claimed then return jsonb_build_object('ok', false, 'error', 'Already collected today — come back tomorrow'); end if;
  reward := _checkin_amount(s.o_day);
  insert into daily_checkins(user_id, reward, streak_day) values (me, reward, s.o_day);
  perform _wallet_add(me, reward, 0, 'reward', 'checkin', jsonb_build_object('day', s.o_day));
  return jsonb_build_object('ok', true, 'reward', reward, 'day', s.o_day);
end $$;

create or replace function public.diamond_claim(p_task text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); r text; amt bigint := _dt(p_task); total bigint := 0; w wallets;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _reward_ok(me) then raise exception 'Free rewards are for the first % accounts on a phone', setting_num('device_reward_accounts', 2)::int; end if;
  if amt <= 0 or p_task = 'reel_share' then raise exception 'nothing to claim'; end if;
  for r in select * from _diamond_open(me, p_task) loop
    insert into diamond_rewards(user_id, task, ref, amount) values (me, p_task, r, amt) on conflict do nothing;
    if found then total := total + amt; end if;
  end loop;
  if total = 0 then raise exception 'nothing to claim yet'; end if;
  w := _wallet_add(me, 0, total, 'diamond_task', p_task, '{}');
  return jsonb_build_object('diamonds', w.diamonds, 'earned', total);
end $$;

create or replace function public.luckybag_grab(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games; amt bigint; left_c int; left_t bigint; mx bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _reward_ok(me) then raise exception 'Free rewards are for the first % accounts on a phone', setting_num('device_reward_accounts', 2)::int; end if;
  select * into g from room_games where id = p_id and kind = 'luckybag' for update;
  if not found then raise exception 'lucky bag not found'; end if;
  if exists (select 1 from luckybag_grabs where game_id = p_id and user_id = me) then
    return jsonb_build_object('amount', (select amount from luckybag_grabs where game_id = p_id and user_id = me), 'again', true);
  end if;
  if g.status <> 'playing' or g.ends_at < now() then raise exception 'this lucky bag is empty'; end if;
  left_c := (g.state->>'left_count')::int; left_t := (g.state->>'left')::bigint;
  if left_c <= 1 then amt := left_t;
  else
    mx := greatest(1, floor(left_t::numeric / left_c * 2));
    amt := greatest(1, least(left_t - (left_c - 1), floor(_rand() * mx)::bigint + 1));
  end if;
  insert into luckybag_grabs(game_id, user_id, amount) values (p_id, me, amt);
  perform _wallet_add(me, amt, 0, 'luckybag_grab', p_id::text, jsonb_build_object('room', g.room_id));
  update room_games set updated_at = now(), status = case when left_c - 1 <= 0 then 'done' else status end,
         state = state || jsonb_build_object('left', left_t - amt, 'left_count', left_c - 1)
   where id = p_id;
  return jsonb_build_object('amount', amt, 'again', false);
end $$;

create or replace function public.room_box_claim(p_room bigint, p_level int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); lv jsonb := setting_json('room_box_levels', '[]'); pc jsonb := setting_json('room_box_pct', '[]');
        c room_box_cycles; tot bigint; mine bigint; base numeric; amt bigint; w wallets;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _reward_ok(me) then raise exception 'Free rewards are for the first % accounts on a phone', setting_num('device_reward_accounts', 2)::int; end if;
  if p_level < 1 or p_level > jsonb_array_length(lv) then raise exception 'no such box'; end if;
  c := _room_cycle(p_room);
  perform pg_advisory_xact_lock(hashtext('roombox' || p_room || me));
  select coalesce(sum(amount), 0) into tot from room_game_log where room_id = p_room and created_at >= c.window_start;
  if tot < (lv->>(p_level - 1))::bigint then raise exception 'This box opens when the room has played % coins', (lv->>(p_level - 1))::bigint; end if;
  select coalesce(sum(amount), 0) into mine from room_game_log where room_id = p_room and created_at >= c.window_start and user_id = me;
  if mine <= 0 then raise exception 'Play a game in this room to get a share of the box'; end if;
  if exists (select 1 from room_box_claims where cycle_id = c.id and level = p_level and user_id = me) then
    raise exception 'You already opened this box';
  end if;
  base := mine * coalesce((pc->>(p_level - 1))::numeric, 0.01);
  amt := greatest(100, floor(base * (0.5 + _rand())))::bigint;
  insert into room_box_claims(room_id, user_id, day, level, reward, cycle_id) values (p_room, me, _game_day(), p_level, amt, c.id)
    on conflict (room_id, day, level, user_id) do update set reward = excluded.reward, cycle_id = excluded.cycle_id, created_at = now();
  update room_box_cycles set first_claim_at = now() where id = c.id and first_claim_at is null;
  w := _wallet_add(me, amt, 0, 'room_box', p_room::text, jsonb_build_object('level', p_level, 'cycle', c.id));
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'opened room box ' || p_level || ' and won ' || amt || ' coins 🎁');
  return jsonb_build_object('amount', amt, 'coins', w.coins);
end $$;

create or replace function public.reel_shared(p_reel uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); today int; amt bigint := _dt('reel_share'); w wallets;
begin
  if me is null or not active_user(me) or not _reward_ok(me) then return jsonb_build_object('earned', 0); end if;
  if not exists (select 1 from reels where id = p_reel) then return jsonb_build_object('earned', 0); end if;
  select count(*) into today from diamond_rewards where user_id = me and task = 'reel_share'
     and created_at >= date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka';
  if today >= _dt('reel_share_daily') then return jsonb_build_object('earned', 0, 'reason', 'daily limit'); end if;
  insert into diamond_rewards(user_id, task, ref, amount) values (me, 'reel_share', p_reel::text, amt) on conflict do nothing;
  if not found then return jsonb_build_object('earned', 0, 'reason', 'already shared'); end if;
  w := _wallet_add(me, 0, amt, 'diamond_task', 'reel_share', jsonb_build_object('reel', p_reel));
  return jsonb_build_object('earned', amt, 'diamonds', w.diamonds);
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
  -- the welcome bonus is paid when the app registers the phone (register_device)
  insert into wallets(user_id, coins) values (new.id, 0);
  update profiles set welcome_pending = bonus > 0 where id = new.id;
  perform _apply_referral(new.id, new.raw_user_meta_data->>'ref');
  return new;
end $$;

create or replace function public.admin_referrals()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not is_finance() then raise exception 'admins only'; end if;
  return coalesce((select jsonb_agg(x order by (x->>'pending')::numeric desc) from (
    select jsonb_build_object('referrer_id', r.id, 'username', r.username, 'public_id', r.public_id, 'verified', r.verified,
           'phone', (select phone from profile_private where user_id = r.id),
           'joined', (select count(*) from profiles where referred_by = r.id),
           'pending', coalesce(sum(e.bdt) filter (where e.status = 'pending'), 0),
           'paid', coalesce(sum(e.bdt) filter (where e.status = 'paid'), 0),
           'sales', coalesce(sum(e.paid_bdt) filter (where e.status <> 'void'), 0),
           'last', max(e.created_at)) x
      from referral_earnings e join profiles r on r.id = e.referrer_id
     group by r.id) t), '[]'::jsonb);
end $$;

create or replace function public.admin_salary_sheet(p_week timestamptz default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  w0 timestamptz := _salary_week(coalesce(p_week, now() - interval '7 days'));
  r record; c jsonb;
begin
  if not is_finance() then raise exception 'admins only'; end if;
  for r in select distinct referrer_id from referral_earnings
            where status <> 'void' and created_at >= w0 and created_at < w0 + interval '7 days' loop
    c := _salary_calc(r.referrer_id, w0);
    insert into salary_sheets(user_id, week_start, payers, new_refs, sales_bdt, commission_bdt, level, bonus_bdt, total_bdt)
    values (r.referrer_id, w0, (c->>'payers')::int, (c->>'new_refs')::int, (c->>'sales')::numeric, (c->>'commission')::numeric,
            (c->>'level')::int, (c->>'bonus')::numeric, (c->>'total')::numeric)
    on conflict (user_id, week_start) do update set
      payers = excluded.payers, new_refs = excluded.new_refs, sales_bdt = excluded.sales_bdt, commission_bdt = excluded.commission_bdt,
      level = excluded.level, bonus_bdt = excluded.bonus_bdt, total_bdt = excluded.total_bdt
    where salary_sheets.status = 'pending';
  end loop;
  return jsonb_build_object(
    'week_start', w0, 'week_end', w0 + interval '7 days', 'finished', w0 + interval '7 days' <= now(),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
        'id', s.id, 'user_id', s.user_id, 'username', p.username, 'public_id', p.public_id, 'role', p.role, 'verified', p.verified,
        'phone', (select phone from profile_private where user_id = p.id),
        'payers', s.payers, 'new_refs', s.new_refs, 'sales', s.sales_bdt, 'commission', s.commission_bdt,
        'level', s.level, 'bonus', s.bonus_bdt, 'total', s.total_bdt, 'status', s.status, 'paid_at', s.paid_at, 'note', s.note)
        order by s.total_bdt desc)
      from salary_sheets s join profiles p on p.id = s.user_id where s.week_start = w0), '[]'::jsonb),
    'weeks', coalesce((select jsonb_agg(jsonb_build_object('week_start', week_start, 'total', t, 'unpaid', u) order by week_start desc)
      from (select week_start, sum(total_bdt) t, sum(total_bdt) filter (where status = 'pending') u
              from salary_sheets group by week_start order by week_start desc limit 26) z), '[]'::jsonb));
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
