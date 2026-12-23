-- the game screens' side buttons: my own records and who is playing (read only)
create or replace function public.game_my_records(p_game text)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'bet', bet, 'win', payout, 'at', created_at) order by id desc), '[]'::jsonb)
    from (select id, bet, payout, created_at from game_plays
           where user_id = auth.uid() and game = p_game order by created_at desc limit 20) x
$$;
create or replace function public.game_players(p_game text)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('user_id', p.id, 'username', p.username, 'avatar_url', p.avatar_url,
                                               'avatar_preset', p.avatar_preset, 'recent', x.last > now() - interval '2 minutes') order by x.last desc), '[]'::jsonb)
    from (select user_id, max(created_at) as last from game_plays
           where game = p_game and created_at > now() - interval '30 minutes'
           group by user_id order by 2 desc limit 30) x
    join profiles p on p.id = x.user_id
$$;
create index if not exists game_plays_game_time_idx on public.game_plays(game, created_at desc);
revoke all on function public.game_my_records(text), public.game_players(text) from public, anon;
grant execute on function public.game_my_records(text), public.game_players(text) to authenticated;
