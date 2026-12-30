-- Lucky 77: the 3-reel, 5-line slot takes the place of the old 3-way wheel of the same name.
-- Pay table (times the line bet = total bet / 5); about 96% back over time, a win about 1 spin in 6.
-- 'bar' is shown as a diamond and 'lemon' as a mango, so older app versions keep working.
create or replace function public._slot_syms() returns table (sym text, weight int, pay int)
language sql immutable as $$
  values ('seven', 2, 1000), ('bell', 4, 300), ('bar', 8, 100), ('melon', 11, 50), ('grape', 14, 30), ('lemon', 22, 15), ('cherry', 39, 5)
$$;

create or replace function public.slot_spin(p_bet bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); w wallets; g text[] := '{}'; i int; a text; b text; c text;
  lines int[] := array[1,2,3, 4,5,6, 7,8,9, 1,5,9, 7,5,3];   -- cells numbered row by row 1..9
  hits jsonb := '[]'; units numeric := 0; p int; payout bigint;
  factor numeric := setting_num('game_rtp', 0.95) / 0.95;
begin
  perform _game_check(me);
  if p_bet is null or p_bet < setting_num('min_bet', 1000) then raise exception 'minimum bet is % coins', setting_num('min_bet', 1000); end if;
  select * into w from wallets where user_id = me for update;
  if w.coins < p_bet then raise exception 'insufficient coins'; end if;
  perform _wallet_add(me, -p_bet, 0, 'game_bet', 'slots777', '{}');
  for i in 1 .. 9 loop g := g || _slot_cell(); end loop;
  for i in 0 .. 4 loop
    a := g[lines[i * 3 + 1]]; b := g[lines[i * 3 + 2]]; c := g[lines[i * 3 + 3]];
    if a = b and b = c then
      select pay into p from _slot_syms() where sym = a;
      hits := hits || jsonb_build_object('line', i, 'sym', a, 'pay', p);
      units := units + p;
    elsif a = 'cherry' and b = 'cherry' then
      hits := hits || jsonb_build_object('line', i, 'sym', 'cherry', 'pay', 3, 'two', true);
      units := units + 3;
    end if;
  end loop;
  payout := floor(p_bet * units / 5 * factor);
  if payout > 0 then w := _wallet_add(me, payout, 0, 'game_win', 'slots777', jsonb_build_object('lines', hits));
  else select * into w from wallets where user_id = me; end if;
  perform _game_track(me, 'slots777', p_bet, payout);
  insert into game_plays(user_id, game, bet, payout, result) values (me, 'slots777', p_bet, payout, jsonb_build_object('grid', to_jsonb(g), 'lines', hits));
  return jsonb_build_object('grid', to_jsonb(g), 'lines', hits, 'bet', p_bet, 'payout', payout, 'big', payout >= p_bet * 5,
    'coins', w.coins, 'chests', _chest_state(me, 'slots777'));
end $$;

create or replace function public.slot_info()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'chests', _chest_state(auth.uid(), 'slots777'),
    'online', (select count(distinct user_id) from game_plays where game in ('slots777', 'greedy') and created_at > now() - interval '10 minutes'),
    'winners_today', (select count(distinct user_id) from (select user_id from game_plays where game = 'slots777' and created_at > now() - interval '1 day' and payout >= bet * 5 limit 500) t),
    'big_wins', coalesce((select jsonb_agg(jsonb_build_object('username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'payout', t.payout) order by t.id desc)
       from (select id, user_id, payout from game_plays where game = 'slots777' and payout >= bet * 5 order by id desc limit 3) t join profiles p on p.id = t.user_id), '[]'::jsonb),
    'coins', (select coins from wallets where user_id = auth.uid()))
$$;

-- the old wheel takes no new bets (older app versions still show it until they update)
create or replace function public._wheel77_closed() returns trigger language plpgsql as $$
begin
  raise exception 'Lucky 77 has been replaced by the new slot. Please update the app.';
end $$;
revoke all on function public._wheel77_closed() from public, anon, authenticated;
drop trigger if exists wheel77_closed on public.greedy_bets;
create trigger wheel77_closed before insert or update of amount on public.greedy_bets
  for each row when (new.round_id >= 2000000000000 and new.round_id < 3000000000000)
  execute function public._wheel77_closed();
