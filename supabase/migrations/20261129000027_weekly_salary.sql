-- Weekly referral salary.
-- Week = Saturday 00:00 to Friday 23:59 (Bangladesh time).
-- Salary = 10% commission on everything the people you invited bought that week
--        + a level bonus when the week's targets are reached (paying referrals and referral sales in taka).
-- Staff with finance rights see one sheet per week and mark each line paid (paid by hand, in taka).

insert into public.app_settings(key, value) values
  ('salary_levels', '[
    {"lv":1,"payers":2,"sales":1000,"bonus":50},
    {"lv":2,"payers":3,"sales":2500,"bonus":150},
    {"lv":3,"payers":5,"sales":5000,"bonus":350},
    {"lv":4,"payers":8,"sales":10000,"bonus":800},
    {"lv":5,"payers":12,"sales":20000,"bonus":1800},
    {"lv":6,"payers":18,"sales":35000,"bonus":3500},
    {"lv":7,"payers":25,"sales":60000,"bonus":6500},
    {"lv":8,"payers":35,"sales":100000,"bonus":12000}
  ]'::jsonb)
on conflict (key) do nothing;

create table if not exists public.salary_sheets (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  week_start timestamptz not null,
  payers int not null default 0,
  new_refs int not null default 0,
  sales_bdt numeric(14, 2) not null default 0,
  commission_bdt numeric(14, 2) not null default 0,
  level int not null default 0,
  bonus_bdt numeric(14, 2) not null default 0,
  total_bdt numeric(14, 2) not null default 0,
  status text not null default 'pending' check (status in ('pending', 'paid')),
  paid_at timestamptz,
  paid_by uuid references public.profiles(id) on delete set null,
  note text,
  unique (user_id, week_start)
);
alter table public.salary_sheets enable row level security;
do $$ begin
  create policy salary_read on public.salary_sheets for select to authenticated using (user_id = auth.uid() or public.is_finance());
exception when duplicate_object then null; end $$;
revoke all on public.salary_sheets from anon, authenticated;
grant select on public.salary_sheets to authenticated;
create index if not exists referral_earnings_week_idx on public.referral_earnings(referrer_id, created_at);

-- Saturday 00:00 Bangladesh time of the week that contains p_at
create or replace function public._salary_week(p_at timestamptz default now())
returns timestamptz language sql stable set search_path = public as $$
  select ((d - ((extract(dow from d)::int + 1) % 7))::timestamp) at time zone 'Asia/Dhaka'
    from (select (p_at at time zone 'Asia/Dhaka')::date d) x
$$;

-- one person's numbers for one week
create or replace function public._salary_calc(p_user uuid, p_week timestamptz)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  w0 timestamptz := _salary_week(p_week);
  w1 timestamptz := _salary_week(p_week) + interval '7 days';
  payers int; sales numeric; comm numeric; pend numeric; newr int;
  lv jsonb := setting_json('salary_levels', '[]');
  level int := 0; bonus numeric := 0; nxt jsonb; x jsonb;
begin
  select count(distinct buyer_id), coalesce(sum(paid_bdt), 0), coalesce(sum(bdt), 0), coalesce(sum(bdt) filter (where status = 'pending'), 0)
    into payers, sales, comm, pend
    from referral_earnings where referrer_id = p_user and status <> 'void' and created_at >= w0 and created_at < w1;
  select count(*) into newr from profiles where referred_by = p_user and referred_at >= w0 and referred_at < w1;
  for x in select * from jsonb_array_elements(lv) order by (value->>'lv')::int loop
    if payers >= (x->>'payers')::int and sales >= (x->>'sales')::numeric then
      level := (x->>'lv')::int; bonus := (x->>'bonus')::numeric;
    elsif nxt is null then
      nxt := x;
    end if;
  end loop;
  return jsonb_build_object('week_start', w0, 'week_end', w1, 'payers', payers, 'new_refs', newr, 'sales', sales,
    'commission', comm, 'commission_pending', pend, 'level', level, 'bonus', bonus, 'total', comm + bonus,
    'next', nxt, 'finished', w1 <= now());
end $$;

