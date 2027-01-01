-- Card 29 and Hazari played live by up to four people in a room, empty seats played by the computer.
-- Same rules as the versions against the computer. The deck and every hand stay on the server.
-- No coins are involved.

alter table public.room_games drop constraint if exists room_games_kind_check;
alter table public.room_games add constraint room_games_kind_check check (kind in ('luckybag','pk','ludo','ttt','rps','bottle','rang','c29','hazari'));

-- ===================== Card 29 ===================== (a card is suit + rank, e.g. 'hJ', 'sT')
create or replace function public._c9_st(k text) returns int language sql immutable as $$ select 9 - strpos('J9ATKQ87', substr(k, 2, 1)) $$;
create or replace function public._c9_pt(k text) returns int language sql immutable as $$
  select case substr(k, 2, 1) when 'J' then 3 when '9' then 2 when 'A' then 1 when 'T' then 1 else 0 end $$;
create or replace function public._c9_list(j jsonb) returns text[] language sql immutable as $$
  select coalesce(array_agg(x order by n), '{}') from jsonb_array_elements_text(coalesce(j, '[]')) with ordinality t(x, n) $$;

create or replace function public._c9_beats(a text, b text, tr text) returns boolean language sql immutable as $$
  select case when tr is not null and left(a,1) = tr and left(b,1) <> tr then true
              when tr is not null and left(b,1) = tr and left(a,1) <> tr then false
              when left(a,1) <> left(b,1) then false
              else _c9_st(a) > _c9_st(b) end $$;

-- the [seat, card] that is winning the trick on the table
create or replace function public._c9_winner(st jsonb) returns jsonb language plpgsql immutable set search_path = public as $$
declare w jsonb := st->'trick'->0; t jsonb; tr text;
begin
  if (st->>'rev')::boolean and st->>'trump' <> 'j' then tr := st->>'trump'; end if;
  for t in select x from jsonb_array_elements(st->'trick') x loop
    if _c9_beats(t->>1, w->>1, tr) then w := t; end if;
  end loop;
  return w;
end $$;

create or replace function public._c9_legal(st jsonb, p int) returns text[] language plpgsql immutable set search_path = public as $$
declare h text[] := _c9_list(st->'hands'->p); f text[];
begin
  if jsonb_array_length(st->'trick') = 0 then return h; end if;
  select array_agg(k) into f from unnest(h) k where left(k,1) = left(st->'trick'->0->>1, 1);
  return coalesce(f, h);
end $$;

create or replace function public._c9_next(st jsonb, p int) returns int language plpgsql immutable as $$
declare q int := (p + 1) % 4; s int := (st->>'single')::int;
begin
  if s >= 0 and q = (s + 2) % 4 then q := (q + 1) % 4; end if;
  return q;
end $$;

-- total points of a hand, how strong its best suit is, and the suit to name as trump
create or replace function public._c9_strength(h text[], out pts int, out best numeric, out suit text)
language plpgsql volatile set search_path = public as $$
begin
  select coalesce(sum(_c9_pt(k)), 0) into pts from unnest(h) k;
  select max(v) into best from (
    select sum(_c9_pt(k) * 1.5 + case substr(k,2,1) when 'J' then 2 when '9' then 1 else 0 end) + count(*) * 1.2 v
      from unnest(h) k group by left(k,1)) q;
  select left(k,1) into suit from unnest(h) k group by 1 order by sum(_c9_pt(k) * 2 + 1) desc, gen_random_uuid() limit 1;
end $$;

-- a new hand: four cards each, then bidding (the start seat moves round each hand)
create or replace function public._c9_deal(st jsonb) returns jsonb language plpgsql volatile set search_path = public as $$
declare d text[]; n int := coalesce((st->>'hand_no')::int, -1) + 1; s int;
begin
  select array_agg(x.s || r order by gen_random_uuid()) into d
    from unnest(array['s','h','d','c']) x(s), unnest(array['J','9','A','T','K','Q','8','7']) r;
  s := (n + 1) % 4;
  return st || jsonb_build_object('hand_no', n,
    'hands', jsonb_build_array(to_jsonb(d[1:4]), to_jsonb(d[5:8]), to_jsonb(d[9:12]), to_jsonb(d[13:16])),
    'rest', to_jsonb(d[17:32]), 'phase', 'bid', 'turn', s, 'start', s, 'bi', 0, 'bid', 0, 'bidder', -1, 'trump', null,
    'seven', false, 'ind', null, 'rev', false, 'trick', '[]'::jsonb, 'won', '[0,0]'::jsonb, 'tricks', 0, 'winp', -1, 'pp', 0,
    'single', -1, 'mar', null, 'result', null, 'msg', 'Dealing… bidding starts');
