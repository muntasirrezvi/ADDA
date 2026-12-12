-- Fix: rounds settling waited on bets' locks, so every refresh queued up and the database ran out of connections.

create or replace function public._wheel_settle(p_game text, rid bigint) returns void
language plpgsql security definer set search_path = public as $$
declare r greedy_rounds; res text; m numeric; g text; x record; np int := 0; tot bigint := 0;
begin
  -- never wait: if bets are still landing or someone else is settling, skip (the next refresh settles it).
  -- Waiting here made every phone's refresh queue up and run the database out of connections.
  select * into r from greedy_rounds where id = rid for no key update nowait;
  if not found or r.settled or clock_timestamp() < r.bet_until then return; end if;
  select s.result into res from greedy_secret s where s.round_id = rid;
  if p_game <> 'sicbo' then
    select i.mult, 'g_' || i.grp into m, g from _wheel_items(p_game) i where i.item = res;
  end if;
  for x in
    select b.user_id, sum(b.amount) as bet,
           -- aggregates inside CASE are all computed (Postgres rule), so the sicbo maths only runs for sicbo rows
           floor(coalesce(sum(b.amount * _sicbo_mult(b.item, res)) filter (where p_game = 'sicbo'), 0)
               + coalesce(sum(b.amount) filter (where p_game <> 'sicbo' and b.item = res), 0) * coalesce(m, 0)
               + coalesce(sum(b.amount) filter (where p_game <> 'sicbo' and b.item = g), 0) * coalesce(_wheel_group_mult(g), 0))::bigint as win
      from greedy_bets b where b.round_id = rid group by b.user_id
  loop
    np := np + 1; tot := tot + x.bet;
    insert into greedy_results(round_id, user_id, bet, win) values (rid, x.user_id, x.bet, x.win) on conflict do nothing;
    if x.win > 0 then
      perform _wallet_add(x.user_id, x.win, 0, 'game_win', p_game, jsonb_build_object('round', rid, 'result', res));
      perform _game_track(x.user_id, p_game, 0, x.win);
    end if;
    insert into game_plays(user_id, game, bet, payout, result) values (x.user_id, p_game, x.bet, x.win, jsonb_build_object('round', rid, 'winner', res));
  end loop;
  update greedy_rounds set settled = true, result = res, players = np, pool = tot where id = rid;
end $$;
