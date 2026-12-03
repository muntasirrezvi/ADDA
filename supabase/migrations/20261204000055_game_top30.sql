-- Top 30 winners of one game (today or this week), for everyone, wherever they played (room or Games tab).
create or replace function public.game_top30(p_game text, p_period text default 'today')
returns jsonb language sql stable security definer set search_path = public as $$
  with since as (
    select case when p_period = 'week'
                then date_trunc('week', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka'
                else (now() at time zone 'Asia/Dhaka')::date::timestamp at time zone 'Asia/Dhaka' end as t
  ), totals as (
    select user_id, sum(coins)::bigint as won, max(coins)::bigint as best, count(*)::int as wins
      from transactions, since
     where kind = 'game_win' and ref = p_game and created_at >= since.t
     group by user_id
  ), ranked as (
    select user_id, won, best, wins, row_number() over (order by won desc, best desc, user_id) as rank from totals
  )
  select jsonb_build_object(
    'top', coalesce((select jsonb_agg(jsonb_build_object('rank', r.rank, 'user_id', r.user_id, 'username', p.username, 'avatar_url', p.avatar_url,
                                                         'avatar_preset', p.avatar_preset, 'won', r.won, 'best', r.best, 'wins', r.wins) order by r.rank)
                       from ranked r join profiles p on p.id = r.user_id where r.rank <= 30), '[]'::jsonb),
    'me', (select jsonb_build_object('rank', r.rank, 'won', r.won) from ranked r where r.user_id = auth.uid()))
$$;
revoke all on function public.game_top30(text, text) from public, anon;
grant execute on function public.game_top30(text, text) to authenticated;
create index if not exists transactions_game_win on public.transactions(ref, created_at) where kind = 'game_win';