end $$;

create or replace function public._c9_bid(st jsonb, p int, v int) returns jsonb language plpgsql volatile set search_path = public as $$
declare bi int := (st->>'bi')::int + 1; who text := st->'names'->>p;
begin
  if v > 0 then st := st || jsonb_build_object('bid', v, 'bidder', p, 'msg', who || ' bids ' || v);
  else st := st || jsonb_build_object('msg', who || ' passes'); end if;
  st := st || jsonb_build_object('bi', bi, 'turn', (p + 1) % 4);
  if bi >= 4 then st := st || jsonb_build_object('phase', 'trump', 'turn', (st->>'bidder')::int,
      'msg', (st->'names'->>((st->>'bidder')::int)) || ' won the bid · choosing trump'); end if;
  return st;
end $$;

create or replace function public._c9_trump(st jsonb, t text) returns jsonb language plpgsql volatile set search_path = public as $$
declare b int := (st->>'bidder')::int; r text[] := _c9_list(st->'rest'); i int; nc text[]; ind text;
begin
  for i in 0 .. 3 loop
    nc := r[i*4+1 : i*4+4];
    if t = '7' and i = b then
      ind := nc[3];
      nc := array[nc[1], nc[2], nc[4]];
    end if;
    st := jsonb_set(st, array['hands', i::text], (st->'hands'->i) || to_jsonb(nc));
  end loop;
  return st || jsonb_build_object('rest', '[]'::jsonb, 'trump', case when t = '7' then left(ind, 1) else t end,
    'ind', ind, 'seven', t = '7', 'phase', 'single', 'turn', b,
    'msg', case t when '7' then '7th card trump is set (hidden) · cards dealt' when 'j' then 'Joker: no trump this hand' else 'Trump is set (hidden) · cards dealt' end);
end $$;

-- start the trick-taking: single = -1 for a normal hand, else the seat playing alone
create or replace function public._c9_go(st jsonb, single int) returns jsonb language plpgsql volatile set search_path = public as $$
declare p int := case when single >= 0 then single else (st->>'start')::int end;
begin
  st := st || jsonb_build_object('phase', 'play', 'single', single, 'turn', p,
    'msg', case when single >= 0 then (st->'names'->>single) || ' plays a single hand · partner sits out' else 'Play starts' end);
  if st->>'ind' is not null and p = (st->>'bidder')::int and jsonb_array_length(st->'hands'->p) = 0 then
    st := jsonb_set(st, array['hands', p::text], jsonb_build_array(st->>'ind')) || '{"ind":null}';
  end if;
  return st;
end $$;

create or replace function public._c9_play(st jsonb, p int, k text) returns jsonb language plpgsql volatile set search_path = public as $$
declare h text[] := _c9_list(st->'hands'->p); n int := jsonb_array_length(st->'trick'); lead text; tr text; b int := (st->>'bidder')::int;
        need int; w jsonb; pts int; t int; msg text := null; q int;
