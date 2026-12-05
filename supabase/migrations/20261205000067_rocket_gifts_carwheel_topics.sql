-- Rocket, gifts and games, like Viya:
--  * Rocket: the top 3 winners of the last round (podium) and your own rounds (records)
--  * Gifts: send 777 at once for a special combo animation; whoever sends the most of a gift this week gets
--    their name on it in the gift panel ("naming privilege")
--  * Car Wheel: a new live wheel (same engine and odds as Fruit Party): 4 cars x5, then x10, x15, x25, x45,
--    plus Small (any x5 car, pays x1.25) and Big (any of the top 4, pays x4.3)
--  * Moments: posts can have a topic (#hashtag); topics with the most posts this week are trending

-- ------------------------------------------------------------------ Rocket
create or replace function public.crash_podium()
returns jsonb language sql stable security definer set search_path = public as $$
  with r as (
    select id, crash_point from crash_rounds where settled or crash_at <= clock_timestamp() order by id desc limit 1
  )
  select jsonb_build_object('round', (select id from r), 'crash', (select crash_point from r),
    'top', coalesce((select jsonb_agg(jsonb_build_object('user_id', p.id, 'username', p.username, 'avatar_url', p.avatar_url,
                                       'avatar_preset', p.avatar_preset, 'win', b.win, 'cashed', b.cashed) order by b.win desc)
                       from (select * from crash_bets where round_id = (select id from r) and win > 0 order by win desc limit 3) b
                       join profiles p on p.id = b.user_id), '[]'::jsonb))
$$;

create or replace function public.crash_my_records()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('round', b.round_id, 'amount', b.amount, 'cashed', b.cashed, 'win', b.win,
                                               'crash', case when r.settled then r.crash_point end, 'at', b.created_at) order by b.round_id desc), '[]'::jsonb)
    from (select * from crash_bets where user_id = auth.uid() order by round_id desc limit 30) b
    join crash_rounds r on r.id = b.round_id
$$;
revoke all on function public.crash_podium(), public.crash_my_records() from public, anon;
grant execute on function public.crash_podium(), public.crash_my_records() to authenticated;

-- ------------------------------------------------------------------ gifts: 777 combo, naming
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
  if p_qty not in (1, 10, 99, 777) or (g.tier = 'exclusive' and p_qty <> 1) then raise exception 'invalid quantity'; end if;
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

create index if not exists gift_events_gift_week on public.gift_events(gift_id, created_at);

-- who has sent the most of each gift this week (Saturday to Friday, Bangladesh time)
create or replace function public.gift_titles()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(gift_id, jsonb_build_object('user_id', sender_id, 'username', username, 'avatar_url', avatar_url,
                                                                'avatar_preset', avatar_preset, 'total', total)), '{}'::jsonb)
    from (
      select distinct on (s.gift_id) s.gift_id, s.sender_id, s.total, p.username, p.avatar_url, p.avatar_preset
        from (select gift_id, sender_id, sum(total)::bigint total from gift_events
               where created_at >= _salary_week(now()) group by gift_id, sender_id) s
        join profiles p on p.id = s.sender_id
       order by s.gift_id, s.total desc, s.sender_id
    ) t
$$;
revoke all on function public.gift_titles() from public, anon;
grant execute on function public.gift_titles() to authenticated;

-- ------------------------------------------------------------------ Car Wheel
create or replace function public._wheel_base(p_game text) returns bigint language sql immutable as $$
  select case p_game when 'fruit' then 1000000000000 when 'fruit777' then 2000000000000 when 'sicbo' then 3000000000000 when 'carwheel' then 4000000000000 else 0 end::bigint
$$;

create or replace function public._wheel_items(p_game text) returns table (item text, mult numeric, grp text, pos int)
language sql immutable as $$
  select v.item, v.mult, v.grp, v.pos from (values
    ('greedy', 'apple', 5::numeric, 'fruit', 0), ('greedy', 'lemon', 5, 'fruit', 1), ('greedy', 'strawberry', 5, 'fruit', 2), ('greedy', 'mango', 5, 'fruit', 3),
    ('greedy', 'fish', 10, 'pizza', 4), ('greedy', 'burger', 15, 'pizza', 5), ('greedy', 'pizza', 25, 'pizza', 6), ('greedy', 'chicken', 45, 'pizza', 7),
    ('fruit', 'cherry', 5, 'small', 0), ('fruit', 'lemon', 5, 'small', 1), ('fruit', 'orange', 5, 'small', 2), ('fruit', 'apple', 5, 'small', 3),
    ('fruit', 'grape', 10, 'big', 4), ('fruit', 'banana', 15, 'big', 5), ('fruit', 'strawberry', 25, 'big', 6), ('fruit', 'watermelon', 45, 'big', 7),
    ('fruit777', 'watermelon', 2, 'x', 0), ('fruit777', 'seven', 8, 'x', 1), ('fruit777', 'mango', 2, 'x', 2),
    ('carwheel', 'silver', 5, 'small', 0), ('carwheel', 'red', 5, 'small', 1), ('carwheel', 'blue', 5, 'small', 2), ('carwheel', 'white', 5, 'small', 3),
    ('carwheel', 'green', 10, 'big', 4), ('carwheel', 'orange', 15, 'big', 5), ('carwheel', 'black', 25, 'big', 6), ('carwheel', 'gold', 45, 'big', 7)
  ) v(g, item, mult, grp, pos) where v.g = p_game