-- the app: this week live, the level table and past weeks
create or replace function public.my_salary()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); w timestamptz := _salary_week(now()); hist jsonb := '[]'; i int; c jsonb; s salary_sheets;
begin
  if me is null then raise exception 'sign in first'; end if;
  for i in 1..8 loop
    c := _salary_calc(me, w - make_interval(days => 7 * i));
    select * into s from salary_sheets where user_id = me and week_start = w - make_interval(days => 7 * i);
    if found then
      c := c || jsonb_build_object('level', s.level, 'bonus', s.bonus_bdt, 'total', s.total_bdt, 'status', s.status, 'paid_at', s.paid_at);
    else
      c := c || jsonb_build_object('status', case when (c->>'total')::numeric > 0 then 'pending' else 'none' end);
    end if;
    if (c->>'total')::numeric > 0 or (c->>'new_refs')::int > 0 then hist := hist || jsonb_build_array(c); end if;
  end loop;
  return jsonb_build_object('current', _salary_calc(me, now()), 'levels', setting_json('salary_levels', '[]'),
    'pct', setting_num('referral_pct', 0.10), 'history', hist);
end $$;

-- the console: build (or refresh) the sheet for one week. Paid lines are never changed.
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
        'id', s.id, 'user_id', s.user_id, 'username', p.username, 'public_id', p.public_id, 'role', p.role,
        'phone', (select phone from profile_private where user_id = p.id),
        'payers', s.payers, 'new_refs', s.new_refs, 'sales', s.sales_bdt, 'commission', s.commission_bdt,
        'level', s.level, 'bonus', s.bonus_bdt, 'total', s.total_bdt, 'status', s.status, 'paid_at', s.paid_at, 'note', s.note)
        order by s.total_bdt desc)
      from salary_sheets s join profiles p on p.id = s.user_id where s.week_start = w0), '[]'::jsonb),
    'weeks', coalesce((select jsonb_agg(jsonb_build_object('week_start', week_start, 'total', t, 'unpaid', u) order by week_start desc)
      from (select week_start, sum(total_bdt) t, sum(total_bdt) filter (where status = 'pending') u
              from salary_sheets group by week_start order by week_start desc limit 26) z), '[]'::jsonb));
end $$;

-- mark one line paid; the week's commissions are marked paid too, so they are never paid twice
create or replace function public.admin_salary_pay(p_id bigint, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare s salary_sheets;
begin
  if not is_finance() then raise exception 'admins only'; end if;
  select * into s from salary_sheets where id = p_id for update;
  if not found then raise exception 'sheet line not found'; end if;
  if s.status = 'paid' then raise exception 'already paid'; end if;
  if s.week_start + interval '7 days' > now() then raise exception 'this week is not finished yet'; end if;
  update referral_earnings set status = 'paid', paid_at = now(), paid_by = auth.uid(), note = coalesce(p_note, 'weekly salary')
   where referrer_id = s.user_id and status = 'pending' and created_at >= s.week_start and created_at < s.week_start + interval '7 days';
  update salary_sheets set status = 'paid', paid_at = now(), paid_by = auth.uid(), note = p_note where id = p_id returning * into s;
  perform _audit('salary_paid', s.user_id::text, jsonb_build_object('week', s.week_start, 'bdt', s.total_bdt, 'note', p_note));
  perform _notify(s.user_id, 'Weekly salary paid 💸',
    s.total_bdt || ' taka has been paid to you for the week of ' || to_char(s.week_start at time zone 'Asia/Dhaka', 'DD Mon') ||
    case when s.level > 0 then ' (Level ' || s.level || ' bonus included)' else '' end || '.', jsonb_build_object('type', 'referral'));
  return to_jsonb(s);
end $$;

revoke all on function public._salary_calc(uuid, timestamptz) from public, anon, authenticated;
revoke all on function public.my_salary(), public.admin_salary_sheet(timestamptz), public.admin_salary_pay(bigint, text) from public, anon;
grant execute on function public.my_salary(), public.admin_salary_sheet(timestamptz), public.admin_salary_pay(bigint, text), public._salary_week(timestamptz) to authenticated;
