-- Salary and commission of official roles, from the approved plan. The app only keeps the account:
-- the team checks it on the console and pays outside the app.
--
-- Money in (what the company really received) less payment fee and server/voice = net income.
--   Super Admin 10% and Admin 10% of net, fund 20% (and whatever is left over).
--   Superintendent 5% + bonus, Moderator 4% of the team's net + bonus, CS team 2%: by calendar month.
--   BD: every week (Sunday to Saturday) a rate by target on the users' purchases after 5% is kept for
--   server and other charges; 3% more for a month of 200,000 taka or more. No refunds.

create table if not exists public.pay_config (
  id boolean primary key default true check (id),
  plan jsonb not null
);
insert into public.pay_config(id, plan) values (true, '{
  "fee_pct": 10, "server_pct": 15, "sa_pct": 10, "admin_pct": 10, "fund_pct": 20,
  "si_pct": 5, "mod_pct": 4, "cs_pct": 2,
  "bd_cut_pct": 5, "bd_month_min": 200000, "bd_month_pct": 3, "active_bd_min": 10000,
  "bd_tiers": [[0, 5], [10000, 8], [50000, 10]],
  "mod_tiers": [[300000, 3, 2], [700000, 5, 2.5], [1500000, 10, 3]],
  "si_tiers": [[1000000, 2, 2], [2000000, 3, 2.5], [4000000, 5, 3]]
}'::jsonb) on conflict (id) do nothing;

-- who works under whom, and who is in the CS team
create table if not exists public.pay_team (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  reports_to uuid references public.profiles(id) on delete set null,
  cs boolean not null default false
);

create table if not exists public.staff_salary_paid (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('week', 'month')),
  period date not null,
  role text not null,
  amount numeric(14,2) not null check (amount > 0),
  ref text not null,
  detail jsonb not null default '{}',
  paid_by uuid references public.profiles(id) on delete set null,
  paid_at timestamptz not null default now(),
  unique (user_id, kind, period)
);
alter table public.pay_config enable row level security;
alter table public.pay_team enable row level security;
alter table public.staff_salary_paid enable row level security;
revoke all on public.pay_config, public.pay_team, public.staff_salary_paid from anon, authenticated;

create or replace function public._pay_plan() returns jsonb
language sql stable security definer set search_path = public as $$ select plan from pay_config $$;

create or replace function public._pay_at(d date) returns timestamptz
language sql immutable as $$ select d::timestamp at time zone 'Asia/Dhaka' $$;

create or replace function public._pay_week(t timestamptz) returns date
language sql immutable as $$
  select (t at time zone 'Asia/Dhaka')::date - extract(dow from t at time zone 'Asia/Dhaka')::int
$$;

create or replace function public._pay_bdt(amount numeric, currency text) returns numeric
language sql stable security definer set search_path = public as $$
  select case when upper(currency) = 'USD' then amount * setting_num('usd_to_bdt', 122) else amount end
$$;

-- what users paid for coins: checked orders, gateway payments and agents' direct sales
create or replace function public._pay_sales(p_from timestamptz, p_to timestamptz)
returns table(buyer uuid, bdt numeric) language sql stable security definer set search_path = public as $$
  select o.user_id, _pay_bdt(o.amount, o.currency) from topup_orders o
   where o.status = 'approved' and o.kind = 'coins' and o.handled_at >= p_from and o.handled_at < p_to
  union all
  select p.user_id, _pay_bdt(p.amount, p.currency) from payments p
   where p.status = 'paid' and p.coins > 0 and p.provider in ('google_play', 'apple', 'sslcommerz') and p.paid_at >= p_from and p.paid_at < p_to
  union all
  select t.user_id, round(t.coins * setting_num('coin_bdt_rate', 0.000122), 2) from transactions t
   where t.coins > 0 and t.created_at >= p_from and t.created_at < p_to
     and (t.kind = 'agent_buy' or (t.kind = 'store_transfer' and t.meta->>'role' = 'agent'))
$$;