$$;

create or replace function public.wheel_state(p_game text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); n bigint := floor(extract(epoch from now()) / 35); base bigint; rid bigint;
  r greedy_rounds; old bigint; phase text;
begin
  if me is null then raise exception 'not signed in'; end if;
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel') then raise exception 'unknown game'; end if;
  base := _wheel_base(p_game); rid := base + n;
  perform _wheel_round(p_game, n);
  for old in select id from greedy_rounds where not settled and bet_until <= now() and id >= base and id < base + 1000000000000 order by id limit 30 loop
    begin
      perform _wheel_settle(p_game, old);
    exception when lock_not_available or deadlock_detected or serialization_failure then
      null;  -- someone else is settling it right now; the next refresh picks it up
    end;
  end loop;
  select * into r from greedy_rounds where id = rid;
  phase := case when now() < r.bet_until then 'bet' else 'show' end;
  return jsonb_build_object(
    'round', n,
    'phase', phase,
    'now_ms', floor(extract(epoch from clock_timestamp()) * 1000),
    'bet_until_ms', floor(extract(epoch from r.bet_until) * 1000),
    'ends_ms', floor(extract(epoch from r.ends_at) * 1000),
    'result', case when phase = 'show' then r.result end,
    'my_bets', coalesce((select jsonb_object_agg(item, amount) from greedy_bets where round_id = rid and user_id = me), '{}'::jsonb),
    'all_bets', coalesce((select jsonb_object_agg(item, s) from (select item, sum(amount) s from greedy_bets where round_id = rid group by item) t), '{}'::jsonb),
    'players', (select count(distinct user_id) from greedy_bets where round_id = rid),
    'me', case when phase = 'show' then (select jsonb_build_object('bet', bet, 'win', win) from greedy_results where round_id = rid and user_id = me) end,
    'top', case when phase = 'show' then coalesce((
        select jsonb_agg(jsonb_build_object('id', p.id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'win', t.win) order by t.win desc)
          from (select * from greedy_results where round_id = rid and win > 0 order by win desc limit 3) t join profiles p on p.id = t.user_id), '[]'::jsonb) end,
    'history', coalesce((select jsonb_agg(result order by id desc) from (
        select id, result from greedy_rounds where settled and id <= rid and id >= base and id < base + 1000000000000 order by id desc limit 20) h), '[]'::jsonb),
    'chests', _chest_state(me, p_game),
    'coins', (select coins from wallets where user_id = me));
end $$;

create or replace function public.wheel_bet(p_game text, p_item text, p_amount bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); n bigint := floor(extract(epoch from now()) / 35); rid bigint; r greedy_rounds; w wallets;
begin
  perform _game_check(me);
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel') then raise exception 'unknown game'; end if;
  if p_game = 'sicbo' then
    if not _sicbo_ok(p_item) then raise exception 'pick a bet first'; end if;
  elsif not exists (select 1 from _wheel_items(p_game) where item = p_item)
     and p_item not in (select distinct 'g_' || grp from _wheel_items(p_game)) then raise exception 'pick an item first'; end if;
  rid := _wheel_base(p_game) + n;
  perform _wheel_round(p_game, n);
  select * into r from greedy_rounds where id = rid for share;
  if r.settled or clock_timestamp() >= r.bet_until then raise exception 'betting is closed, wait for the next round'; end if;
  w := _take_bet(me, p_amount, p_game, jsonb_build_object('round', rid, 'item', p_item));
  insert into greedy_bets(round_id, user_id, item, amount) values (rid, me, p_item, p_amount)
  on conflict (round_id, user_id, item) do update set amount = greedy_bets.amount + excluded.amount;
  return jsonb_build_object('coins', w.coins,
    'my_bets', (select jsonb_object_agg(item, amount) from greedy_bets where round_id = rid and user_id = me),
    'chests', _chest_state(me, p_game));
end $$;

