-- More coin games (virtual coins only):
--   fruit777  live 3-way wheel: Watermelon x2 · 777 x8 · Mango x2, rounds run by themselves
--   sicbo     now live: everyone bets on the same dice every 35 s
--   supergems 3x3 slot with a win-multiplier reel and 5 lines
--   superace  5x4 cascading card slot, 1024 ways, multiplier 1x 2x 3x 5x per cascade
--   fishing   shoot fish: each fish pays its multiple when caught

-- ---------------------------------------------------------------- shared live rounds
create or replace function public._wheel_base(p_game text) returns bigint language sql immutable as $$
  select case p_game when 'fruit' then 1000000000000 when 'fruit777' then 2000000000000 when 'sicbo' then 3000000000000 else 0 end::bigint
$$;

create or replace function public._wheel_items(p_game text) returns table (item text, mult numeric, grp text, pos int)
language sql immutable as $$
  select v.item, v.mult, v.grp, v.pos from (values
    ('greedy', 'apple', 5::numeric, 'fruit', 0), ('greedy', 'lemon', 5, 'fruit', 1), ('greedy', 'strawberry', 5, 'fruit', 2), ('greedy', 'mango', 5, 'fruit', 3),
    ('greedy', 'fish', 10, 'pizza', 4), ('greedy', 'burger', 15, 'pizza', 5), ('greedy', 'pizza', 25, 'pizza', 6), ('greedy', 'chicken', 45, 'pizza', 7),
    ('fruit', 'cherry', 5, 'small', 0), ('fruit', 'lemon', 5, 'small', 1), ('fruit', 'orange', 5, 'small', 2), ('fruit', 'apple', 5, 'small', 3),
    ('fruit', 'grape', 10, 'big', 4), ('fruit', 'banana', 15, 'big', 5), ('fruit', 'strawberry', 25, 'big', 6), ('fruit', 'watermelon', 45, 'big', 7),
    ('fruit777', 'watermelon', 2, 'x', 0), ('fruit777', 'seven', 8, 'x', 1), ('fruit777', 'mango', 2, 'x', 2)
  ) v(g, item, mult, grp, pos) where v.g = p_game
$$;

create or replace function public._sicbo_ok(k text) returns boolean language sql immutable as $$
  select k in ('big', 'small', 'odd', 'even', 'any_triple') or k ~ '^total_([4-9]|1[0-7])$' or k ~ '^single_[1-6]$'
$$;

-- what one sic bo bet returns for a roll like '356' (0 = lost)
create or replace function public._sicbo_mult(k text, res text) returns numeric language plpgsql immutable as $$
declare d1 int := substr(res, 1, 1)::int; d2 int := substr(res, 2, 1)::int; d3 int := substr(res, 3, 1)::int;
        s int := d1 + d2 + d3; tr boolean := d1 = d2 and d2 = d3; n int;
        tot int[] := array[0,0,0,61,31,18,13,9,7,7,7,7,9,13,18,31,61];
begin
  if k = 'big' then return case when not tr and s >= 11 then 2 else 0 end; end if;
  if k = 'small' then return case when not tr and s <= 10 then 2 else 0 end; end if;
  if k = 'odd' then return case when not tr and s % 2 = 1 then 2 else 0 end; end if;
  if k = 'even' then return case when not tr and s % 2 = 0 then 2 else 0 end; end if;
  if k = 'any_triple' then return case when tr then 31 else 0 end; end if;
  if k like 'total_%' then return case when substr(k, 7)::int = s then tot[s] else 0 end; end if;
  if k like 'single_%' then
    n := (d1 = substr(k, 8)::int)::int + (d2 = substr(k, 8)::int)::int + (d3 = substr(k, 8)::int)::int;
    return case when n > 0 then 1 + n else 0 end;
  end if;
  return 0;
end $$;

create or replace function public._wheel_round(p_game text, n bigint) returns void
language sql security definer set search_path = public as $$
  insert into greedy_rounds(id, bet_until, ends_at) values (_wheel_base(p_game) + n, to_timestamp(n * 35 + 25), to_timestamp(n * 35 + 35)) on conflict do nothing;
  insert into greedy_secret(round_id, result)
  values (_wheel_base(p_game) + n,
          case when p_game = 'sicbo' then (floor(_rand() * 6)::int + 1)::text || (floor(_rand() * 6)::int + 1)::text || (floor(_rand() * 6)::int + 1)::text
               else _wheel_pick(p_game) end)
  on conflict do nothing;
$$;

create or replace function public._wheel_settle(p_game text, rid bigint) returns void
language plpgsql security definer set search_path = public as $$
declare r greedy_rounds; res text; m numeric; g text; x record; np int := 0; tot bigint := 0;
begin
  select * into r from greedy_rounds where id = rid for update;
  if not found or r.settled or clock_timestamp() < r.bet_until then return; end if;
  select s.result into res from greedy_secret s where s.round_id = rid;
  if p_game <> 'sicbo' then
    select i.mult, 'g_' || i.grp into m, g from _wheel_items(p_game) i where i.item = res;
  end if;
  for x in
    select b.user_id, sum(b.amount) as bet,
           case when p_game = 'sicbo' then floor(sum(b.amount * _sicbo_mult(b.item, res)))::bigint
                else floor(coalesce(sum(b.amount) filter (where b.item = res), 0) * m
                         + coalesce(sum(b.amount) filter (where b.item = g), 0) * coalesce(_wheel_group_mult(g), 0))::bigint end as win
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

