-- Weekly pay of appointed staff: the app only keeps the account, the team pays outside the app.
-- Hosts 30% of gifts paid with bought coins, BD/moderators 10% of their users' top-ups.

insert into app_settings(key, value) values ('host_share_pct', '0.3'::jsonb) on conflict (key) do nothing;

-- the host's part is 30% (it had become 40% when the coin rate changed)
do $$
declare f oid; s text; t text;
begin
  select oid into f from pg_proc where proname = 'send_gift' and pronamespace = 'public'::regnamespace;
  s := pg_get_functiondef(f);
  t := replace(s, 'elig := least(dia, floor(per * share * wd_rate)::bigint);',
    'elig := least(dia, floor(per * share * (case when g.category = ''lucky'' then wd_rate else setting_num(''host_share_pct'', 0.30) * setting_num(''diamonds_per_usd'', 625000) / setting_num(''coins_per_usd'', 100000) end))::bigint);');
  if t = s then raise exception 'send_gift share line not found'; end if;
  execute t;
end $$;

alter table public.diamond_holds drop constraint if exists diamond_holds_status_check;
alter table public.diamond_holds add constraint diamond_holds_status_check check (status in ('pending','flagged','released','void','paid'));

create table if not exists public.staff_payments (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  week_start timestamptz not null,
  gift_bdt numeric(12,2) not null default 0,
  referral_bdt numeric(12,2) not null default 0,
  bonus_bdt numeric(12,2) not null default 0,
  total_bdt numeric(12,2) not null,
  ref text not null,
  paid_by uuid references public.profiles(id) on delete set null,
  paid_at timestamptz not null default now()
);
alter table public.staff_payments enable row level security;

-- diamonds that are counted for weekly pay cannot also be spent, exchanged or sent
create or replace function public._lock_pay_diamonds()
returns trigger language plpgsql security definer set search_path = public as $$
declare locked bigint;
begin
  if new.diamonds < old.diamonds and auth.uid() = new.user_id then
    select coalesce(sum(diamonds), 0) into locked from diamond_holds where host_id = new.user_id and status in ('pending','flagged','released');
    if new.diamonds < locked then
      raise exception '% diamonds are counted in your weekly pay and cannot be used', locked;
    end if;
  end if;
  return new;
end $$;
revoke all on function public._lock_pay_diamonds() from public, anon, authenticated;
drop trigger if exists lock_pay_diamonds on public.wallets;
create trigger lock_pay_diamonds before update of diamonds on public.wallets for each row execute function public._lock_pay_diamonds();

-- one person, one week: what is still unpaid
create or replace function public._staff_week(p_user uuid, w0 timestamptz)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare w1 timestamptz := w0 + interval '7 days'; h record; r record; bonus numeric := 0; paid numeric;
begin
  select coalesce(sum(g.total) filter (where d.status in ('pending','released')), 0) coins,
         count(*) filter (where d.status in ('pending','released')) gifts,
         coalesce(sum(d.diamonds) filter (where d.status in ('pending','released')), 0) diamonds,
         coalesce(sum(d.bdt) filter (where d.status in ('pending','released')), 0) bdt,
         coalesce(sum(d.bdt) filter (where d.status = 'flagged'), 0) flagged
    into h from diamond_holds d left join gift_events g on g.id = d.gift_event_id
   where d.host_id = p_user and d.created_at >= w0 and d.created_at < w1;
  select coalesce(sum(coins), 0) coins, coalesce(sum(paid_bdt), 0) sales, coalesce(sum(bdt), 0) bdt, count(distinct buyer_id) buyers
    into r from referral_earnings where referrer_id = p_user and status = 'pending' and created_at >= w0 and created_at < w1;
  if coalesce(setting('referral_salary_enabled'), 'false'::jsonb) = 'true'::jsonb
     and not exists (select 1 from salary_sheets where user_id = p_user and week_start = w0 and status = 'paid') then
    bonus := coalesce((_salary_calc(p_user, w0)->>'bonus')::numeric, 0);
  end if;
  select coalesce(sum(total_bdt), 0) into paid from staff_payments where user_id = p_user and week_start = w0;
  return jsonb_build_object('gift_coins', h.coins, 'gifts', h.gifts, 'gift_diamonds', h.diamonds, 'gift_bdt', h.bdt, 'flagged_bdt', h.flagged,
    'buyer_coins', r.coins, 'buyers', r.buyers, 'sales_bdt', r.sales, 'referral_bdt', r.bdt, 'bonus_bdt', bonus,
    'total_bdt', h.bdt + r.bdt + bonus, 'paid_bdt', paid);
end $$;
revoke all on function public._staff_week(uuid, timestamptz) from public, anon, authenticated;

