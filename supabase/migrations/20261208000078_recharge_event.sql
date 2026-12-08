-- Recharge Event (like Yari): Daily Jackpot chests by how many coins you bought today (Dhaka day),
-- a weekly recharge ranking (Saturday to Friday) and a countdown. Bonus coins are free coins (not withdrawable).
insert into app_settings(key, value) values ('recharge_event', '{
  "daily": [
    {"need": 3000000,  "coins": 150000},
    {"need": 15000000, "coins": 900000,  "item": ["frame_fire", 3]},
    {"need": 30000000, "coins": 2000000, "item": ["ent_gold", 3]}
  ],
  "weekly_note": ""
}'::jsonb) on conflict (key) do nothing;

create table if not exists public.recharge_claims (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  tier int not null,
  coins bigint not null default 0,
  created_at timestamptz not null default now(),
  primary key (user_id, day, tier)
);
alter table public.recharge_claims enable row level security;

create or replace function public._bought_coins(p_user uuid, p_from timestamptz, p_to timestamptz)
returns bigint language sql stable security definer set search_path = public as $$
  select coalesce(sum(coins), 0)::bigint from transactions
   where user_id = p_user and kind in ('topup', 'agent_buy') and coins > 0 and created_at >= p_from and created_at < p_to
$$;
revoke all on function public._bought_coins(uuid, timestamptz, timestamptz) from public, anon, authenticated;

create or replace function public.recharge_event()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  cfg jsonb := setting_json('recharge_event', '{}');
  today date := (now() at time zone 'Asia/Dhaka')::date;
  d0 timestamptz := today::timestamp at time zone 'Asia/Dhaka';
  w0 timestamptz := (today - ((extract(dow from today)::int + 1) % 7))::timestamp at time zone 'Asia/Dhaka'; -- Saturday
  mine bigint;
  tiers jsonb := '[]';
  t jsonb; i int := 0;
  week jsonb;
  my_week bigint;
begin
  if me is null then raise exception 'Sign in first'; end if;
  mine := _bought_coins(me, d0, d0 + interval '1 day');
  for t in select * from jsonb_array_elements(coalesce(cfg->'daily', '[]')) loop
    tiers := tiers || (t || jsonb_build_object('tier', i,
      'claimed', exists(select 1 from recharge_claims where user_id = me and day = today and tier = i)));
    i := i + 1;
  end loop;
  select coalesce(jsonb_agg(jsonb_build_object('user_id', x.user_id, 'coins', x.c, 'username', p.username,
           'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset) order by x.c desc), '[]')
    into week
    from (select user_id, sum(coins)::bigint c from transactions
           where kind in ('topup', 'agent_buy') and coins > 0 and created_at >= w0
           group by user_id order by 2 desc limit 20) x
    join profiles p on p.id = x.user_id;
  my_week := _bought_coins(me, w0, now() + interval '1 second');
  return jsonb_build_object(
    'today', mine,
    'tiers', tiers,
    'ends_in', extract(epoch from (d0 + interval '1 day' - now()))::int,
    'week_ends_in', extract(epoch from (w0 + interval '7 days' - now()))::int,
    'week', week,
    'my_week', my_week,
    'weekly_note', coalesce(cfg->>'weekly_note', ''));
end $$;
revoke all on function public.recharge_event() from public, anon;
grant execute on function public.recharge_event() to authenticated;

create or replace function public.recharge_claim(p_tier int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  today date := (now() at time zone 'Asia/Dhaka')::date;
  d0 timestamptz := today::timestamp at time zone 'Asia/Dhaka';
  t jsonb := setting_json('recharge_event', '{}') -> 'daily' -> p_tier;
  coins bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if t is null then raise exception 'Unknown chest'; end if;
  perform pg_advisory_xact_lock(hashtext('recharge:' || me::text));
  if _bought_coins(me, d0, d0 + interval '1 day') < (t->>'need')::bigint then raise exception 'Recharge more today to open this chest'; end if;
  coins := coalesce((t->>'coins')::bigint, 0);
  insert into recharge_claims(user_id, day, tier, coins) values (me, today, p_tier, coins) on conflict do nothing;
  if not found then raise exception 'Already opened today'; end if;
  if coins > 0 then
    perform _wallet_add(me, coins, 0, 'recharge_bonus', today::text || ':' || p_tier, jsonb_build_object('tier', p_tier));
  end if;
  if t ? 'item' then perform _give_item(me, t->'item'->>0, (t->'item'->>1)::int); end if;
  return jsonb_build_object('coins', coins, 'item', t->'item');
end $$;
revoke all on function public.recharge_claim(int) from public, anon;
grant execute on function public.recharge_claim(int) to authenticated;

-- put the Recharge Event first in the home event carousel
update app_settings set value = jsonb_build_array(jsonb_build_object(
    'title', 'Recharge Event', 'sub', 'Recharge today and open 3 jackpot chests', 'action', 'recharge', 'colors', jsonb_build_array('#B8860B', '#7A1F1F')))
  || value
 where key = 'event_banners' and jsonb_typeof(value) = 'array' and not value @> '[{"action": "recharge"}]';