create or replace function public.wheel_state(p_game text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); n bigint := floor(extract(epoch from now()) / 35); base bigint; rid bigint;
  r greedy_rounds; old bigint; phase text;
begin
  if me is null then raise exception 'not signed in'; end if;
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo') then raise exception 'unknown game'; end if;
  base := _wheel_base(p_game); rid := base + n;
  perform _wheel_round(p_game, n);
  for old in select id from greedy_rounds where not settled and bet_until <= now() and id >= base and id < base + 1000000000000 order by id limit 30 loop
    perform _wheel_settle(p_game, old);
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
  if p_game not in ('greedy', 'fruit', 'fruit777', 'sicbo') then raise exception 'unknown game'; end if;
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

-- ---------------------------------------------------------------- slots helpers
create or replace function public._wpick(syms text[], ws numeric[]) returns text language plpgsql volatile as $$
declare t numeric := 0; u numeric; i int;
begin
  for i in 1 .. array_length(ws, 1) loop t := t + ws[i]; end loop;
  u := _rand() * t;
  for i in 1 .. array_length(ws, 1) loop
    u := u - ws[i];
    if u < 0 then return syms[i]; end if;
  end loop;
  return syms[array_length(syms, 1)];
end $$;

create or replace function public._slot_finish(me uuid, p_game text, bet bigint, payout bigint, res jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare w wallets;
begin
  if payout > 0 then
    w := _wallet_add(me, payout, 0, 'game_win', p_game, '{}');
    perform _game_track(me, p_game, 0, payout);
  else
    select * into w from wallets where user_id = me;
  end if;
  insert into game_plays(user_id, game, bet, payout, result) values (me, p_game, bet, payout, res);
  return res || jsonb_build_object('bet', bet, 'payout', payout, 'coins', w.coins, 'chests', _chest_state(me, p_game),
    'today', (select coalesce(sum(win), 0) from game_daily where user_id = me and game = p_game and day = _game_day()));
end $$;

-- ---------------------------------------------------------------- Super Gems
-- symbols J Q K A, green/blue/red gem, W = wild. 3 in a line pays x line bet (bet/5); the multiplier reel multiplies the spin.
create or replace function public.slot_gems_spin(p_bet bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); syms text[] := array['J','Q','K','A','G','B','R','W']; ws numeric[] := array[30,26,22,18,10,7,4,3];
  pays jsonb := '{"J":4,"Q":7,"K":11,"A":17,"G":32,"B":55,"R":110,"W":250}';
  lines int[][] := array[[0,1,2],[3,4,5],[6,7,8],[0,4,8],[6,4,2]];
  g text[] := '{}'; mult int; i int; j int; s text; base text; ok boolean; tot numeric := 0; won jsonb := '[]';
  factor numeric := setting_num('game_rtp', 0.95) / 0.95; payout bigint;
begin
  perform _game_check(me);
  perform _take_bet(me, p_bet, 'supergems', '{}');
  -- grid cells 0..8 row by row (row r, column c = r*3 + c)
  for i in 1 .. 9 loop g := g || _wpick(syms, ws); end loop;
  mult := _wpick(array['1','2','3','5','10','15'], array[60,20,10,6,3,1])::int;
  for i in 1 .. 5 loop
    base := null; ok := true;
    for j in 1 .. 3 loop
      s := g[lines[i][j] + 1];
      if s <> 'W' then
        if base is null then base := s; elsif base <> s then ok := false; end if;
      end if;
    end loop;
    if ok then
      tot := tot + (pays->>coalesce(base, 'W'))::numeric;
      won := won || jsonb_build_array(jsonb_build_object('line', i - 1, 'sym', coalesce(base, 'W')));
    end if;
  end loop;
  payout := floor(p_bet / 5.0 * tot * mult * factor)::bigint;
  return _slot_finish(me, 'supergems', p_bet, payout, jsonb_build_object('grid', to_jsonb(g), 'mult', mult, 'lines', won));
end $$;

-- ---------------------------------------------------------------- Super Ace
-- 5 columns x 4 rows, ways from the left; winning cards vanish, new ones drop in, each cascade raises the multiplier.
create or replace function public.slot_ace_spin(p_bet bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); syms text[] := array['S','C','H','D','J','Q','K','A','W']; ws numeric[] := array[14,14,13,13,10,9,8,7,2];
  pays jsonb := '{"S":[0.05,0.15,0.3],"C":[0.05,0.15,0.3],"H":[0.1,0.2,0.4],"D":[0.1,0.2,0.4],"J":[0.15,0.3,0.6],"Q":[0.2,0.4,0.8],"K":[0.3,0.6,1.2],"A":[0.5,1.0,2.0]}';
  mults int[] := array[1,2,3,5];
  g text[]; steps jsonb := '[]'; k int := 0; i int; c int; r int; sym text; ways numeric; n int; cnt int;
  hit boolean[]; stepwin numeric; total numeric := 0; keep text[]; col text[]; hits jsonb;
  factor numeric := setting_num('game_rtp', 0.95) / 0.95 * 0.58; payout bigint;
begin
  perform _game_check(me);
  perform _take_bet(me, p_bet, 'superace', '{}');
  g := '{}';
  for i in 1 .. 20 loop g := g || _wpick(syms, ws); end loop;   -- index = c*4 + r + 1
  loop
    hit := array_fill(false, array[20]); stepwin := 0; hits := '[]';
    foreach sym in array syms[1:8] loop
      ways := 1; n := 0;
      for c in 0 .. 4 loop
        cnt := 0;
        for r in 0 .. 3 loop
          if g[c * 4 + r + 1] in (sym, 'W') then cnt := cnt + 1; end if;
        end loop;
        exit when cnt = 0;
        ways := ways * cnt; n := n + 1;
      end loop;
      if n >= 3 then
        stepwin := stepwin + (pays->sym->>(n - 3))::numeric * ways;
        hits := hits || jsonb_build_array(jsonb_build_object('sym', sym, 'reels', n, 'ways', ways));
        for c in 0 .. n - 1 loop
          for r in 0 .. 3 loop
            if g[c * 4 + r + 1] in (sym, 'W') then hit[c * 4 + r + 1] := true; end if;
          end loop;
        end loop;
      end if;
    end loop;
    steps := steps || jsonb_build_array(jsonb_build_object('grid', to_jsonb(g), 'hit', to_jsonb(hit), 'mult', mults[least(k + 1, 4)],
                                                            'win', floor(p_bet * stepwin * mults[least(k + 1, 4)] * factor), 'hits', hits));
    exit when stepwin = 0 or k >= 12;
    total := total + stepwin * mults[least(k + 1, 4)];
    k := k + 1;
    -- drop: keep survivors at the bottom of each column, new cards on top
    for c in 0 .. 4 loop
      col := '{}';
      for r in 0 .. 3 loop
        if not hit[c * 4 + r + 1] then col := col || g[c * 4 + r + 1]; end if;
      end loop;
      keep := '{}';
      for i in 1 .. 4 - coalesce(array_length(col, 1), 0) loop keep := keep || _wpick(syms, ws); end loop;
      keep := keep || col;
      for r in 0 .. 3 loop g[c * 4 + r + 1] := keep[r + 1]; end loop;
    end loop;
  end loop;
  payout := floor(p_bet * total * factor)::bigint;
  return _slot_finish(me, 'superace', p_bet, payout, jsonb_build_object('steps', steps));
end $$;

-- ---------------------------------------------------------------- Fishing
-- every shot costs the bet; a fish worth xM is caught with chance rtp / M.
create or replace function public.fish_shoot(p_bet bigint, p_fish text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  fish jsonb := '{"clown":2,"puffer":3,"angel":5,"turtle":8,"octopus":10,"ray":15,"lion":20,"shark":30,"whale":50,"golden_shark":100,"dragon":200}';
  m numeric; caught boolean; payout bigint := 0; w wallets;
begin
  perform _game_check(me);
  m := (fish->>p_fish)::numeric;
  if m is null then raise exception 'unknown fish'; end if;
  w := _take_bet(me, p_bet, 'fishing', jsonb_build_object('fish', p_fish));
  caught := _rand() < setting_num('game_rtp', 0.95) / m;
  if caught then
    payout := floor(p_bet * m)::bigint;
    w := _wallet_add(me, payout, 0, 'game_win', 'fishing', jsonb_build_object('fish', p_fish));
    perform _game_track(me, 'fishing', 0, payout);
  end if;
  -- fishing is fast: log only catches and every 20th miss to keep the history light
  if caught or _rand() < 0.05 then
    insert into game_plays(user_id, game, bet, payout, result) values (me, 'fishing', p_bet, payout, jsonb_build_object('fish', p_fish, 'caught', caught));
  end if;
  return jsonb_build_object('caught', caught, 'mult', m, 'payout', payout, 'coins', w.coins);
end $$;

create or replace function public.fish_state()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('coins', (select coins from wallets where user_id = auth.uid()), 'chests', _chest_state(auth.uid(), 'fishing'),
    'today', (select coalesce(sum(win), 0) from game_daily where user_id = auth.uid() and game = 'fishing' and day = _game_day()))
$$;

revoke all on function public._sicbo_ok(text), public._sicbo_mult(text, text), public._wpick(text[], numeric[]),
  public._slot_finish(uuid, text, bigint, bigint, jsonb) from public, anon, authenticated;
revoke all on function public.slot_gems_spin(bigint), public.slot_ace_spin(bigint), public.fish_shoot(bigint, text), public.fish_state() from public, anon;
grant execute on function public.slot_gems_spin(bigint), public.slot_ace_spin(bigint), public.fish_shoot(bigint, text), public.fish_state() to authenticated;