begin
  if n > 0 then lead := left(st->'trick'->0->>1, 1); end if;
  -- the hidden trump is shown the first time someone cannot follow suit
  if n > 0 and not (st->>'rev')::boolean and left(k,1) <> lead and not exists (select 1 from unnest(h) x where left(x,1) = lead) then
    st := st || '{"rev":true}';
    if st->>'ind' is not null then
      st := jsonb_set(st, array['hands', b::text], (st->'hands'->b) || jsonb_build_array(st->>'ind')) || '{"ind":null}';
    end if;
    msg := case st->>'trump' when 'j' then 'No trump (Joker) · highest card of the lead suit wins' else 'Trump revealed' end;
  end if;
  tr := st->>'trump';
  h := _c9_list(st->'hands'->p);
  if st->>'mar' is null and left(k,1) = tr and substr(k,2,1) in ('K','Q') and (tr || 'K') = any(h) and (tr || 'Q') = any(h)
     and ((st->>'rev')::boolean or n = 0 or lead = tr) and (st->>'single')::int < 0 then
    st := st || jsonb_build_object('mar', p % 2);
    msg := 'Marriage! K+Q of trump · ' || (st->'names'->>p);
  end if;
  st := jsonb_set(st, array['hands', p::text], (st->'hands'->p) - k);
  st := st || jsonb_build_object('trick', (st->'trick') || jsonb_build_array(jsonb_build_array(p, k)));
  need := case when (st->>'single')::int >= 0 then 3 else 4 end;
  if n + 1 < need then
    q := _c9_next(st, p);
    st := st || jsonb_build_object('turn', q, 'msg', coalesce(msg, (st->'names'->>q) || ' is playing…'));
    if st->>'ind' is not null and q = b and jsonb_array_length(st->'hands'->q) = 0 then
      st := jsonb_set(st, array['hands', q::text], jsonb_build_array(st->>'ind')) || '{"ind":null}';
    end if;
    return st;
  end if;
  w := _c9_winner(st);
  select sum(_c9_pt(x->>1)) into pts from jsonb_array_elements(st->'trick') x;
  t := (st->>'tricks')::int + 1;
  st := jsonb_set(st, array['won', (((w->>0)::int) % 2)::text],
          to_jsonb((st->'won'->>(((w->>0)::int) % 2))::int + pts + case when t = 8 then 1 else 0 end));
  return st || jsonb_build_object('phase', 'wait', 'winp', (w->>0)::int, 'pp', pts, 'tricks', t, 'turn', (w->>0)::int,
    'msg', (st->'names'->>((w->>0)::int)) || ' wins the trick · ' || pts || case when pts = 1 then ' point' else ' points' end);
end $$;

-- the trick has been seen: clear it, and finish the hand if it is decided
create or replace function public._c9_collect(st jsonb) returns jsonb language plpgsql volatile set search_path = public as $$
declare w int := (st->>'winp')::int; s int := (st->>'single')::int; t int := (st->>'tricks')::int; bt int; got int; tg int; ok boolean; ct int;
begin
  st := st || jsonb_build_object('trick', '[]'::jsonb, 'winp', -1);
  if s >= 0 and (w <> s or t = 8) then
    ok := w = s; ct := s % 2;
    st := jsonb_set(st, array['gs', ct::text], to_jsonb((st->'gs'->>ct)::int + case when ok then 3 else -3 end));
    return st || jsonb_build_object('phase', 'done', 'result', jsonb_build_object('single', true, 'ok', ok),
      'msg', (st->'names'->>s) || case when ok then ' won all 8 tricks!' else ' lost a trick' end);
  end if;
  if t = 8 then
    bt := (st->>'bidder')::int % 2;
    got := (st->'won'->>bt)::int;
    tg := case when st->>'mar' is null then (st->>'bid')::int when (st->>'mar')::int = bt then greatest(16, (st->>'bid')::int - 4) else (st->>'bid')::int + 4 end;
    ok := got >= tg;
    st := jsonb_set(st, array['gs', bt::text], to_jsonb((st->'gs'->>bt)::int + case when ok then 1 else -1 end));
    return st || jsonb_build_object('phase', 'done', 'result', jsonb_build_object('single', false, 'ok', ok, 'target', tg), 'msg', 'Hand finished');
  end if;
  st := st || jsonb_build_object('phase', 'play', 'turn', w, 'msg', (st->'names'->>w) || ' leads');
  if st->>'ind' is not null and w = (st->>'bidder')::int and jsonb_array_length(st->'hands'->w) = 0 then
    st := jsonb_set(st, array['hands', w::text], jsonb_build_array(st->>'ind')) || '{"ind":null}';
  end if;
  return st;
end $$;

-- the card the computer plays
create or replace function public._c9_choose(st jsonb, p int) returns text language plpgsql volatile set search_path = public as $$
declare l text[] := _c9_legal(st, p); h text[] := _c9_list(st->'hands'->p); tr text := st->>'trump'; rev boolean := (st->>'rev')::boolean;
        w jsonb; pw boolean; lead text; eff text; c text; n int := jsonb_array_length(st->'trick');
