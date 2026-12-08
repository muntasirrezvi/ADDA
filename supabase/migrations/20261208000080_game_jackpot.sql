-- Ranking Jackpot (like Yari): a small part of every game bet fills today's pool (Dhaka day).
-- Only VIP level >= min_vip players are ranked; the top 15 by coins played share the pool.
-- After the day ends the winners open "Yesterday" and collect their share (no scheduler needed).
insert into app_settings(key, value) values ('game_jackpot', '{
  "pct": 0.005, "min_vip": 3, "top": 15,
  "shares": [0.25, 0.15, 0.10, 0.08, 0.07, 0.06, 0.05, 0.04, 0.04, 0.03, 0.03, 0.03, 0.03, 0.02, 0.02]
}'::jsonb) on conflict (key) do nothing;

create index if not exists game_plays_created_idx on public.game_plays(created_at);

create table if not exists public.game_jackpot_claims (
  day date not null,
  user_id uuid not null references public.profiles(id) on delete cascade,
  rank int not null,
  coins bigint not null,
  created_at timestamptz not null default now(),
  primary key (day, user_id)
);
alter table public.game_jackpot_claims enable row level security;

-- pool and ranking of one Dhaka day
create or replace function public._game_jackpot_day(p_day date)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  cfg jsonb := setting_json('game_jackpot', '{}');
  d0 timestamptz := p_day::timestamp at time zone 'Asia/Dhaka';
  pool bigint;
  ranks jsonb;
begin
  select floor(coalesce(sum(bet), 0) * coalesce((cfg->>'pct')::numeric, 0.005))::bigint into pool
    from game_plays where created_at >= d0 and created_at < d0 + interval '1 day' and bet > 0;
  select coalesce(jsonb_agg(jsonb_build_object('rank', rn, 'user_id', user_id, 'played', played, 'username', username,
           'avatar_url', avatar_url, 'avatar_preset', avatar_preset,
           'prize', floor(pool * coalesce((cfg->'shares'->>(rn - 1)::int)::numeric, 0))::bigint) order by rn), '[]')
    into ranks
    from (select g.user_id, sum(g.bet)::bigint played, p.username, p.avatar_url, p.avatar_preset,
                 row_number() over (order by sum(g.bet) desc) rn
            from game_plays g join profiles p on p.id = g.user_id
           where g.created_at >= d0 and g.created_at < d0 + interval '1 day' and g.bet > 0
             and p.vip_until > now() and coalesce(p.vip_level, 1) >= coalesce((cfg->>'min_vip')::int, 3)
           group by g.user_id, p.username, p.avatar_url, p.avatar_preset
           order by played desc limit coalesce((cfg->>'top')::int, 15)) z;
  return jsonb_build_object('pool', pool, 'ranks', ranks);
end $$;
revoke all on function public._game_jackpot_day(date) from public, anon, authenticated;

create or replace function public.game_jackpot(p_yesterday boolean default false)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  cfg jsonb := setting_json('game_jackpot', '{}');
  today date := (now() at time zone 'Asia/Dhaka')::date;
  d date := case when p_yesterday then today - 1 else today end;
  res jsonb;
  myvip int;
begin
  if me is null then raise exception 'Sign in first'; end if;
  res := _game_jackpot_day(d);
  select case when vip_until > now() then coalesce(vip_level, 1) else 0 end into myvip from profiles where id = me;
  return res || jsonb_build_object(
    'day', d,
    'ends_in', extract(epoch from ((today + 1)::timestamp at time zone 'Asia/Dhaka' - now()))::int,
    'min_vip', coalesce((cfg->>'min_vip')::int, 3),
    'my_vip', coalesce(myvip, 0),
    'claimed', exists(select 1 from game_jackpot_claims where day = d and user_id = me));
end $$;
revoke all on function public.game_jackpot(boolean) from public, anon;
grant execute on function public.game_jackpot(boolean) to authenticated;

create or replace function public.game_jackpot_claim()
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  d date := (now() at time zone 'Asia/Dhaka')::date - 1;
  res jsonb; mine jsonb;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  perform pg_advisory_xact_lock(hashtext('gjack:' || d::text));
  res := _game_jackpot_day(d);
  select r into mine from jsonb_array_elements(res->'ranks') r where (r->>'user_id')::uuid = me;
  if mine is null or coalesce((mine->>'prize')::bigint, 0) <= 0 then raise exception 'You are not in yesterday''s top list'; end if;
  insert into game_jackpot_claims(day, user_id, rank, coins) values (d, me, (mine->>'rank')::int, (mine->>'prize')::bigint) on conflict do nothing;
  if not found then raise exception 'Already collected'; end if;
  perform _wallet_add(me, (mine->>'prize')::bigint, 0, 'game_jackpot', d::text, jsonb_build_object('rank', (mine->>'rank')::int));
  return jsonb_build_object('coins', (mine->>'prize')::bigint, 'rank', (mine->>'rank')::int);
end $$;
revoke all on function public.game_jackpot_claim() from public, anon;
grant execute on function public.game_jackpot_claim() to authenticated;

-- a Ranking Jackpot card in the home event carousel (second, after the Recharge Event)
update app_settings set value = (
    select jsonb_agg(e order by o) from (
      select e, case when e->>'action' = 'recharge' then 0 else o + 1 end o from jsonb_array_elements(value) with ordinality x(e, o)
      union all select jsonb_build_object('title', 'Ranking Jackpot', 'sub', 'VIP players: top 15 of the day share the jackpot', 'action', 'jackpot', 'colors', jsonb_build_array('#8A1A3A', '#3A0F6A')), 1
    ) z)
 where key = 'event_banners' and jsonb_typeof(value) = 'array' and not value @> '[{"action": "jackpot"}]';
