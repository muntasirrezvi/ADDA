-- Gems was too easy with 1 or 3 bombs: a game now starts with at least 5. Payouts per gem are worked out
-- from the bomb count as before.
create or replace function public.mines_start(p_bet bigint, p_bombs int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g mines_games; w wallets; tiles int[];
begin
  perform _game_check(me);
  if p_bombs < 5 or p_bombs > 24 then raise exception 'choose 5 to 24 bombs'; end if;
  if exists (select 1 from mines_games where user_id = me and status = 'playing') then raise exception 'finish your current game first'; end if;
  w := _take_bet(me, p_bet, 'mines', jsonb_build_object('bombs', p_bombs));
  select array_agg(t) into tiles from (select t from generate_series(0, 24) t order by _rand() limit p_bombs) x;
  insert into mines_games(user_id, bet, bombs, board) values (me, p_bet, p_bombs, tiles) returning * into g;
  return jsonb_build_object('game', _mines_view(g), 'coins', w.coins, 'chests', _chest_state(me, 'mines'));
end $$;