-- what reached the company: agents' stock, gateway payments and orders paid into the company's own numbers
create or replace function public._pay_income(p_from timestamptz, p_to timestamptz) returns numeric
language sql stable security definer set search_path = public as $$
  select round(coalesce(sum(x), 0), 2) from (
    select bdt x from agent_stock_purchases where created_at >= p_from and created_at < p_to
    union all
    select _pay_bdt(amount, currency) from payments
     where status = 'paid' and provider in ('google_play', 'apple', 'sslcommerz') and paid_at >= p_from and paid_at < p_to
    union all
    select _pay_bdt(o.amount, o.currency) from topup_orders o join profiles a on a.id = o.agent_id and a.role = 'admin'
     where o.status = 'approved' and o.handled_at >= p_from and o.handled_at < p_to) s
$$;

create or replace function public._pay_users_sales(p_ref uuid, p_from timestamptz, p_to timestamptz) returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce(sum(s.bdt), 0) from _pay_sales(p_from, p_to) s join profiles u on u.id = s.buyer where u.referred_by = p_ref and u.id <> p_ref
$$;

create or replace function public._pay_person(p profiles, p_role text, p_extra jsonb) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('user_id', (p).id, 'username', (p).username, 'public_id', (p).public_id, 'role', p_role) || p_extra
$$;

