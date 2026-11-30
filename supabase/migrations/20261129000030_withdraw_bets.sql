-- Take back your bets in a live round (Greedy, Fruit, Fruit 777, Sic Bo) while betting is still open.
-- Everything the bet counted for is undone too: today's game total, room treasure and any reward chest it opened.
create or replace function public.wheel_withdraw(p_game text, p_item text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); n bigint := floor(extract(epoch from now()) / 35); rid bigint; r greedy_rounds;
        amt bigint; total bigint; lv bigint[] := _chest_levels(); back bigint := 0; room bigint; w wallets; c record;
begin
  perform _game_check(me);
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo') then raise exception 'unknown game'; end if;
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
revoke all on function public.wheel_withdraw(text, text) from public, anon;
grant execute on function public.wheel_withdraw(text, text) to authenticated;

-- a chest taken back by a withdrawal (reward 0) can be earned again when the bets reach it again
create or replace function public._game_track(p_user uuid, p_game text, p_bet bigint, p_win bigint)
returns void language plpgsql security definer set search_path = public as $$
declare total bigint; lv bigint[] := _chest_levels(); i int; reward bigint;
begin
  insert into game_daily(user_id, game, day, bet, win) values (p_user, p_game, _game_day(), p_bet, p_win)
  on conflict (user_id, game, day) do update set bet = game_daily.bet + excluded.bet, win = game_daily.win + excluded.win
  returning bet into total;
  if p_bet <= 0 then return; end if;
  for i in 1..array_length(lv, 1) loop
    exit when total < lv[i];
    reward := floor(lv[i] * setting_num('chest_reward_pct', 0.01));
    insert into game_chests(user_id, game, day, level, reward) values (p_user, p_game, _game_day(), i, reward)
    on conflict (user_id, game, day, level) do update set reward = excluded.reward where game_chests.reward = 0;
    if found then
      perform _wallet_add(p_user, reward, 0, 'game_chest', p_game, jsonb_build_object('level', i, 'auto', true));
    end if;
  end loop;
end $$;
revoke all on function public._game_track(uuid, text, bigint, bigint) from public, anon, authenticated;

create or replace function public._chest_state(p_user uuid, p_game text)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'bet', coalesce((select bet from game_daily where user_id = p_user and game = p_game and day = _game_day()), 0),
    'win', coalesce((select win from game_daily where user_id = p_user and game = p_game and day = _game_day()), 0),
    'levels', to_jsonb(_chest_levels()),
    'rewards', (select jsonb_agg(floor(l * setting_num('chest_reward_pct', 0.01))) from unnest(_chest_levels()) l),
    'opened', coalesce((select jsonb_agg(level order by level) from game_chests where user_id = p_user and game = p_game and day = _game_day() and reward > 0), '[]'::jsonb))
$$;
