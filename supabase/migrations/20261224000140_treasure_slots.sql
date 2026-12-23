-- Treasure Slots: 5 reels x 3 rows, 10 lines. Drawn on the server. The reel weights and the
-- paytable give back about 94% (the design's sample numbers gave back far more than was bet).
create table if not exists public.treasure_free (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  spins int not null default 0,
  line bigint not null default 0      -- coins per line of the spin that won them
);
alter table public.treasure_free enable row level security;
revoke all on public.treasure_free from anon, authenticated;

-- symbols: 0 chest, 1 wild, 2 compass, 3 pistol, 4 swords, 5 map (scatter)
create or replace function public._treasure_symbol() returns int language plpgsql as $$
declare w numeric[] := array[1.55, 0.55, 4, 5, 6, 1.09]; x numeric := _rand()::numeric * 18.19; k int := 1;
begin
  while k < 6 and x > w[k] loop x := x - w[k]; k := k + 1; end loop;
  return k - 1;
end $$;

create or replace function public.treasure_state() returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('free', coalesce((select spins from treasure_free where user_id = auth.uid()), 0),
                            'line', coalesce((select line from treasure_free where user_id = auth.uid()), 0))
$$;

create or replace function public.treasure_spin(p_line bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); f treasure_free; w wallets;
  lines int[] := array[[1,1,1,1,1],[0,0,0,0,0],[2,2,2,2,2],[0,1,2,1,0],[2,1,0,1,2],[0,0,1,2,2],[2,2,1,0,0],[1,0,0,0,1],[1,2,2,2,1],[0,1,1,1,0]];
  pays int[] := array[[8,40,250],[8,40,250],[3,15,80],[2,8,40],[1,5,30]];
  g int[] := '{}'; v_line bigint; v_bet bigint; v_free boolean; v_total bigint := 0; v_wins jsonb := '[]';
  l int; c int; k int; v_base int; n int; sc int := 0; added int := 0;
begin
  perform _game_check(me);
  insert into treasure_free(user_id) values (me) on conflict do nothing;
  select * into f from treasure_free where user_id = me for update;
  v_free := f.spins > 0;
  if v_free then
    v_line := f.line; v_bet := v_line * 10;
    update treasure_free set spins = spins - 1 where user_id = me returning * into f;
  else
    if p_line is null or p_line not in (1000, 2000, 5000, 10000, 20000, 50000) then raise exception 'choose a coin per line'; end if;
    v_line := p_line; v_bet := p_line * 10;
    w := _take_bet(me, v_bet, 'treasure', jsonb_build_object('line', p_line));
  end if;
  for c in 0..14 loop          -- reel by reel: cell = reel * 3 + row
    k := _treasure_symbol();
    g := g || k;
    if k = 5 then sc := sc + 1; end if;
  end loop;
  for l in 1..10 loop
    v_base := 1;
    for c in 1..5 loop
      k := g[(c - 1) * 3 + lines[l][c] + 1];
      if k <> 1 then v_base := k; exit; end if;
    end loop;
    continue when v_base = 5;
    n := 0;
    for c in 1..5 loop
      k := g[(c - 1) * 3 + lines[l][c] + 1];
      exit when k <> v_base and k <> 1;
      n := n + 1;
    end loop;
    if n >= 3 then
      v_total := v_total + pays[v_base + 1][n - 2] * v_line;
      v_wins := v_wins || jsonb_build_object('line', l - 1, 'n', n, 'symbol', v_base, 'win', pays[v_base + 1][n - 2] * v_line);
    end if;
  end loop;
  if sc >= 3 then
    added := case when sc = 3 then 5 when sc = 4 then 8 else 12 end;
    update treasure_free set spins = spins + added, line = v_line where user_id = me returning * into f;
  end if;
  if v_total > 0 then
    perform _wallet_add(me, v_total, 0, 'game_win', 'treasure', jsonb_build_object('line', v_line));
    perform _game_track(me, 'treasure', 0, v_total);
  end if;
  insert into game_plays(user_id, game, bet, payout, result)
    values (me, 'treasure', case when v_free then 0 else v_bet end, v_total, jsonb_build_object('grid', to_jsonb(g), 'free', v_free));
  return jsonb_build_object('grid', to_jsonb(g), 'wins', v_wins, 'total', v_total, 'bet', v_bet, 'was_free', v_free,
    'free', f.spins, 'free_added', added, 'coins', (select coins from wallets where user_id = me));
end $$;

revoke all on function public._treasure_symbol() from public, anon, authenticated;
revoke all on function public.treasure_state(), public.treasure_spin(bigint) from public, anon;
grant execute on function public.treasure_state(), public.treasure_spin(bigint) to authenticated;