begin
  if st->>'mar' is null and rev and (tr || 'K') = any(h) and (tr || 'Q') = any(h) then
    select x into c from unnest(l) x where x in (tr || 'K', tr || 'Q') limit 1;
    if c is not null then return c; end if;
  end if;
  if n = 0 then
    select x into c from unnest(l) x order by (left(x,1) = coalesce(tr, '')), _c9_st(x) desc, gen_random_uuid() limit 1;
    return c;
  end if;
  w := _c9_winner(st);
  pw := (w->>0)::int % 2 = p % 2;
  lead := left(st->'trick'->0->>1, 1);
  if rev and tr <> 'j' then eff := tr; end if;
  if exists (select 1 from unnest(l) x where left(x,1) = lead) then
    if pw and n = 3 then
      select x into c from unnest(l) x order by _c9_pt(x) desc, gen_random_uuid() limit 1;
    elsif not pw then
      select x into c from unnest(l) x where _c9_beats(x, w->>1, eff) order by _c9_st(x) limit 1;
    end if;
    if c is null then select x into c from unnest(l) x order by _c9_pt(x), _c9_st(x) limit 1; end if;
    return c;
  end if;
  if not pw and tr <> 'j' then
    select x into c from unnest(l) x where left(x,1) = tr and _c9_beats(x, w->>1, tr) order by _c9_st(x) limit 1;
    if c is not null then return c; end if;
  end if;
  select x into c from unnest(l) x order by (left(x,1) = coalesce(tr, '')), _c9_pt(x), _c9_st(x) limit 1;
  return c;
end $$;

-- the computer's turn, also used when a person runs out of time
create or replace function public._c9_auto(st jsonb, bot boolean) returns jsonb language plpgsql volatile set search_path = public as $$
declare p int := (st->>'turn')::int; ph text := st->>'phase'; h text[]; s record; need int; v int := 0; tr text; r float8 := random(); forced boolean; n int;
begin
  if ph = 'wait' then return _c9_collect(st); end if;
  h := _c9_list(st->'hands'->p);
  if ph = 'bid' then
    need := case when (st->>'bid')::int > 0 then (st->>'bid')::int + 1 else 16 end;
    forced := (st->>'bid')::int = 0 and (st->>'bi')::int = 3;
    if bot then
      select * into s from _c9_strength(h);
      if round(13 + s.pts * 1.1 + s.best * .5) >= need and need <= 24 then v := need; end if;
    end if;
    if forced and v = 0 then v := 16; end if;
    return _c9_bid(st, p, v);
  elsif ph = 'trump' then
    select * into s from _c9_strength(h);
    tr := s.suit;
    if bot and s.best < 5 and r < .5 then tr := 'j'; elsif bot and r < .1 then tr := '7'; end if;
    return _c9_trump(st, tr);
  elsif ph = 'single' then
    tr := st->>'trump';
    n := (select count(*) from unnest(h) x where left(x,1) = tr) + case when st->>'ind' is not null then 1 else 0 end;
    if bot and tr <> 'j' and (tr || 'J') = any(h) and (tr || '9') = any(h) and n >= 5 and r < .7 then return _c9_go(st, p); end if;
    return _c9_go(st, -1);
  elsif ph = 'play' then
    return _c9_play(st, p, _c9_choose(st, p));
  end if;
  return st;
end $$;

-- ===================== Hazari ===================== (13 cards in four groups of 3, 3, 3 and 4)
create or replace function public._hz_v(k text) returns int language sql immutable as $$ select strpos('23456789TJQKA', substr(k, 2, 1)) + 1 $$;
create or replace function public._hz_pt(k text) returns int language sql immutable as $$
  select case when substr(k,2,1) = 'A' then 11 when substr(k,2,1) in ('T','J','Q','K') then 10 else _hz_v(k) end $$;

-- category first (6 Troy, 5 Color Run, 4 Run, 3 Color, 2 Pair, 1 Indi), then the ranks that decide
create or replace function public._hz3(a text, b text, c text) returns int[] language plpgsql immutable set search_path = public as $$
declare v int[]; fl boolean := left(a,1) = left(b,1) and left(b,1) = left(c,1); run boolean := false; hi int;
begin
  select array_agg(x order by x desc) into v from unnest(array[_hz_v(a), _hz_v(b), _hz_v(c)]) x;
  hi := v[1];
  if v[1] = v[2] and v[2] = v[3] then return array[6, v[1]]; end if;
  if v[1] - 1 = v[2] and v[2] - 1 = v[3] then run := true;
  elsif v[1] = 14 and v[2] = 3 and v[3] = 2 then run := true; hi := 3; end if;
  if run and fl then return array[5, hi]; end if;
  if run then return array[4, hi]; end if;
  if fl then return array[3] || v; end if;
  if v[1] = v[2] then return array[2, v[1], v[3]]; end if;
  if v[2] = v[3] then return array[2, v[2], v[1]]; end if;
  return array[1] || v;
