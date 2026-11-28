-- Room treasure works in cycles instead of calendar days: play in the room fills the boxes; 24 hours after
-- the first box of a cycle is opened, the boxes start again from box 1. Gifts also appear in the room chat.

create table if not exists public.room_game_log (
  id bigint generated always as identity primary key,
  room_id bigint not null references public.rooms(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  amount bigint not null,
  created_at timestamptz not null default now()
);
create index if not exists room_game_log_idx on public.room_game_log(room_id, created_at);
alter table public.room_game_log enable row level security;
revoke all on public.room_game_log from anon, authenticated;

create table if not exists public.room_box_cycles (
  id bigint generated always as identity primary key,
  room_id bigint not null references public.rooms(id) on delete cascade,
  window_start timestamptz not null,
  first_claim_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists room_box_cycles_idx on public.room_box_cycles(room_id, id desc);
alter table public.room_box_cycles enable row level security;
revoke all on public.room_box_cycles from anon, authenticated;

alter table public.room_box_claims add column if not exists cycle_id bigint;
create unique index if not exists room_box_claims_cycle on public.room_box_claims(cycle_id, level, user_id) where cycle_id is not null;

-- what was already played today counts toward the first cycle
insert into public.room_game_log(room_id, user_id, amount, created_at)
select room_id, user_id, games, now() - interval '1 minute' from public.room_contrib where day = public._game_day() and games > 0
  and not exists (select 1 from public.room_game_log);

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

-- the room's current cycle (a new one starts 24 h after its first box was opened)
create or replace function public._room_cycle(p_room bigint) returns room_box_cycles
language plpgsql security definer set search_path = public as $$
declare c room_box_cycles;
begin
  perform pg_advisory_xact_lock(hashtext('roomcycle' || p_room));
  select * into c from room_box_cycles where room_id = p_room order by id desc limit 1;
  if not found then
    insert into room_box_cycles(room_id, window_start) values (p_room, now() - interval '24 hours') returning * into c;
  elsif c.first_claim_at is not null and c.first_claim_at + interval '24 hours' <= now() then
    insert into room_box_cycles(room_id, window_start) values (p_room, c.first_claim_at + interval '24 hours') returning * into c;
  end if;
  return c;
end $$;

create or replace function public.room_boxes(p_room bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare lv jsonb := setting_json('room_box_levels', '[]'); pc jsonb := setting_json('room_box_pct', '[]');
        c room_box_cycles; tot bigint; mine bigint; out jsonb := '[]'; i int;
begin
  c := _room_cycle(p_room);
  select coalesce(sum(amount), 0) into tot from room_game_log where room_id = p_room and created_at >= c.window_start;
  select coalesce(sum(amount), 0) into mine from room_game_log where room_id = p_room and created_at >= c.window_start and user_id = auth.uid();
  for i in 0 .. jsonb_array_length(lv) - 1 loop
    out := out || jsonb_build_array(jsonb_build_object(
      'level', i + 1,
      'need', (lv->>i)::bigint,
      'open', tot >= (lv->>i)::bigint,
      'pct', (pc->>i)::numeric,
      'claimed', (select reward from room_box_claims where cycle_id = c.id and level = i + 1 and user_id = auth.uid())));
  end loop;
  return jsonb_build_object('total', tot, 'mine', mine, 'boxes', out, 'cycle', c.id, 'started', c.first_claim_at);
end $$;

create or replace function public.room_box_claim(p_room bigint, p_level int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); lv jsonb := setting_json('room_box_levels', '[]'); pc jsonb := setting_json('room_box_pct', '[]');
        c room_box_cycles; tot bigint; mine bigint; base numeric; amt bigint; w wallets;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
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

create or replace function public.send_gift(p_room bigint, p_receivers uuid[], p_gift text, p_qty int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); g gifts; n int := coalesce(array_length(p_receivers, 1), 0);
  total bigint; per bigint; r uuid; w wallets; rate numeric := setting_num('diamond_rate', 0.5);
  old_lv int; new_lv int; sender_name text; my_vip int; mult int := 0; won bigint := 0; roll double precision; acc numeric := 0; x jsonb;
begin
  if me is null then raise exception 'not signed in'; end if;
  if not active_user(me) then raise exception 'account restricted'; end if;
  select * into g from gifts where id = p_gift and active
     and (starts_at is null or starts_at <= now()) and (ends_at is null or ends_at > now());
  if not found then raise exception 'gift unavailable'; end if;
  if p_qty not in (1, 10, 99) or (g.tier = 'exclusive' and p_qty <> 1) then raise exception 'invalid quantity'; end if;
  if n < 1 or n > 17 then raise exception 'invalid receivers'; end if;
  if me = any(p_receivers) then raise exception 'you cannot gift yourself'; end if;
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
  perform _wallet_add(me, -total, 0, 'gift_sent', p_gift, jsonb_build_object('room', p_room, 'qty', p_qty, 'receivers', p_receivers));
  select username into sender_name from profiles where id = me;
  foreach r in array p_receivers loop
    if exists (select 1 from blocks where blocker_id = r and blocked_id = me) then raise exception 'a receiver is unavailable'; end if;
    perform _wallet_add(r, 0, floor(per * rate)::bigint, 'gift_received', p_gift, jsonb_build_object('from', me, 'room', p_room, 'qty', p_qty));
    update profiles set charm_xp = charm_xp + per where id = r;
    insert into gift_events(room_id, sender_id, receiver_id, gift_id, qty, total) values (p_room, me, r, p_gift, p_qty, per);
    perform _notify(r, sender_name || ' sent you ' || g.name || ' x' || p_qty, 'You earned ' || floor(per * rate) || ' diamonds', jsonb_build_object('type', 'gift', 'room', p_room));
  end loop;
  -- the gift also shows in the room chat, like a message
  if p_room is not null then
    insert into room_messages(room_id, user_id, kind, body)
    values (p_room, me, 'system', left('sent 🎁 ' || g.name || ' x' || p_qty || ' to '
      || case when n = 1 then coalesce((select username from profiles where id = p_receivers[1]), 'someone') else n || ' people' end, 200));
  end if;
  -- lucky gifts: the sender may win a multiple of what they spent
  if g.category = 'lucky' then
    roll := _rand();
    for x in select * from jsonb_array_elements(setting_json('lucky_gift_table', '[]')) order by (value->>0)::numeric desc loop
      acc := acc + (x->>1)::numeric;
      if roll < acc then mult := (x->>0)::int; exit; end if;
    end loop;
    if mult > 0 then
      won := total * mult;
      perform _wallet_add(me, won, 0, 'lucky_gift_win', p_gift, jsonb_build_object('room', p_room, 'mult', mult));
      if p_room is not null and mult >= 10 then
        insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'won x' || mult || ' (' || won || ' coins) with a lucky gift 🍀');
      end if;
    end if;
  end if;
  select wealth_level into old_lv from profiles where id = me;
  update profiles set wealth_xp = wealth_xp + total, wealth_level = level_for(wealth_xp + total) where id = me
   returning wealth_level into new_lv;
  if p_room is not null then update rooms set score_today = score_today + total where id = p_room; end if;
  return jsonb_build_object('coins', w.coins - total + won, 'total', total, 'level', new_lv, 'level_up', new_lv > old_lv,
                            'lucky_mult', mult, 'lucky_win', won);
end $$;

revoke all on function public._room_cycle(bigint) from public, anon, authenticated;
