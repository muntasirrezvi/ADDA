-- Luxury Car: a live 35 s round game on the wheel engine. 10 original luxury badges, each tied to one multiplier

-- (x2 … x100). The winner is picked with chance 1/multiplier (same maths as Greedy), so every badge returns ~98%.

insert into public.app_settings(key, value) values ('luxcar_enabled', 'true'), ('luxcar_chips', '[10, 100, 1000, 5000]'), ('luxcar_min_bet', '10') on conflict (key) do nothing;



create or replace function public._wheel_base(p_game text) returns bigint language sql immutable as $$
  select case p_game when 'fruit' then 1000000000000 when 'fruit777' then 2000000000000 when 'sicbo' then 3000000000000 when 'carwheel' then 4000000000000 when 'luxcar' then 5000000000000 else 0 end::bigint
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
    ('carwheel', 'green', 10, 'big', 4), ('carwheel', 'orange', 15, 'big', 5), ('carwheel', 'black', 25, 'big', 6), ('carwheel', 'gold', 45, 'big', 7),
    ('luxcar', 'velora', 2, 'velora', 0), ('luxcar', 'stellan', 5, 'stellan', 1), ('luxcar', 'rangemont', 8, 'rangemont', 2), ('luxcar', 'kaiser', 18, 'kaiser', 3), ('luxcar', 'mayfair', 20, 'mayfair', 4), ('luxcar', 'taurex', 30, 'taurex', 5), ('luxcar', 'falcona', 50, 'falcona', 6), ('luxcar', 'regent', 66, 'regent', 7), ('luxcar', 'lionhart', 88, 'lionhart', 8), ('luxcar', 'aurion', 100, 'aurion', 9)
  ) v(g, item, mult, grp, pos) where v.g = p_game
$$;

create or replace function public.wheel_state(p_game text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); n bigint := floor(extract(epoch from now()) / 35); base bigint; rid bigint;
  r greedy_rounds; old bigint; phase text;
begin
  if me is null then raise exception 'not signed in'; end if;
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel', 'luxcar') then raise exception 'unknown game'; end if;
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
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel', 'luxcar') then raise exception 'unknown game'; end if;
  if p_game = 'luxcar' then
    if coalesce(setting('luxcar_enabled'), 'true'::jsonb) <> 'true'::jsonb then raise exception 'Luxury Car is closed right now'; end if;
    if not exists (select 1 from _wheel_items('luxcar') where item = p_item) then raise exception 'pick a car first'; end if;
  end if;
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
  insert into greedy_bet_log(round_id, user_id, item, amount) values (rid, me, p_item, p_amount);
  return jsonb_build_object('coins', w.coins,
    'my_bets', (select jsonb_object_agg(item, amount) from greedy_bets where round_id = rid and user_id = me),
    'chests', _chest_state(me, p_game));
end $$;

create or replace function public.wheel_withdraw(p_game text, p_item text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); n bigint := floor(extract(epoch from now()) / 35); rid bigint; r greedy_rounds;
        amt bigint; total bigint; lv bigint[] := _chest_levels(); back bigint := 0; room bigint; w wallets; c record;
begin
  perform _game_check(me);
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel', 'luxcar') then raise exception 'unknown game'; end if;
  rid := _wheel_base(p_game) + n;
  select * into r from greedy_rounds where id = rid for share;
  if not found or r.settled or clock_timestamp() >= r.bet_until then raise exception 'betting is closed — bets can only be taken back before the timer ends'; end if;
  select coalesce(sum(amount), 0) into amt from greedy_bets where round_id = rid and user_id = me and (p_item is null or item = p_item);
  if amt <= 0 then raise exception 'you have no bets to take back'; end if;
  update greedy_bets set amount = 0 where round_id = rid and user_id = me and (p_item is null or item = p_item);
  update greedy_bet_log set undone = true where round_id = rid and user_id = me and not undone and (p_item is null or item = p_item);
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

create or replace function public.wheel_undo(p_game text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); lg greedy_bet_log; p_item text; n bigint := floor(extract(epoch from now()) / 35); rid bigint; r greedy_rounds;
        amt bigint; total bigint; lv bigint[] := _chest_levels(); back bigint := 0; room bigint; w wallets; c record;
begin
  perform _game_check(me);
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel', 'luxcar') then raise exception 'unknown game'; end if;
  rid := _wheel_base(p_game) + n;
  select * into r from greedy_rounds where id = rid for share;
  if not found or r.settled or clock_timestamp() >= r.bet_until then raise exception 'betting is closed — bets can only be taken back before the timer ends'; end if;
  -- the newest bet still standing comes back first, then the one before it, and so on
  select * into lg from greedy_bet_log where round_id = rid and user_id = me and not undone order by id desc limit 1 for update;
  if not found then raise exception 'you have no bets to take back'; end if;
  p_item := lg.item;
  select least(lg.amount, coalesce(amount, 0)) into amt from greedy_bets where round_id = rid and user_id = me and item = lg.item;
  update greedy_bet_log set undone = true where id = lg.id;
  if coalesce(amt, 0) <= 0 then raise exception 'you have no bets to take back'; end if;
  update greedy_bets set amount = amount - amt where round_id = rid and user_id = me and item = lg.item;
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

create or replace function public.game_chest_claim(p_game text, p_level int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); lv bigint[] := _chest_levels(); done bigint; reward bigint; w wallets;
begin
  perform _game_check(me);
  if p_game not in ('greedy', 'fruit', 'slots777', 'crash', 'sicbo', 'bigsix', 'mines', 'carwheel', 'luxcar') or p_level < 1 or p_level > array_length(lv, 1) then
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

create or replace function public._take_bet(p_user uuid, p_amount bigint, p_game text, p_meta jsonb default '{}')
returns wallets language plpgsql security definer set search_path = public as $$
declare w wallets; mn numeric := setting_num(p_game || '_min_bet', setting_num('min_bet', 1000));
begin
  -- a game can have its own minimum (e.g. luxcar_min_bet), otherwise the general min_bet
  if p_amount is null or p_amount < mn then raise exception 'minimum bet is % coins', mn; end if;
  select * into w from wallets where user_id = p_user for update;
  if w.coins < p_amount then raise exception 'insufficient coins'; end if;
  perform _wallet_add(p_user, -p_amount, 0, 'game_bet', p_game, p_meta);
  perform _game_track(p_user, p_game, p_amount, 0);
  select * into w from wallets where user_id = p_user;
  return w;
end $$;
