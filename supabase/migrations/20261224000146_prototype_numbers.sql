-- Adda 146: the prototype's numbers are the real ones.
-- gifts, VIP, family, check-in, free-coin limit, XP, referral, level rewards

-- ---- gifts -------------------------------------------------------------
alter table public.gifts drop constraint if exists gifts_category_check;
alter table public.gifts add constraint gifts_category_check check (category in ('gift', 'lucky', 'friend', 'cp', 'vip', 'country', 'plus'));

update public.gifts set sort = sort + 100 where sort < 100;
insert into public.gifts(id, name, price, tier, sort, category, active) values
  ('rose', 'Rose', 100, 'classic', 1, 'gift', true),
  ('crown', 'Crown', 10000, 'classic', 2, 'gift', true),
  ('diamond', 'Diamond', 50000, 'luxury', 3, 'gift', true),
  ('star', 'Star', 1000, 'classic', 4, 'gift', true),
  ('rocket', 'Rocket', 100000, 'luxury', 5, 'gift', true),
  ('royal_carriage', 'Royal Carriage', 1000000, 'exclusive', 6, 'gift', true),
  ('love', 'Love', 500, 'classic', 7, 'gift', true),
  ('galaxy', 'Galaxy', 300000, 'exclusive', 8, 'gift', true),
  ('mystery', 'Mystery', 2000, 'classic', 9, 'gift', true),
  ('couple_hearts', 'Couple Hearts', 2000, 'classic', 13, 'gift', true),
  ('plus_orb', 'Star Orb', 5000, 'classic', 10, 'plus', true),
  ('plus_heart', 'Angel Heart', 50000, 'luxury', 11, 'plus', true),
  ('plus_castle', 'Dream Castle', 500000, 'exclusive', 12, 'plus', true)
on conflict (id) do update set name = excluded.name, price = excluded.price, sort = excluded.sort,
  category = excluded.category, active = true, removed_at = null;

-- ---- settings ----------------------------------------------------------
insert into public.app_settings(key, value) values
  ('vip_levels', '[1000000, 2000000, 3000000, 5000000, 10000000, 25000000, 50000000, 100000000, 300000000, 600000000]'),
  ('family_create_cost', '1000000'),
  ('free_coin_daily_cap', '6000'),
  ('usd_to_bdt', '120'),
  ('agent_bdt_per_million', '1200'),
  ('coin_bdt_rate', '0.0012'),
  ('referral_pct', '0.10'),
  ('referral_monthly_pct', '0.03'),
  ('referral_on_agent_sales', 'true')
on conflict (key) do update set value = excluded.value;
update public.coin_packs set bdt = usd * 120 where id <> 'custom';
update public.profiles set vip_level = vip_for(vip_coins) where vip_coins > 0 and vip_level < vip_for(vip_coins);

-- XP: gifts +1 per 1,000 coins, tasks +50, check-in +30, mic +10
update public.app_settings set value = value || '{"gift_coins_per_xp": 1000, "daily_task": 50, "daily_task_cap": 150, "checkin": 30, "mic": 10, "mic_daily_cap": 60}'::jsonb
 where key = 'xp_rules';

-- ---- level rewards -----------------------------------------------------
insert into public.store_items(id, kind, name, price_7, price_30, sort, active, currency)
values ('ent_magic_door', 'entrance', 'Magic Door', 0, 0, 40, false, 'coins') on conflict (id) do nothing;
delete from public.level_rewards where kind = 'level' and level > 1;
insert into public.level_rewards(kind, level, coins, vip, vip_days, items) values
  ('level', 2, 1000, 0, 0, '[]'),
  ('level', 3, 1500, 0, 0, '[]'),
  ('level', 5, 0, 0, 0, '[]'),
  ('level', 8, 3000, 0, 0, '[]'),
  ('level', 10, 0, 0, 0, '[["frame_royal", 7]]'),
  ('level', 15, 0, 0, 0, '[]'),
  ('level', 20, 0, 0, 0, '[["ent_magic_door", 7]]'),
  ('level', 25, 0, 0, 0, '[]'),
  ('level', 28, 5000, 0, 0, '[]'),
  ('level', 30, 0, 0, 0, '[]'),
  ('level', 32, 10000, 0, 0, '[]'),
  ('level', 35, 0, 0, 0, '[["frame_royal", 30]]'),
  ('level', 40, 0, 0, 0, '[["ent_magic_door", 3650]]'),
  ('level', 50, 0, 0, 0, '[]');

