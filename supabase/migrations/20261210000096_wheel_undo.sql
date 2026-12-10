-- Greedy & co: "Undo" takes back your bets one at a time, newest first (Withdraw all still takes everything)
create table if not exists public.greedy_bet_log (
  id bigserial primary key,
  round_id bigint not null,
  user_id uuid not null references public.profiles(id) on delete cascade,
  item text not null,
  amount bigint not null,
  undone boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists greedy_bet_log_round_user on public.greedy_bet_log(round_id, user_id, id desc);
alter table public.greedy_bet_log enable row level security;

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
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel') then raise exception 'unknown game'; end if;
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
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo', 'carwheel') then raise exception 'unknown game'; end if;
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

revoke all on function public.wheel_undo(text) from public, anon;
grant execute on function public.wheel_undo(text) to authenticated;