-- one BD, one week
create or replace function public._pay_bd_week(p_bd uuid, w date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare pl jsonb := _pay_plan(); sales numeric; base numeric; rate numeric := 0; t jsonb; nxt jsonb;
begin
  sales := _pay_users_sales(p_bd, _pay_at(w), _pay_at(w + 7));
  base := round(sales * (1 - (pl->>'bd_cut_pct')::numeric / 100), 2);
  for t in select * from jsonb_array_elements(pl->'bd_tiers') loop
    if sales >= (t->>0)::numeric then rate := (t->>1)::numeric;
    elsif nxt is null then nxt := jsonb_build_object('sales', (t->>0)::numeric, 'rate', (t->>1)::numeric);
    end if;
  end loop;
  return jsonb_build_object('sales', sales, 'cut', sales - base, 'base', base, 'rate', rate,
    'amount', round(base * rate / 100, 2), 'next', nxt);
end $$;

-- every role's month
create or replace function public._pay_month(m date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare pl jsonb := _pay_plan(); f timestamptz := _pay_at(m); t timestamptz := _pay_at((m + interval '1 month')::date);
  income numeric; costpct numeric; net numeric; rows jsonb := '[]'; p profiles; n int; sales numeric; base numeric; bonus numeric;
  mods jsonb := '{}'; tier jsonb; nxt jsonb; active int; team numeric; succ int; pct numeric; amt numeric;
begin
  income := _pay_income(f, t);
  costpct := (pl->>'fee_pct')::numeric + (pl->>'server_pct')::numeric;
  net := round(income * (1 - costpct / 100), 2);

  -- BD: the monthly bonus (the weekly commission is its own sheet)
  for p in select * from profiles where role = 'bd' and deleted_at is null order by username loop
    sales := _pay_users_sales(p.id, f, t);
    base := round(sales * (1 - (pl->>'bd_cut_pct')::numeric / 100), 2);
    pct := case when sales >= (pl->>'bd_month_min')::numeric then (pl->>'bd_month_pct')::numeric else 0 end;
    rows := rows || _pay_person(p, 'bd', jsonb_build_object('sales', sales, 'base', base, 'rate', pct, 'amount', round(base * pct / 100, 2),
      'target', (pl->>'bd_month_min')::numeric));
  end loop;

  -- Moderator: own team's net, and a bonus when both the sales and the active-BD targets are met
  for p in select * from profiles where role = 'moderator' and deleted_at is null order by username loop
    select coalesce(sum(x.s), 0), count(*) filter (where x.s >= (pl->>'active_bd_min')::numeric) into team, active
      from (select _pay_users_sales(b.id, f, t) s from profiles b join pay_team pt on pt.user_id = b.id and pt.reports_to = p.id
             where b.role = 'bd' and b.deleted_at is null) x;
    bonus := 0; nxt := null;
    for tier in select * from jsonb_array_elements(pl->'mod_tiers') loop
      if team >= (tier->>0)::numeric and active >= (tier->>1)::int then bonus := (tier->>2)::numeric;
      elsif nxt is null then nxt := jsonb_build_object('sales', (tier->>0)::numeric, 'count', (tier->>1)::int, 'bonus', (tier->>2)::numeric);
      end if;
    end loop;
    base := round(team * (1 - costpct / 100), 2);
    pct := (pl->>'mod_pct')::numeric + bonus;
    mods := mods || jsonb_build_object(p.id::text, jsonb_build_object('sales', team, 'ok', bonus > 0,
      'si', (select reports_to from pay_team where user_id = p.id)));
    rows := rows || _pay_person(p, 'moderator', jsonb_build_object('sales', team, 'base', base, 'rate', pct, 'bonus_rate', bonus,
      'count', active, 'amount', round(base * pct / 100, 2), 'next', nxt));
  end loop;

  -- Superintendent: the post's share is divided; each one's bonus follows their own moderators
  select count(*) into n from profiles where role = 'superintendent' and deleted_at is null;
  for p in select * from profiles where role = 'superintendent' and deleted_at is null order by username loop
    select coalesce(sum((e.value->>'sales')::numeric), 0), count(*) filter (where (e.value->>'ok')::boolean) into team, succ
      from jsonb_each(mods) e where n = 1 or e.value->>'si' = p.id::text;
    bonus := 0; nxt := null;
    for tier in select * from jsonb_array_elements(pl->'si_tiers') loop
      if team >= (tier->>0)::numeric and succ >= (tier->>1)::int then bonus := (tier->>2)::numeric;
      elsif nxt is null then nxt := jsonb_build_object('sales', (tier->>0)::numeric, 'count', (tier->>1)::int, 'bonus', (tier->>2)::numeric);
      end if;
    end loop;
    pct := (pl->>'si_pct')::numeric + bonus;
    rows := rows || _pay_person(p, 'superintendent', jsonb_build_object('sales', team, 'base', net, 'rate', pct, 'bonus_rate', bonus,
      'count', succ, 'share_of', n, 'amount', round(net * pct / 100 / n, 2), 'next', nxt));
  end loop;

  select count(*) into n from pay_team pt join profiles u on u.id = pt.user_id where pt.cs and u.deleted_at is null;
  for p in select u.* from profiles u join pay_team pt on pt.user_id = u.id where pt.cs and u.deleted_at is null order by u.username loop
    rows := rows || _pay_person(p, 'cs', jsonb_build_object('base', net, 'rate', (pl->>'cs_pct')::numeric, 'share_of', n,
      'amount', round(net * (pl->>'cs_pct')::numeric / 100 / n, 2)));
  end loop;

  for p in select * from profiles where role = 'admin' and deleted_at is null order by is_owner desc, username loop
    select count(*) into n from profiles where role = 'admin' and deleted_at is null and coalesce(is_owner, false) = coalesce(p.is_owner, false);
    pct := (case when p.is_owner then pl->>'sa_pct' else pl->>'admin_pct' end)::numeric;
    rows := rows || _pay_person(p, case when p.is_owner then 'superadmin' else 'admin' end,
      jsonb_build_object('base', net, 'rate', pct, 'share_of', n, 'amount', round(net * pct / 100 / n, 2)));
  end loop;

  return jsonb_build_object('income', income, 'net', net, 'cost', income - net, 'rows', rows);
end $$;

revoke all on function public._pay_plan(), public._pay_bdt(numeric, text), public._pay_sales(timestamptz, timestamptz),
  public._pay_income(timestamptz, timestamptz), public._pay_users_sales(uuid, timestamptz, timestamptz),
  public._pay_person(profiles, text, jsonb), public._pay_bd_week(uuid, date), public._pay_month(date) from public, anon, authenticated;

-- paid lines next to the counted ones
create or replace function public._pay_mark_rows(p_rows jsonb, p_kind text, p_period date) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(r.value || jsonb_build_object('paid',
           (select jsonb_build_object('amount', s.amount, 'ref', s.ref, 'at', s.paid_at) from staff_salary_paid s
             where s.user_id = (r.value->>'user_id')::uuid and s.kind = p_kind and s.period = p_period)) order by r.ordinality), '[]'::jsonb)
    from jsonb_array_elements(p_rows) with ordinality r
$$;

create or replace function public._pay_sheet(p_kind text, p_date date) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare d date; e date; j jsonb; rows jsonb := '[]'; p profiles; w date; weeks numeric := 0;
begin
  if p_kind = 'week' then
    d := p_date - extract(dow from p_date)::int; e := d + 7;
    for p in select * from profiles where role = 'bd' and deleted_at is null order by username loop
      rows := rows || _pay_person(p, 'bd', _pay_bd_week(p.id, d));
    end loop;
    j := jsonb_build_object('income', _pay_income(_pay_at(d), _pay_at(e)));
  elsif p_kind = 'month' then
    d := date_trunc('month', p_date)::date; e := (d + interval '1 month')::date;
    j := _pay_month(d);
    rows := j->'rows';
    -- weeks that start in this month, so the fund shows what is really left
    w := d + ((7 - extract(dow from d)::int) % 7);
    while w < e loop
      weeks := weeks + coalesce((select sum((_pay_bd_week(id, w)->>'amount')::numeric) from profiles where role = 'bd' and deleted_at is null), 0);
      w := w + 7;
    end loop;
    j := j || jsonb_build_object('bd_weeks', weeks, 'fund',
      (j->>'net')::numeric - weeks - coalesce((select sum((x->>'amount')::numeric) from jsonb_array_elements(rows) x), 0));
  else
    raise exception 'unknown period';
  end if;
  return j || jsonb_build_object('kind', p_kind, 'period', d, 'end', e - 1,
    'finished', _pay_at(e) <= now(), 'rows', _pay_mark_rows(rows, p_kind, d));
end $$;
revoke all on function public._pay_mark_rows(jsonb, text, date), public._pay_sheet(text, date) from public, anon, authenticated;

create or replace function public.admin_pay_sheet(p_kind text default 'month', p_date date default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_super_admin() then raise exception 'Super Admin or Admin only'; end if;
  return _pay_sheet(p_kind, coalesce(p_date, (now() at time zone 'Asia/Dhaka')::date))
    || jsonb_build_object('plan', _pay_plan(), 'owner', is_owner());
end $$;

-- p_expect: the amount that was on screen; if it changed meanwhile nothing is marked
create or replace function public.admin_pay_mark(p_user uuid, p_kind text, p_date date, p_ref text, p_expect numeric) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s jsonb; r jsonb; amt numeric;
begin
  if not is_super_admin() then raise exception 'Super Admin or Admin only'; end if;
  if coalesce(trim(p_ref), '') = '' then raise exception 'Enter the transaction ID of the payment'; end if;
  perform pg_advisory_xact_lock(hashtextextended('salary' || p_user::text, 0));
  s := _pay_sheet(p_kind, p_date);
  if not (s->>'finished')::boolean then raise exception 'This period has not ended yet'; end if;
  select x into r from jsonb_array_elements(s->'rows') x where x->>'user_id' = p_user::text;
  if r is null then raise exception 'not found'; end if;
  if jsonb_typeof(r->'paid') = 'object' then raise exception 'Already paid'; end if;
  if r->>'role' in ('admin', 'superadmin') and not is_owner() then raise exception 'Only the Super Admin can pay this'; end if;
  amt := (r->>'amount')::numeric;
  if amt <= 0 then raise exception 'Nothing is owed for this period'; end if;
  if amt is distinct from p_expect then raise exception 'The amount changed to % taka — reload and check again', amt; end if;
  insert into staff_salary_paid(user_id, kind, period, role, amount, ref, detail, paid_by)
  values (p_user, p_kind, (s->>'period')::date, r->>'role', amt, trim(p_ref), r - 'paid', auth.uid());
  perform _audit('salary_paid', p_user::text, jsonb_build_object('kind', p_kind, 'period', s->>'period', 'bdt', amt, 'ref', trim(p_ref)));
  perform _notify(p_user, 'Salary sent 💸', amt || ' taka for ' || case when p_kind = 'week'
      then 'the week of ' || to_char((s->>'period')::date, 'DD Mon') else to_char((s->>'period')::date, 'FMMonth YYYY') end || '.',
    jsonb_build_object('type', 'payout'));
  return jsonb_build_object('paid_bdt', amt);
end $$;

-- the team tree: BD under a moderator, moderator under a superintendent, and the CS team
create or replace function public.admin_pay_team() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_super_admin() then raise exception 'Super Admin or Admin only'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('user_id', p.id, 'username', p.username, 'public_id', p.public_id,
      'role', p.role, 'reports_to', t.reports_to, 'cs', coalesce(t.cs, false))
      order by array_position(array['superintendent', 'moderator', 'bd']::text[], p.role::text), p.username)
    from profiles p left join pay_team t on t.user_id = p.id
   where p.deleted_at is null and (p.role in ('superintendent', 'moderator', 'bd') or t.cs)), '[]'::jsonb);