create or replace function public.admin_staff_pay_sheet(p_week timestamptz default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare w0 timestamptz := _salary_week(coalesce(p_week, now() - interval '7 days')); w1 timestamptz; rows jsonb; older jsonb;
begin
  if not is_finance() then raise exception 'admin or superintendent only'; end if;
  w1 := w0 + interval '7 days';
  select coalesce(jsonb_agg(x.j order by (x.j->>'total_bdt')::numeric desc, x.j->>'username'), '[]'::jsonb) into rows from (
    select _staff_week(p.id, w0) || jsonb_build_object('user_id', p.id, 'username', p.username, 'public_id', p.public_id, 'verified', p.verified,
             'role', case when p.role in ('bd','moderator') then p.role::text
                          when exists (select 1 from hosts where user_id = p.id) then 'host' else p.role::text end) j
      from profiles p where p.id in (
        select user_id from hosts where status = 'active'
        union select id from profiles where role in ('bd','moderator') and deleted_at is null
        union select host_id from diamond_holds where created_at >= w0 and created_at < w1 and status <> 'void'
        union select referrer_id from referral_earnings where created_at >= w0 and created_at < w1 and status = 'pending'
        union select user_id from staff_payments where week_start = w0)
  ) x;
  select coalesce(jsonb_agg(week_start order by week_start desc), '[]'::jsonb) into older from (
    select _salary_week(created_at) week_start from diamond_holds where status in ('pending','released') and created_at < _salary_week(now())
    union select _salary_week(created_at) from referral_earnings where status = 'pending' and created_at < _salary_week(now())) z;
  return jsonb_build_object('week_start', w0, 'week_end', w1, 'finished', w1 <= now(), 'rows', rows, 'unpaid_weeks', older);
end $$;

-- the gifts and top-ups behind one line, to check before paying
create or replace function public.admin_staff_pay_detail(p_user uuid, p_week timestamptz)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare w0 timestamptz := _salary_week(p_week); w1 timestamptz;
begin
  if not is_finance() then raise exception 'admin or superintendent only'; end if;
  w1 := w0 + interval '7 days';
  return jsonb_build_object(
    'gifts', coalesce((select jsonb_agg(jsonb_build_object('at', d.created_at, 'from', p.username, 'coins', g.total, 'bdt', d.bdt, 'status', d.status) order by d.id desc)
        from diamond_holds d left join gift_events g on g.id = d.gift_event_id join profiles p on p.id = d.sender_id
       where d.host_id = p_user and d.created_at >= w0 and d.created_at < w1), '[]'::jsonb),
    'topups', coalesce((select jsonb_agg(jsonb_build_object('at', e.created_at, 'from', p.username, 'coins', e.coins, 'paid_bdt', e.paid_bdt, 'bdt', e.bdt, 'status', e.status) order by e.id desc)
        from referral_earnings e join profiles p on p.id = e.buyer_id
       where e.referrer_id = p_user and e.created_at >= w0 and e.created_at < w1), '[]'::jsonb),
    'payments', coalesce((select jsonb_agg(jsonb_build_object('at', paid_at, 'bdt', total_bdt, 'ref', ref) order by id desc)
        from staff_payments where user_id = p_user and week_start = w0), '[]'::jsonb));
end $$;

-- p_expect: the amount the admin saw; if it changed meanwhile nothing is marked
create or replace function public.admin_staff_pay(p_user uuid, p_week timestamptz, p_ref text, p_expect numeric)
returns jsonb language plpgsql security definer set search_path = public as $$
declare w0 timestamptz := _salary_week(p_week); j jsonb; total numeric; dia bigint; bal bigint; sid bigint; c jsonb;
begin
  if not is_finance() or not exists (select 1 from profiles where id = auth.uid() and role = 'admin') then raise exception 'only the admin can pay'; end if;
  if w0 + interval '7 days' > now() then raise exception 'this week is not finished yet'; end if;
  if coalesce(trim(p_ref), '') = '' then raise exception 'enter the transaction ID of the payment'; end if;
  perform _pay_check(p_user);
  perform pg_advisory_xact_lock(hashtextextended('staff_pay' || p_user::text, 0));
  perform 1 from diamond_holds where host_id = p_user and status in ('pending','released') for update;
  perform 1 from referral_earnings where referrer_id = p_user and status = 'pending' for update;
  j := _staff_week(p_user, w0); total := (j->>'total_bdt')::numeric;
  if total <= 0 then raise exception 'nothing is owed for this week'; end if;
  if total <> p_expect then raise exception 'the amount changed to % taka — reload and check again', total; end if;
  if not is_super_admin() and total >= setting_num('finance_owner_bdt', 5000) then raise exception 'payments from % taka need the Super Admin', setting_num('finance_owner_bdt', 5000); end if;
  insert into staff_payments(user_id, week_start, gift_bdt, referral_bdt, bonus_bdt, total_bdt, ref, paid_by)
  values (p_user, w0, (j->>'gift_bdt')::numeric, (j->>'referral_bdt')::numeric, (j->>'bonus_bdt')::numeric, total, trim(p_ref), auth.uid());
  -- paid gifts leave the wallet as diamonds, so they are not earned twice
  dia := (j->>'gift_diamonds')::bigint;
  update diamond_holds set status = 'paid' where host_id = p_user and status in ('pending','released') and created_at >= w0 and created_at < w0 + interval '7 days';
  select diamonds into bal from wallets where user_id = p_user for update;
  if least(dia, bal) > 0 then perform _wallet_add(p_user, 0, -least(dia, bal), 'staff_pay', 'week', jsonb_build_object('week', w0)); end if;
  update wallets set wd_diamonds = least(wd_diamonds, diamonds) where user_id = p_user;
  if (j->>'bonus_bdt')::numeric > 0 then
    c := _salary_calc(p_user, w0);
    insert into salary_sheets(user_id, week_start, payers, new_refs, sales_bdt, commission_bdt, level, bonus_bdt, total_bdt, status, paid_at, paid_by, note)
    values (p_user, w0, (c->>'payers')::int, (c->>'new_refs')::int, (c->>'sales')::numeric, (j->>'referral_bdt')::numeric, (c->>'level')::int,
            (c->>'bonus')::numeric, (j->>'referral_bdt')::numeric + (c->>'bonus')::numeric, 'paid', now(), auth.uid(), trim(p_ref))
    on conflict (user_id, week_start) do update set commission_bdt = excluded.commission_bdt, bonus_bdt = excluded.bonus_bdt,
      total_bdt = excluded.total_bdt, status = 'paid', paid_at = now(), paid_by = auth.uid(), note = excluded.note;
  else
    update salary_sheets set status = 'paid', paid_at = now(), paid_by = auth.uid(), note = trim(p_ref) where user_id = p_user and week_start = w0 and status = 'pending';
  end if;
  update referral_earnings set status = 'paid', paid_at = now(), paid_by = auth.uid(), note = trim(p_ref)
   where referrer_id = p_user and status = 'pending' and created_at >= w0 and created_at < w0 + interval '7 days';
  perform _audit('staff_paid', p_user::text, jsonb_build_object('week', w0, 'bdt', total, 'ref', p_ref));
  perform _notify(p_user, 'Weekly pay sent 💸', total || ' taka for the week of ' || to_char(w0 at time zone 'Asia/Dhaka', 'DD Mon') || '.', jsonb_build_object('type', 'payout'));
  return jsonb_build_object('paid_bdt', total);
end $$;

revoke all on function public.admin_staff_pay_sheet(timestamptz), public.admin_staff_pay_detail(uuid, timestamptz), public.admin_staff_pay(uuid, timestamptz, text, numeric) from public, anon;
grant execute on function public.admin_staff_pay_sheet(timestamptz), public.admin_staff_pay_detail(uuid, timestamptz), public.admin_staff_pay(uuid, timestamptz, text, numeric) to authenticated;

-- the older weekly sheet page must not pay commission that was already paid elsewhere
do $$
declare f record; s text; t text;
begin
  s := pg_get_functiondef('public._salary_pay_do(bigint,text)'::regprocedure);
  t := replace(s, 'update referral_earnings set status',
    'update salary_sheets set commission_bdt = (select coalesce(sum(bdt), 0) from referral_earnings where referrer_id = s.user_id and status = ''pending'' and created_at >= s.week_start and created_at < s.week_start + interval ''7 days'') where id = p_id;
  update salary_sheets set total_bdt = commission_bdt + bonus_bdt where id = p_id;
  select * into s from salary_sheets where id = p_id;
  update referral_earnings set status');
  if t = s then raise exception '_salary_pay_do line not found'; end if;
  execute t;
  s := pg_get_functiondef('public.admin_salary_sheet(timestamptz)'::regprocedure);
  t := replace(replace(s, '(c->>''commission'')::numeric', '(c->>''commission_pending'')::numeric'),
                 '(c->>''total'')::numeric', '(c->>''commission_pending'')::numeric + (c->>''bonus'')::numeric');
  if t = s then raise exception 'admin_salary_sheet line not found'; end if;
  execute t;
  -- the app's earnings screen keeps showing gifts after they are paid
  s := pg_get_functiondef('public.my_earnings()'::regprocedure);
  t := replace(s, '''pending'', ''flagged'', ''released''', '''pending'', ''flagged'', ''released'', ''paid''');
  if t = s then raise exception 'my_earnings line not found'; end if;
  execute t;
end $$;