end $$;

create or replace function public._hz_key(g text[]) returns int[] language plpgsql immutable set search_path = public as $$
declare k int[]; t int[]; om int; i int; r text[];
begin
  if array_length(g, 1) = 3 then k := _hz3(g[1], g[2], g[3]);
  else
    for i in 1 .. 4 loop
      r := g[1:i-1] || g[i+1:4];
      t := _hz3(r[1], r[2], r[3]);
      if k is null or t > k then k := t; om := _hz_v(g[i]); end if;
    end loop;
    k := k || om;
  end if;
  return k || (select max(_hz_v(x) * 4 + strpos('cdhs', left(x,1)) - 1) from unnest(g) x);
end $$;

-- the computer's arrangement: the strongest three, then the next, then the next; four are left over
create or replace function public._hz_bot(h text[]) returns jsonb language plpgsql immutable set search_path = public as $$
declare rest text[] := h; best text[]; out jsonb := '[]'; i int;
begin
  for i in 1 .. 3 loop
    select array[a.x, b.x, c.x] into best
      from unnest(rest) with ordinality a(x, n)
      join unnest(rest) with ordinality b(x, n) on b.n > a.n
      join unnest(rest) with ordinality c(x, n) on c.n > b.n
     order by _hz_key(array[a.x, b.x, c.x]) desc limit 1;
    out := out || jsonb_build_array(to_jsonb(best));
    rest := array(select x from unnest(rest) x where x <> all(best));
  end loop;
  return out || jsonb_build_array(to_jsonb(rest));
end $$;

create or replace function public._hz_deal(st jsonb, humans int) returns jsonb language plpgsql volatile set search_path = public as $$
declare d text[]; i int; arr jsonb := '[]'; hands jsonb := '[]'; h text[];
begin
  select array_agg(x.s || r order by gen_random_uuid()) into d
    from unnest(array['s','h','d','c']) x(s), unnest(array['2','3','4','5','6','7','8','9','T','J','Q','K','A']) r;
  for i in 0 .. 3 loop
    h := d[i*13+1 : i*13+13];
    hands := hands || jsonb_build_array(to_jsonb(h));
    arr := arr || jsonb_build_array(case when i >= humans or (st->'gone') @> to_jsonb(i) then _hz_bot(h) end);
  end loop;
  return st || jsonb_build_object('hands', hands, 'arr', arr, 'phase', 'arrange', 'gain', '[0,0,0,0]'::jsonb,
    'at', extract(epoch from now()), 'msg', 'Arrange your cards · 60s');
end $$;

-- everyone has arranged: work out the four rounds
create or replace function public._hz_finish(st jsonb) returns jsonb language plpgsql volatile set search_path = public as $$
declare r int; i int; w int; k int[]; bk int[]; v int; vals int[]; gain int[] := array[0,0,0,0]; total int; g text[];
begin
  for r in 0 .. 3 loop
    w := 0; bk := null; vals := array[0,0,0,0]; total := 0;
    for i in 0 .. 3 loop
      g := _c9_list(st->'arr'->i->r);
      k := _hz_key(g);
      if bk is null or k > bk then bk := k; w := i; end if;
      select sum(_hz_pt(x)) into v from unnest(g) x;
      vals[i+1] := v; total := total + v;
    end loop;
    gain[w+1] := gain[w+1] + total - vals[w+1];
  end loop;
  return st || jsonb_build_object('phase', 'done', 'gain', to_jsonb(gain),
    'score', (select jsonb_agg((st->'score'->>(n-1))::int + gain[n] order by n) from generate_series(1,4) n), 'msg', 'Deal finished');
end $$;

-- ===================== the room table =====================
create or replace function public._ct_load(g public.room_games) returns jsonb language sql security definer set search_path = public as $$
  select data from room_game_secrets where game_id = g.id and user_id = g.host_id and round = 0 $$;

