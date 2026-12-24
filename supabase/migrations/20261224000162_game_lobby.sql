-- Games lobby: who is really playing now, what is played most, and the latest big wins.
-- Everything comes from real plays; nothing is made up.
create or replace function public.game_lobby()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Sign in first'; end if;
  return jsonb_build_object(
    'playing', (select coalesce(jsonb_object_agg(game, n), '{}') from (
        select game, count(distinct user_id) n from game_plays where created_at > now() - interval '10 minutes' group by game) a),
    'popular', (select coalesce(jsonb_object_agg(game, n), '{}') from (
        select game, count(*) n from game_plays where created_at > now() - interval '7 days' group by game) b),
    'wins', (select coalesce(jsonb_agg(jsonb_build_object('name', username, 'game', game, 'coins', payout) order by created_at desc), '[]') from (
        select p.username, g.game, g.payout, g.created_at from game_plays g join profiles p on p.id = g.user_id
         where g.created_at > now() - interval '24 hours' and g.payout > g.bet and g.payout >= 100000
         order by g.created_at desc limit 8) w));
end $$;
revoke all on function public.game_lobby() from public, anon;
grant execute on function public.game_lobby() to authenticated;
