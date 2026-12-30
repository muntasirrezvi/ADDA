-- Super Gems: new pay table. A winning line pays total bet × symbol × the multiplier reel.
-- J 0.4, Q 1, K 1.6, A 2, green 2.4, blue 3, red 4, lion (wild) 5. About 96% back over time.
create or replace function public.slot_gems_spin(p_bet bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); syms text[] := array['J','Q','K','A','G','B','R','W']; ws numeric[] := array[18,18,16,14,13,7,7,7];
  pays jsonb := '{"J":0.4,"Q":1,"K":1.6,"A":2,"G":2.4,"B":3,"R":4,"W":5}';
  lines int[][] := array[[0,1,2],[3,4,5],[6,7,8],[0,4,8],[6,4,2]];   -- same order as before, so old app versions draw the right line
  g text[] := '{}'; mult int; i int; j int; s text; base text; ok boolean; tot numeric := 0; won jsonb := '[]';
  factor numeric := setting_num('game_rtp', 0.95) / 0.95; payout bigint;
begin
  perform _game_check(me);
  perform _take_bet(me, p_bet, 'supergems', '{}');
  -- grid cells 0..8 row by row (row r, column c = r*3 + c)
  for i in 1 .. 9 loop g := g || _wpick(syms, ws); end loop;
  mult := _wpick(array['1','2','3','5','10','15'], array[57,22,12,6,2,1])::int;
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
  payout := floor(p_bet * tot * mult * factor)::bigint;
  return _slot_finish(me, 'supergems', p_bet, payout, jsonb_build_object('grid', to_jsonb(g), 'mult', mult, 'lines', won));
end $$;