create or replace function public._ct_save(g public.room_games, st jsonb) returns public.room_games
language plpgsql security definer set search_path = public as $$
declare r public.room_games;
begin
  st := st || jsonb_build_object('seq', coalesce((st->>'seq')::int, 0) + 1);
  update room_game_secrets set data = st where game_id = g.id and user_id = g.host_id and round = 0;
  update room_games set updated_at = now(), state = jsonb_build_object('seq', (st->>'seq')::int) where id = g.id returning * into r;
  return r;
end $$;

create or replace function public._ct_start(g public.room_games) returns public.room_games
language plpgsql security definer set search_path = public as $$
declare names jsonb := '[]'; i int; st jsonb; bots text[] := array['AI Rex','AI Nova','AI Zed']; nh int := array_length(g.players, 1); r public.room_games;
begin
  for i in 0 .. 3 loop
    names := names || to_jsonb(case when i < nh then coalesce((select username from profiles where id = g.players[i + 1]), 'Player') else bots[i] end);
  end loop;
  st := jsonb_build_object('names', names, 'gone', '[]'::jsonb, 'seq', 1);
  if g.kind = 'c29' then st := _c9_deal(st || '{"gs":[0,0]}');
  else st := _hz_deal(st || '{"score":[0,0,0,0]}', nh); end if;
  insert into room_game_secrets(game_id, user_id, round, data) values (g.id, g.host_id, 0, st)
    on conflict (game_id, user_id, round) do update set data = excluded.data;
  update room_games set status = 'playing', state = '{"seq":1}', updated_at = now() where id = g.id returning * into r;
  return r;
end $$;

create or replace function public.card_open(p_room bigint, p_kind text)
returns public.room_games language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games; title text;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not feature_on('online_cards') then raise exception 'online cards are not open yet'; end if;
  if p_kind not in ('c29','hazari') then raise exception 'unknown game'; end if;
  if not _room_member(p_room, me) then raise exception 'join the room first'; end if;
  title := case p_kind when 'c29' then 'Card 29' else 'Hazari' end;
  perform 1 from rooms where id = p_room for update;
  update room_games set status = 'cancelled' where room_id = p_room and kind = p_kind
     and ((status = 'waiting' and updated_at < now() - interval '10 minutes') or (status = 'playing' and updated_at < now() - interval '3 minutes'));
  if exists (select 1 from room_games where room_id = p_room and kind = p_kind and status in ('waiting','playing')) then
    raise exception 'a % table is already open in this room', title;
  end if;
  insert into room_games(room_id, kind, host_id, players, max_players, status)
    values (p_room, p_kind, me, array[me], 4, 'waiting') returning * into g;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'opened ' || title || ' — tap to join 🎮');
  return g;
end $$;

create or replace function public.card_join(p_id bigint)
returns public.room_games language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into g from room_games where id = p_id and kind in ('c29','hazari') for update;
  if not found then raise exception 'game not found'; end if;
  if not _room_member(g.room_id, me) then raise exception 'join the room first'; end if;
  if me = any(g.players) then return g; end if;
  if g.status <> 'waiting' then raise exception 'this game has already started'; end if;
  if array_length(g.players, 1) >= 4 then raise exception 'this game is full'; end if;
  update room_games set players = players || me, updated_at = now() where id = p_id returning * into g;
  if array_length(g.players, 1) = 4 then g := _ct_start(g); end if;
  return g;
end $$;

create or replace function public.card_start(p_id bigint)
returns public.room_games language plpgsql security definer set search_path = public as $$
declare g room_games;
begin
  select * into g from room_games where id = p_id and kind in ('c29','hazari') for update;
  if not found or g.host_id <> auth.uid() then raise exception 'only the host can start'; end if;
  if g.status <> 'waiting' then return g; end if;
  return _ct_start(g);
end $$;

create or replace function public.card_leave(p_id bigint)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games; st jsonb; idx int;
begin
  select * into g from room_games where id = p_id and kind in ('c29','hazari') for update;
  if not found or not (me = any(g.players)) then return; end if;
  if g.status = 'waiting' then
    if g.host_id = me then update room_games set status = 'cancelled', updated_at = now() where id = p_id;
    else update room_games set players = array_remove(players, me), updated_at = now() where id = p_id; end if;
  elsif g.status = 'playing' then
    -- the computer takes over the seat
    idx := array_position(g.players, me) - 1;
    st := _ct_load(g);
    if not (st->'gone') @> to_jsonb(idx) then st := jsonb_set(st, '{gone}', (st->'gone') || to_jsonb(idx)); end if;
    if jsonb_array_length(st->'gone') >= array_length(g.players, 1) then
      update room_games set status = 'cancelled', updated_at = now() where id = p_id;
    else perform _ct_save(g, st); end if;
  end if;