-- ------------------------------------------------------------------ Moments topics
create table if not exists public.post_topics (
  id text primary key check (id ~ '^[a-z0-9_]{2,30}$'),
  name text not null,
  sort int not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.post_topics enable row level security;
revoke all on public.post_topics from anon, authenticated;
grant select on public.post_topics to authenticated;
do $$ begin
  create policy post_topics_read on public.post_topics for select to authenticated using (true);
exception when duplicate_object then null; end $$;
insert into public.post_topics(id, name, sort) values
  ('adda_moments', 'AddaMoments', 1), ('happy_times', 'HappyTimes', 2), ('love_line', 'LoveLine', 3),
  ('you_and_me', 'YouAndMe', 4), ('good_vibes', 'GoodVibes', 5), ('music', 'Music', 6), ('foodie', 'Foodie', 7), ('selfie', 'Selfie', 8)
on conflict (id) do nothing;

alter table public.reels add column if not exists topic text references public.post_topics(id) on delete set null;
create index if not exists reels_topic on public.reels(topic, created_at desc) where status = 'active';

create or replace function public.post_topics_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'posts', coalesce(c.n, 0), 'hot', coalesce(c.n, 0) >= 3)
                            order by coalesce(c.n, 0) desc, t.sort), '[]'::jsonb)
    from post_topics t
    left join (select topic, count(*) n from reels where status = 'active' and created_at > now() - interval '7 days' and topic is not null group by topic) c on c.topic = t.id
   where t.active
$$;
revoke all on function public.post_topics_list() from public, anon;
grant execute on function public.post_topics_list() to authenticated;

-- Car Wheel: take bets back and open daily chests like the other live wheels
create or replace function public.game_chest_claim(p_game text, p_level int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); lv bigint[] := _chest_levels(); done bigint; reward bigint; w wallets;
begin
  perform _game_check(me);
  if p_game not in ('greedy', 'fruit', 'slots777', 'crash', 'sicbo', 'bigsix', 'mines', 'carwheel') or p_level < 1 or p_level > array_length(lv, 1) then
    raise exception 'unknown chest';
  end if;
  select coalesce(bet, 0) into done from game_daily where user_id = me and game = p_game and day = _game_day();
  if coalesce(done, 0) < lv[p_level] then raise exception 'bet % more today to open this chest', lv[p_level] - coalesce(done, 0); end if;
  reward := floor(lv[p_level] * setting_num('chest_reward_pct', 0.01));
  insert into game_chests(user_id, game, day, level, reward) values (me, p_game, _game_day(), p_level, reward)
  on conflict do nothing;
  if not found then raise exception 'this chest is already open'; end if;
  w := _wallet_add(me, reward, 0, 'game_chest', p_game, jsonb_build_object('level', p_level));
  return jsonb_build_object('reward', reward, 'coins', w.coins, 'chests', _chest_state(me, p_game));
end $$;

create or replace function public.wheel_withdraw(p_game text, p_item text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); n bigint := floor(extract(epoch from now()) / 35); rid bigint; r greedy_rounds;
        amt bigint; total bigint; lv bigint[] := _chest_levels(); back bigint := 0; room bigint; w wallets; c record;
begin
  perform _game_check(me);
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel') then raise exception 'unknown game'; end if;
  rid := _wheel_base(p_game) + n;
  select * into r from greedy_rounds where id = rid for share;
  if not found or r.settled or clock_timestamp() >= r.bet_until then raise exception 'betting is closed — bets can only be taken back before the timer ends'; end if;
  select coalesce(sum(amount), 0) into amt from greedy_bets where round_id = rid and user_id = me and (p_item is null or item = p_item);
  if amt <= 0 then raise exception 'you have no bets to take back'; end if;
  update greedy_bets set amount = 0 where round_id = rid and user_id = me and (p_item is null or item = p_item);
  update game_daily set bet = greatest(0, bet - amt) where user_id = me and game = p_game and day = _game_day() returning bet into total;
  -- chests that are no longer reached are taken back
  for c in select * from game_chests where user_id = me and game = p_game and day = _game_day() and reward > 0 loop
    if c.level <= array_length(lv, 1) and coalesce(total, 0) < lv[c.level] then
      back := back + c.reward;
      update game_chests set reward = 0 where user_id = c.user_id and game = c.game and day = c.day and level = c.level;
    end if;
  end loop;
  w := _wallet_add(me, amt - back, 0, 'game_refund', p_game, jsonb_build_object('round', rid, 'item', p_item, 'chest_back', back));
  room := _my_room(me);
  if room is not null then
    update room_contrib set games = greatest(0, games - amt) where room_id = room and user_id = me and day = _game_day();
    insert into room_game_log(room_id, user_id, amount) values (room, me, -amt);
  end if;
  return jsonb_build_object('coins', w.coins, 'refunded', amt - back,
    'my_bets', coalesce((select jsonb_object_agg(item, amount) from greedy_bets where round_id = rid and user_id = me and amount > 0), '{}'::jsonb),
    'chests', _chest_state(me, p_game));
end $$;
