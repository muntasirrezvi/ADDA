-- Salaries paused for now (Rezvi will switch them back on): host salary and the invite/referral salary.
-- Turn back on: update app_settings set value = 'true' where key in ('host_salary_enabled', 'referral_salary_enabled');
update app_settings set value = 'false'::jsonb where key = 'host_salary_enabled';
insert into app_settings(key, value) values ('referral_salary_enabled', 'false'::jsonb)
  on conflict (key) do update set value = 'false'::jsonb;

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
    if ref is not null and ref <> new.user_id and coalesce(setting('referral_salary_enabled'), 'true'::jsonb) = 'true'::jsonb then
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
  return jsonb_build_object('enabled', coalesce(setting('referral_salary_enabled'), 'true'::jsonb) = 'true'::jsonb, 'current', _salary_calc(me, now()), 'levels', setting_json('salary_levels', '[]'),
    'pct', setting_num('referral_pct', 0.10), 'history', hist);
end $$;