-- ---- functions ---------------------------------------------------------
create or replace function public._wallet_add(p_user uuid, p_coins bigint, p_dia bigint, p_kind text, p_ref text, p_meta jsonb default '{}')
returns wallets language plpgsql security definer set search_path = public as $$
declare w wallets; cap bigint;
begin
  select * into w from wallets where user_id = p_user for update;
  if not found then raise exception 'wallet not found'; end if;
  if p_kind = 'payout' and p_dia < 0 and w.wd_diamonds + p_dia < 0 then raise exception 'not enough withdrawable diamonds'; end if;
  if p_kind = 'reward' and p_coins > 0 and coalesce(p_ref, '') not in ('welcome', 'level_reward') then
    cap := setting_num('free_coin_daily_cap', 0)::bigint;
    if cap > 0 then
      p_coins := least(p_coins, greatest(0, cap - coalesce((select sum(coins) from transactions
                   where user_id = p_user and kind = 'reward' and coalesce(ref, '') not in ('welcome', 'level_reward') and created_at >= date_trunc('day', now())), 0)::bigint));
    end if;
  end if;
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


CREATE OR REPLACE FUNCTION public.send_gift(p_room bigint, p_receivers uuid[], p_gift text, p_qty integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  if g.category = 'plus' and not _is_plus(me) then raise exception 'This gift is for Adda Plus members'; end if;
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
end $function$;

CREATE OR REPLACE FUNCTION public.daily_checkin()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me uuid := auth.uid(); s record; reward bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _reward_ok(me) then return jsonb_build_object('ok', false, 'error', 'Free rewards are for the first ' || setting_num('device_reward_accounts', 2)::int || ' accounts on a phone'); end if;
  perform pg_advisory_xact_lock(hashtext('checkin' || me::text));
  select * into s from _checkin_state(me);
  if s.o_claimed then return jsonb_build_object('ok', false, 'error', 'Already collected today — come back tomorrow'); end if;
  reward := _checkin_amount(s.o_day);
  -- VIP 3 and above: check-in +20%
  if exists (select 1 from profiles where id = me and vip_until > now() and vip_level >= 3) then reward := round(reward * 1.2)::bigint; end if;
  insert into daily_checkins(user_id, reward, streak_day) values (me, reward, s.o_day);
  perform _wallet_add(me, reward, 0, 'reward', 'checkin', jsonb_build_object('day', s.o_day));
  -- day 7: a free Golden Wing frame for 7 days
  if s.o_day = 7 then perform _give_item(me, 'frame_seraph', 7); end if;
  return jsonb_build_object('ok', true, 'reward', reward, 'day', s.o_day);
end $function$;

CREATE OR REPLACE FUNCTION public._tx_hooks()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare rid bigint; amt bigint := -new.coins; lvl int; days int; ref uuid; paid numeric; gift bigint; o topup_orders;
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
    -- referral (same rules as the prototype):
    --   official BD and moderators: 10% in taka (+3% monthly), paid by hand
    --   everyone else: 10% of the coins the friend bought, as a coin gift
    if ref is not null and ref <> new.user_id and coalesce(setting('referral_salary_enabled'), 'true'::jsonb) = 'true'::jsonb then
      if exists (select 1 from profiles where id = ref and role in ('bd', 'moderator')) then
        paid := null;
        if new.kind = 'topup' and new.ref ~ '^[0-9a-f-]{36}$' then
          -- a top-up order: the taka the buyer paid, unless the inviter approved it himself
          select * into o from topup_orders where id = new.ref::uuid;
          if found and o.currency = 'BDT' and o.handled_by is distinct from ref then paid := o.amount; end if;
        elsif new.kind = 'topup' then
          paid := round(new.coins * setting_num('coin_bdt_rate', 0.0012), 2);
        elsif coalesce(setting('referral_on_agent_sales'), 'true'::jsonb) = 'true'::jsonb
              and new.ref is distinct from ref::text then
          paid := round(new.coins * setting_num('coin_bdt_rate', 0.0012), 2);
        end if;
        if paid is not null and paid > 0 then
          insert into referral_earnings(referrer_id, buyer_id, tx_id, coins, paid_bdt, bdt)
          values (ref, new.user_id, new.id, new.coins, paid, round(paid * setting_num('referral_pct', 0.10), 2));
        end if;
      elsif new.ref is distinct from ref::text and active_user(ref) then
        gift := floor(new.coins * setting_num('referral_pct', 0.10))::bigint;
        if gift > 0 then
          perform _wallet_add(ref, gift, 0, 'referral_reward', new.id::text, jsonb_build_object('buyer', new.user_id, 'bought', new.coins));
          perform _notify(ref, 'Invite gift 🎁', '+' || gift || ' coins: 10% of what your friend bought.', jsonb_build_object('type', 'wallet'));
        end if;
      end if;
    end if;
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION public.my_referrals()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'official', exists (select 1 from profiles where id = auth.uid() and role in ('bd', 'moderator')),
    'coins_month', coalesce((select sum(coins) from transactions where user_id = auth.uid() and kind = 'referral_reward' and created_at >= date_trunc('month', now())), 0),
    'coins_total', coalesce((select sum(coins) from transactions where user_id = auth.uid() and kind = 'referral_reward'), 0),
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
               'bought_coins', coalesce((select sum((t.meta->>'bought')::bigint) from transactions t where t.user_id = auth.uid() and t.kind = 'referral_reward' and t.meta->>'buyer' = p.id::text), 0),
               'earned_coins', coalesce((select sum(t.coins) from transactions t where t.user_id = auth.uid() and t.kind = 'referral_reward' and t.meta->>'buyer' = p.id::text), 0),
               'bought_bdt', coalesce((select sum(paid_bdt) from referral_earnings e where e.buyer_id = p.id and e.referrer_id = auth.uid()), 0),
               'earned', coalesce((select sum(bdt) from referral_earnings e where e.buyer_id = p.id and e.referrer_id = auth.uid()), 0)) x
          from profiles p where p.referred_by = auth.uid() limit 200) t), '[]'::jsonb),
    'history', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'username', p.username, 'coins', e.coins, 'paid_bdt', e.paid_bdt, 'bdt', e.bdt,
               'status', e.status, 'created_at', e.created_at, 'paid_at', e.paid_at) order by e.id desc)
          from (select * from referral_earnings where referrer_id = auth.uid() order by id desc limit 100) e join profiles p on p.id = e.buyer_id), '[]'::jsonb))
$function$;

CREATE OR REPLACE FUNCTION public.checkin_status()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me uuid := auth.uid(); s record; cyc int := greatest(1, setting_num('checkin_cycle', 7)::int); days jsonb := '[]';
begin
  if me is null then raise exception 'sign in first'; end if;
  select * into s from _checkin_state(me);
  for i in 1 .. cyc loop
    days := days || jsonb_build_object('day', i, 'amount', round(_checkin_amount(i) * case when exists (
        select 1 from profiles where id = me and vip_until > now() and vip_level >= 3) then 1.2 else 1 end)::bigint,
      'state', case when i < s.o_day or (i = s.o_day and s.o_claimed) then 'claimed'
                    when i = s.o_day then 'today' else 'upcoming' end);
  end loop;
  return jsonb_build_object('day', s.o_day, 'claimed_today', s.o_claimed, 'days', days,
                            'next_at', (current_date + 1)::timestamptz);
end $function$;
