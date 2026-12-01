-- Referral commission is paid only on money the company really received.
--  * an agent (or anyone) never earns commission on coins they sold or approved themselves
--  * coins moved by agents or staff (agent_buy / store_transfer) earn no commission unless the owner turns on referral_on_agent_sales
--  * the commissions already created this way are voided

insert into public.app_settings(key, value) values ('referral_on_agent_sales', 'false') on conflict (key) do nothing;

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
      if new.kind <> 'gift_sent' then
        insert into room_game_log(room_id, user_id, amount) values (rid, new.user_id, amt);
      end if;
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
    -- referral commission, in taka — only on money the company really received
    if ref is not null and ref <> new.user_id then
      paid := null;
      if new.kind = 'topup' and new.ref ~ '^[0-9a-f-]{36}$' then
        -- a top-up order: the taka the buyer paid, unless the inviter approved it himself
        select * into o from topup_orders where id = new.ref::uuid;
        if found and o.currency = 'BDT' and o.handled_by is distinct from ref then paid := o.amount; end if;
      elsif new.kind = 'topup' then
        -- a store or gateway purchase
        paid := round(new.coins * setting_num('coin_bdt_rate', 0.00004), 2);
      elsif new.kind in ('agent_buy', 'store_transfer')
            and coalesce(setting('referral_on_agent_sales'), 'false'::jsonb) = 'true'::jsonb
            and new.ref ~ '^[0-9a-f-]{36}$' and new.ref::uuid <> ref
            and exists (select 1 from profiles where id = new.ref::uuid and role = 'agent') then
        -- coins sold by an agent (off by default: the company already earned when the agent bought stock)
        paid := round(new.coins * setting_num('coin_bdt_rate', 0.00004), 2);
      end if;
      if paid is not null and paid > 0 then
        insert into referral_earnings(referrer_id, buyer_id, tx_id, coins, paid_bdt, bdt)
        values (ref, new.user_id, new.id, new.coins, paid, round(paid * setting_num('referral_pct', 0.10), 2));
      end if;
    end if;
  end if;
  return new;
end $$;

update public.referral_earnings e set status = 'void', note = 'not a real purchase (coins moved by agent/staff)'
  from public.transactions t
 where t.id = e.tx_id and e.status = 'pending' and t.kind in ('agent_buy', 'store_transfer');

-- hide empty lines (e.g. after voided commissions)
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
      from salary_sheets s join profiles p on p.id = s.user_id where s.week_start = w0 and (s.total_bdt > 0 or s.status = 'paid')), '[]'::jsonb),
    'weeks', coalesce((select jsonb_agg(jsonb_build_object('week_start', week_start, 'total', t, 'unpaid', u) order by week_start desc)
      from (select week_start, sum(total_bdt) t, sum(total_bdt) filter (where status = 'pending') u
              from salary_sheets group by week_start order by week_start desc limit 26) z), '[]'::jsonb));
end $$;
