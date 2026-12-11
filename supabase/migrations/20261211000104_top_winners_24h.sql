-- The winners line in every game: the biggest wins of the last 24 hours (not only since midnight),
-- so it is never empty early in the day.
create or replace function public.game_top_winners(p_game text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('user_id', x.user_id, 'username', p.username, 'avatar_url', p.avatar_url,
                                               'avatar_preset', p.avatar_preset, 'win', x.win) order by x.win desc), '[]'::jsonb)
    from (select user_id, max(coins) win from transactions
           where kind = 'game_win' and ref = p_game and created_at >= now() - interval '24 hours'
           group by user_id order by max(coins) desc limit 3) x
    join profiles p on p.id = x.user_id
$$;