end $$;

create or replace function public.admin_pay_set_lead(p_user uuid, p_lead uuid) returns void
language plpgsql security definer set search_path = public as $$
declare mine text; theirs text;
begin
  if not is_super_admin() then raise exception 'Super Admin or Admin only'; end if;
  select role::text into mine from profiles where id = p_user;
  select role::text into theirs from profiles where id = p_lead;
  if p_lead is not null and not ((mine = 'bd' and theirs = 'moderator') or (mine = 'moderator' and theirs = 'superintendent')) then
    raise exception 'A BD goes under a Moderator, a Moderator under a Superintendent';
  end if;
  insert into pay_team(user_id, reports_to) values (p_user, p_lead) on conflict (user_id) do update set reports_to = excluded.reports_to;
  perform _audit('salary_team', p_user::text, jsonb_build_object('lead', p_lead));
end $$;

create or replace function public.admin_pay_set_cs(p_public_id bigint, p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
declare u profiles;
begin
  if not is_super_admin() then raise exception 'Super Admin or Admin only'; end if;
  select * into u from profiles where public_id = p_public_id and deleted_at is null;
  if u.id is null then raise exception 'No user with that ID'; end if;
  if p_on and u.role in ('admin', 'superintendent', 'moderator', 'bd') then raise exception 'This person already has a paid post'; end if;
  insert into pay_team(user_id, cs) values (u.id, p_on) on conflict (user_id) do update set cs = excluded.cs;
  perform _audit('salary_cs', u.id::text, jsonb_build_object('on', p_on));
end $$;

-- the percentages; only the Super Admin changes them
create or replace function public.admin_pay_set_plan(p_changes jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k text; v jsonb; pl jsonb := _pay_plan();
begin
  if not is_owner() then raise exception 'only the Super Admin can change the percentages'; end if;
  for k, v in select * from jsonb_each(p_changes) loop
    if k not in ('fee_pct', 'server_pct', 'sa_pct', 'admin_pct', 'fund_pct', 'si_pct', 'mod_pct', 'cs_pct', 'bd_cut_pct', 'bd_month_pct')
       or jsonb_typeof(v) <> 'number' or (v #>> '{}')::numeric not between 0 and 100 then
      raise exception 'not a valid percentage: %', k;
    end if;
    pl := pl || jsonb_build_object(k, v);
  end loop;
  if (pl->>'fee_pct')::numeric + (pl->>'server_pct')::numeric >= 100
     or (pl->>'sa_pct')::numeric + (pl->>'admin_pct')::numeric + (pl->>'fund_pct')::numeric + (pl->>'si_pct')::numeric
        + (pl->>'mod_pct')::numeric + (pl->>'cs_pct')::numeric > 90 then
    raise exception 'these percentages give away too much';
  end if;
  update pay_config set plan = pl where id;
  perform _audit('salary_plan', 'plan', p_changes);
  return pl;
end $$;

-- in the app: a staff member sees only their own line
create or replace function public.my_pay() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare me profiles; is_cs boolean; today date := (now() at time zone 'Asia/Dhaka')::date;
  weeks jsonb := '[]'; months jsonb := '[]'; i int; d date; r jsonb; paid jsonb; pl jsonb := _pay_plan();
begin
  select * into me from profiles where id = auth.uid();
  if me.id is null then raise exception 'sign in first'; end if;
  select coalesce(bool_or(cs), false) into is_cs from pay_team where user_id = me.id;
  if me.role::text not in ('admin', 'superintendent', 'moderator', 'bd') and not is_cs then
    return jsonb_build_object('role', null);
  end if;
  if me.role::text = 'bd' then
    for i in 0..4 loop
      d := _pay_week(now()) - 7 * i;
      select jsonb_build_object('amount', s.amount, 'ref', s.ref, 'at', s.paid_at) into paid from staff_salary_paid s
       where s.user_id = me.id and s.kind = 'week' and s.period = d;
      weeks := weeks || jsonb_build_array(_pay_bd_week(me.id, d) || jsonb_build_object('period', d, 'finished', i > 0, 'paid', paid));
    end loop;
  end if;
  for i in 0..2 loop
    d := (date_trunc('month', today) - make_interval(months => i))::date;
    select x into r from jsonb_array_elements(_pay_month(d)->'rows') x where x->>'user_id' = me.id::text limit 1;
    select jsonb_build_object('amount', s.amount, 'ref', s.ref, 'at', s.paid_at) into paid from staff_salary_paid s
     where s.user_id = me.id and s.kind = 'month' and s.period = d;
    if r is not null then
      months := months || jsonb_build_array(r || jsonb_build_object('period', d, 'finished', i > 0, 'paid', paid));
    end if;
  end loop;
  return jsonb_build_object('role', case when me.role::text = 'admin' then case when me.is_owner then 'superadmin' else 'admin' end
        when me.role::text in ('superintendent', 'moderator', 'bd') then me.role::text else 'cs' end,
    'code', me.public_id, 'weeks', weeks, 'months', months,
    'bd_cut_pct', pl->'bd_cut_pct', 'bd_tiers', pl->'bd_tiers', 'bd_month_min', pl->'bd_month_min', 'bd_month_pct', pl->'bd_month_pct');
end $$;

revoke all on function public.admin_pay_sheet(text, date), public.admin_pay_mark(uuid, text, date, text, numeric), public.admin_pay_team(),
  public.admin_pay_set_lead(uuid, uuid), public.admin_pay_set_cs(bigint, boolean), public.admin_pay_set_plan(jsonb), public.my_pay() from public, anon;
grant execute on function public.admin_pay_sheet(text, date), public.admin_pay_mark(uuid, text, date, text, numeric), public.admin_pay_team(),
  public.admin_pay_set_lead(uuid, uuid), public.admin_pay_set_cs(bigint, boolean), public.admin_pay_set_plan(jsonb), public.my_pay() to authenticated;

-- BD and Moderator are paid from the salary sheet only: the old weekly pay cannot pay them a second time
do $$
declare s text; t text;
begin
  -- the old weekly pay is not installed on every database
  if to_regprocedure('public.admin_staff_pay(uuid, timestamptz, text, numeric)') is null then return; end if;
  s := pg_get_functiondef('public.admin_staff_pay(uuid, timestamptz, text, numeric)'::regprocedure);
  t := replace(s, 'perform _pay_check(p_user);',
    'if exists (select 1 from profiles where id = p_user and role in (''bd'', ''moderator'')) then raise exception ''BD and Moderator are paid from the Salary page''; end if;
  perform _pay_check(p_user);');
  if t = s then raise exception 'admin_staff_pay line not found'; end if;
  execute t;
end $$;