end $$;

-- what this person may see; also moves the computer and anyone who ran out of time
create or replace function public.card_sync(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games; st jsonb; p int; turn int; bot boolean; wait interval; ph text; i int; due boolean; base jsonb;
        late boolean;
begin
  select * into g from room_games where id = p_id and kind in ('c29','hazari');
  if not found or not (me = any(g.players)) then raise exception 'you are not in this game'; end if;
  p := array_position(g.players, me) - 1;
  if g.status = 'waiting' then
    return jsonb_build_object('status', 'waiting', 'seat', p, 'host', g.host_id = me);
  end if;
  st := _ct_load(g);
  if st is null then return jsonb_build_object('status', g.status, 'seat', p); end if;
  if g.status = 'playing' then
    select * into g from room_games where id = p_id for update;
    st := _ct_load(g);
    ph := st->>'phase';
    if g.kind = 'c29' and ph <> 'done' then
      turn := (st->>'turn')::int;
      bot := turn >= array_length(g.players, 1) or (st->'gone') @> to_jsonb(turn);
      wait := case when ph = 'wait' then interval '3 seconds' when bot then interval '1.3 seconds' else interval '13 seconds' end;
      if now() - g.updated_at >= wait then
        st := _c9_auto(st, bot);
        g := _ct_save(g, st);
        st := _ct_load(g);
      end if;
    elsif g.kind = 'hazari' and ph = 'arrange' then
      late := extract(epoch from now()) - (st->>'at')::numeric >= 65;
      due := false;
      for i in 0 .. array_length(g.players, 1) - 1 loop
        if jsonb_typeof(st->'arr'->i) = 'null' and (late or (st->'gone') @> to_jsonb(i)) then
          st := jsonb_set(st, array['arr', i::text], _hz_bot(_c9_list(st->'hands'->i)));
          due := true;
        end if;
      end loop;
      if not exists (select 1 from jsonb_array_elements(st->'arr') x where jsonb_typeof(x) = 'null') then
        st := _hz_finish(st); due := true;
      end if;
      if due then g := _ct_save(g, st); st := _ct_load(g); end if;
    end if;
  end if;
  ph := st->>'phase';
  base := jsonb_build_object('kind', g.kind, 'status', g.status, 'seat', p, 'host', g.host_id = me, 'seq', (st->>'seq')::int,
    'names', st->'names', 'phase', ph, 'hand', st->'hands'->p, 'msg', st->>'msg');
  if g.kind = 'hazari' then
    return base || jsonb_build_object('score', st->'score', 'gain', st->'gain',
      'sent', jsonb_typeof(st->'arr'->p) <> 'null',
      'left', greatest(0, 60 - floor(extract(epoch from now()) - (st->>'at')::numeric))::int,
      'arr', case when ph = 'done' then st->'arr' end);
  end if;
  turn := (st->>'turn')::int;
  return base || jsonb_build_object(
    'counts', (select jsonb_agg(jsonb_array_length(h) + case when st->>'ind' is not null and n - 1 = (st->>'bidder')::int then 1 else 0 end order by n)
                 from jsonb_array_elements(st->'hands') with ordinality x(h, n)),
    'turn', turn, 'bid', (st->>'bid')::int, 'bidder', (st->>'bidder')::int,
    -- the trump stays a secret until someone cannot follow suit; only the bidder knows it
    'trump', case when st->>'trump' is null then null when (st->>'rev')::boolean or p = (st->>'bidder')::int then st->>'trump' else '?' end,
    'rev', (st->>'rev')::boolean, 'single', (st->>'single')::int, 'mar', st->'mar', 'won', st->'won', 'tricks', (st->>'tricks')::int,
    'trick', st->'trick', 'winp', (st->>'winp')::int, 'pp', (st->>'pp')::int, 'gs', st->'gs', 'result', st->'result',
    'forced', (st->>'bid')::int = 0 and (st->>'bi')::int = 3,
    'legal', case when ph = 'play' and turn = p then to_jsonb(_c9_legal(st, p)) else '[]'::jsonb end);
end $$;

-- one move by a player
create or replace function public.card_act(p_id bigint, p_move jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g room_games; st jsonb; p int; t text := p_move->>'t'; ph text; v int; k text; need int; a text[]; h text[]; groups jsonb := p_move->'groups';
begin
  select * into g from room_games where id = p_id and kind in ('c29','hazari') for update;
  if not found or not (me = any(g.players)) then raise exception 'you are not in this game'; end if;
  if g.status <> 'playing' then return card_sync(p_id); end if;
  p := array_position(g.players, me) - 1;
  st := _ct_load(g);
  if st is null or (st->'gone') @> to_jsonb(p) then raise exception 'you left this game'; end if;
  ph := st->>'phase';
  if t = 'next' then
    if ph <> 'done' then return card_sync(p_id); end if;
    if g.kind = 'c29' then st := _c9_deal(st);
    else
      if exists (select 1 from jsonb_array_elements_text(st->'score') x where x::int >= 1000) then st := st || '{"score":[0,0,0,0]}'; end if;
      st := _hz_deal(st, array_length(g.players, 1));
    end if;
  elsif g.kind = 'hazari' then
    if t <> 'arrange' or ph <> 'arrange' then raise exception 'that move is not possible now'; end if;
    if jsonb_typeof(st->'arr'->p) <> 'null' then return card_sync(p_id); end if;
    if jsonb_typeof(groups) <> 'array' or jsonb_array_length(groups) <> 4
       or jsonb_array_length(groups->0) <> 3 or jsonb_array_length(groups->1) <> 3 or jsonb_array_length(groups->2) <> 3 or jsonb_array_length(groups->3) <> 4 then
      raise exception 'arrange all 13 cards';
    end if;
    select array_agg(x order by x) into a from jsonb_array_elements(groups) gr, jsonb_array_elements_text(gr) x;
    select array_agg(x order by x) into h from unnest(_c9_list(st->'hands'->p)) x;
    if a is distinct from h then raise exception 'those are not your cards'; end if;
    st := jsonb_set(st, array['arr', p::text], groups);
  else
    if (st->>'turn')::int <> p or ph in ('wait','done') then raise exception 'not your turn'; end if;
    if t = 'bid' and ph = 'bid' then
      v := coalesce((p_move->>'v')::int, 0);
      need := case when (st->>'bid')::int > 0 then (st->>'bid')::int + 1 else 16 end;
      if v = 0 and (st->>'bid')::int = 0 and (st->>'bi')::int = 3 then raise exception 'you must bid'; end if;
      if v <> 0 and (v < need or v > 28) then raise exception 'bid % to 28', need; end if;
      st := _c9_bid(st, p, v);
    elsif t = 'trump' and ph = 'trump' and p_move->>'s' in ('s','h','d','c','j','7') then
      st := _c9_trump(st, p_move->>'s');
    elsif t = 'single' and ph = 'single' then
      st := _c9_go(st, case when (p_move->>'yes')::boolean then p else -1 end);
    elsif t = 'play' and ph = 'play' then
      k := p_move->>'card';
      if k is null or not k = any(_c9_legal(st, p)) then raise exception 'you cannot play that card'; end if;
      st := _c9_play(st, p, k);
    else raise exception 'that move is not possible now';
    end if;
  end if;
  g := _ct_save(g, st);
  return card_sync(p_id);
end $$;

do $$ declare f text; begin
  for f in select oid::regprocedure::text from pg_proc where pronamespace = 'public'::regnamespace and (proname like '\_c9\_%' or proname like '\_hz%' or proname like '\_ct\_%') loop
    execute 'revoke execute on function ' || f || ' from public, anon, authenticated';
  end loop;
end $$;
revoke execute on function public.card_open(bigint,text), public.card_join(bigint), public.card_start(bigint), public.card_leave(bigint),
  public.card_act(bigint,jsonb), public.card_sync(bigint) from public, anon;
grant execute on function public.card_open(bigint,text), public.card_join(bigint), public.card_start(bigint), public.card_leave(bigint),
  public.card_act(bigint,jsonb), public.card_sync(bigint) to authenticated;

-- card tables in rooms are on
insert into app_settings(key, value) values ('feature_online_cards', 'true')
  on conflict (key) do update set value = excluded.value, updated_at = now();
