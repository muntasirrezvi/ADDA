-- Earnings (paid by hand by the Adda team, never withdrawn in the app):
--   10% of every purchase by people you invited (referral_earnings, as before)
--   + a monthly bonus: 3% of everything your invited people bought in the whole month
insert into app_settings(key, value) values ('referral_monthly_pct', '0.03'::jsonb) on conflict (key) do nothing;

create table if not exists public.referral_bonus_paid (
  referrer_id uuid not null references public.profiles(id) on delete cascade,
  month date not null,
  purchases_bdt numeric(14, 2) not null,
  bdt numeric(12, 2) not null,
  paid_at timestamptz not null default now(),
  paid_by uuid references public.profiles(id) on delete set null,
  note text,
  primary key (referrer_id, month)
);
alter table public.referral_bonus_paid enable row level security;
do $$ begin
  if not exists (select 1 from pg_policies where tablename = 'referral_bonus_paid' and policyname = 'bonus_read') then
    create policy bonus_read on public.referral_bonus_paid for select to authenticated using (referrer_id = auth.uid() or is_finance());
  end if;
end $$;
grant select on public.referral_bonus_paid to authenticated;

-- first day of the month (Dhaka time) that a moment falls in
create or replace function public._dhaka_month(t timestamptz) returns date
language sql immutable as $$ select date_trunc('month', t at time zone 'Asia/Dhaka')::date $$;

-- one person's months: what their people bought, the 10% commission and the monthly bonus
create or replace function public._referral_months(p_user uuid, p_n int default 6)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'month', m.mon,
      'finished', m.mon < _dhaka_month(now()),
      'purchases_bdt', coalesce(e.purchases, 0),
      'commission_bdt', coalesce(e.commission, 0),
      'bonus_bdt', coalesce(b.bdt, round(coalesce(e.purchases, 0) * setting_num('referral_monthly_pct', 0.03), 2)),
      'bonus_paid', b.referrer_id is not null,
      'paid_at', b.paid_at) order by m.mon desc), '[]'::jsonb)
  from (select (_dhaka_month(now()) - make_interval(months => g))::date mon from generate_series(0, greatest(p_n, 1) - 1) g) m
  left join lateral (select sum(paid_bdt) purchases, sum(bdt) commission from referral_earnings r
                      where r.referrer_id = p_user and r.status <> 'void' and _dhaka_month(r.created_at) = m.mon) e on true
  left join referral_bonus_paid b on b.referrer_id = p_user and b.month = m.mon
$$;
revoke execute on function public._referral_months(uuid, int) from public, anon, authenticated;

create or replace function public.my_referrals()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'code', (select public_id from profiles where id = auth.uid()),
    'pct', setting_num('referral_pct', 0.10),
    'monthly_pct', setting_num('referral_monthly_pct', 0.03),
    'months', _referral_months(auth.uid(), 6),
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

-- console: monthly bonus for every inviter in a month, and marking it paid (after paying by hand)
create or replace function public.admin_referral_bonuses(p_month date default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare m date := coalesce(date_trunc('month', p_month)::date, (_dhaka_month(now()) - interval '1 month')::date);
begin
  if not is_finance() then raise exception 'admin or manager only'; end if;
  return jsonb_build_object('month', m, 'finished', m < _dhaka_month(now()), 'pct', setting_num('referral_monthly_pct', 0.03),
    'rows', coalesce((select jsonb_agg(x order by (x->>'purchases_bdt')::numeric desc) from (
      select jsonb_build_object('referrer_id', p.id, 'username', p.username, 'public_id', p.public_id, 'role', p.role, 'verified', p.verified,
        'people', (select count(*) from profiles q where q.referred_by = p.id),
        'purchases_bdt', t.purchases, 'commission_bdt', t.commission,
        'bonus_bdt', coalesce(b.bdt, round(t.purchases * setting_num('referral_monthly_pct', 0.03), 2)),
        'paid', b.referrer_id is not null, 'paid_at', b.paid_at, 'note', b.note) x
      from (select referrer_id, sum(paid_bdt) purchases, sum(bdt) commission from referral_earnings
             where status <> 'void' and _dhaka_month(created_at) = m group by referrer_id) t
      join profiles p on p.id = t.referrer_id
      left join referral_bonus_paid b on b.referrer_id = p.id and b.month = m) y), '[]'::jsonb));
end $$;

create or replace function public.admin_referral_bonus_pay(p_referrer uuid, p_month date, p_note text default null)
returns numeric language plpgsql security definer set search_path = public as $$
declare m date := date_trunc('month', p_month)::date; pur numeric; amt numeric;
begin
  if not is_finance() then raise exception 'admin or manager only'; end if;
  if p_referrer = auth.uid() then raise exception 'you cannot pay yourself'; end if;
  if m >= _dhaka_month(now()) then raise exception 'this month is not over yet'; end if;
  select coalesce(sum(paid_bdt), 0) into pur from referral_earnings
   where referrer_id = p_referrer and status <> 'void' and _dhaka_month(created_at) = m;
  amt := round(pur * setting_num('referral_monthly_pct', 0.03), 2);
  if amt <= 0 then raise exception 'no bonus for this month'; end if;
  if not is_owner() and amt >= setting_num('finance_owner_bdt', 5000) then raise exception 'this bonus is ৳% — ask the owner to mark it paid', amt; end if;
  insert into referral_bonus_paid(referrer_id, month, purchases_bdt, bdt, paid_by, note) values (p_referrer, m, pur, amt, auth.uid(), p_note);
  perform _notify(p_referrer, 'Monthly bonus paid 💰', '৳' || amt || ' bonus for ' || to_char(m, 'Mon YYYY') || ' was sent to you.', jsonb_build_object('type', 'referral'));
  perform _audit('referral_bonus_pay', p_referrer::text, jsonb_build_object('month', m, 'bdt', amt, 'note', p_note));
  return amt;
exception when unique_violation then raise exception 'this month is already marked paid';
end $$;
grant execute on function public.admin_referral_bonuses(date) to authenticated;
grant execute on function public.admin_referral_bonus_pay(uuid, date, text) to authenticated;
