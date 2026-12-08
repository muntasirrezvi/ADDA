-- Admin "Game income": per game and per day, how many coins users bet, how many they got back and how many
-- stayed with the app (house edge), with a rough taka value. Helps decide whether a paid game provider is worth it.
create or replace function public.admin_game_income(p_days int default 7)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  since timestamptz := date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka' - make_interval(days => greatest(p_days, 1) - 1);
  rate numeric := setting_num('coin_bdt_rate', 0.00004);
begin
  if not is_finance() then raise exception 'admins only'; end if;
  return jsonb_build_object(
    'since', since,
    'rate', rate,
    'rtp_setting', setting_num('game_rtp', 0.95),
    'games', coalesce((
      select jsonb_agg(g order by (g->>'kept')::numeric desc) from (
        select jsonb_build_object('game', game, 'plays', count(*), 'players', count(distinct user_id),
                 'bet', sum(bet), 'paid', sum(payout), 'kept', sum(bet) - sum(payout),
                 'rtp', round(100.0 * sum(payout) / nullif(sum(bet), 0), 1),
                 'win_pct', round(100.0 * count(*) filter (where payout > bet) / count(*), 1)) g
          from game_plays where created_at >= since and bet > 0 group by game) x), '[]'),
    'days', coalesce((
      select jsonb_agg(d order by d->>'day' desc) from (
        select jsonb_build_object('day', (created_at at time zone 'Asia/Dhaka')::date, 'plays', count(*), 'players', count(distinct user_id),
                 'bet', sum(bet), 'paid', sum(payout), 'kept', sum(bet) - sum(payout),
                 'rtp', round(100.0 * sum(payout) / nullif(sum(bet), 0), 1)) d
          from game_plays where created_at >= since and bet > 0 group by (created_at at time zone 'Asia/Dhaka')::date) y), '[]'),
    'top', coalesce((
      select jsonb_agg(t order by (t->>'net')::numeric desc) from (
        select jsonb_build_object('user_id', g.user_id, 'username', p.username, 'public_id', p.public_id, 'plays', count(*),
                 'bet', sum(g.bet), 'net', sum(g.payout) - sum(g.bet)) t
          from game_plays g join profiles p on p.id = g.user_id
         where g.created_at >= since and g.bet > 0
         group by g.user_id, p.username, p.public_id
         order by sum(g.payout) - sum(g.bet) desc limit 10) z), '[]'));
end $$;
revoke all on function public.admin_game_income(int) from public, anon;
grant execute on function public.admin_game_income(int) to authenticated;
