-- Fast tappers: bets wait at most 2 s for the wallet lock (was 8 s), so they never starve everyone of database connections.

create or replace function public._take_bet(p_user uuid, p_amount bigint, p_game text, p_meta jsonb default '{}')
returns wallets language plpgsql security definer set search_path = public as $$
declare w wallets; mn numeric := setting_num(p_game || '_min_bet', setting_num('min_bet', 1000));
begin
  -- a game can have its own minimum (e.g. luxcar_min_bet), otherwise the general min_bet
  if p_amount is null or p_amount < mn then raise exception 'minimum bet is % coins', mn; end if;
  -- wait at most 2 s for my own wallet (fast tapping): fail fast instead of holding a database connection for 8 s,
  -- which left no connections for anyone else (rooms couldn't open, voice didn't connect)
  perform set_config('lock_timeout', '2000ms', true);
  select * into w from wallets where user_id = p_user for update;
  if w.coins < p_amount then raise exception 'insufficient coins'; end if;
  perform _wallet_add(p_user, -p_amount, 0, 'game_bet', p_game, p_meta);
  perform _game_track(p_user, p_game, p_amount, 0);
  select * into w from wallets where user_id = p_user;
  return w;
end $$;
