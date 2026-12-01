-- Room Rocket: gifts in a room fill the rocket; when it is full it launches and the top givers (and everyone who gave) win coins.
-- Flying banners: big moments anywhere (big gifts, lucky bags, rocket launches) show a banner in every phone with a "Go" button.

insert into public.app_settings(key, value) values
  ('rocket_levels', '[3000000, 10000000, 30000000, 80000000, 200000000]'),
  ('rocket_reward_pct', '0.08'),
  ('banner_gift_min', '3000000')
on conflict (key) do nothing;

-- ===================================================================== flying banners
create table if not exists public.global_banners (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('gift', 'luckybag', 'rocket', 'rocket_soon')),
  room_id bigint references public.rooms(id) on delete cascade,
  user_id uuid references public.profiles(id) on delete set null,
  title text not null,
  body text,
  created_at timestamptz not null default now()
);
create index if not exists global_banners_recent on public.global_banners(created_at desc);
alter table public.global_banners enable row level security;
do $$ begin
  create policy global_banners_read on public.global_banners for select to authenticated using (true);
exception when duplicate_object then null; end $$;
revoke all on public.global_banners from anon, authenticated;
grant select on public.global_banners to authenticated;
do $$ begin
  alter publication supabase_realtime add table public.global_banners;
exception when duplicate_object then null; end $$;

create or replace function public._banner(p_kind text, p_room bigint, p_user uuid, p_title text, p_body text)
returns void language plpgsql security definer set search_path = public as $$
begin
  -- one banner per room per kind every 30 seconds, so nobody floods everyone's screen
  if exists (select 1 from global_banners where kind = p_kind and room_id is not distinct from p_room and created_at > now() - interval '30 seconds') then return; end if;
  insert into global_banners(kind, room_id, user_id, title, body) values (p_kind, p_room, p_user, left(p_title, 80), left(p_body, 120));
end $$;
revoke all on function public._banner(text, bigint, uuid, text, text) from public, anon, authenticated;

-- ===================================================================== room rocket
create table if not exists public.room_rockets (
  room_id bigint primary key references public.rooms(id) on delete cascade,
  day date not null,
  level int not null default 1,
  fuel bigint not null default 0,
  cycle int not null default 1,
  launched int not null default 0,
  updated_at timestamptz not null default now()
);
create table if not exists public.rocket_fuel (
  room_id bigint not null references public.rooms(id) on delete cascade,
  day date not null,
  cycle int not null,
  user_id uuid not null references public.profiles(id) on delete cascade,
  coins bigint not null default 0,
  primary key (room_id, day, cycle, user_id)
);
create table if not exists public.rocket_launches (
  id bigint generated always as identity primary key,
  room_id bigint not null references public.rooms(id) on delete cascade,
  level int not null,
  pool bigint not null,
  winners jsonb not null default '[]',
  created_at timestamptz not null default now()
);
create index if not exists rocket_launches_room on public.rocket_launches(room_id, id desc);
alter table public.room_rockets enable row level security;
alter table public.rocket_fuel enable row level security;
alter table public.rocket_launches enable row level security;
revoke all on public.room_rockets, public.rocket_fuel, public.rocket_launches from anon, authenticated;

create or replace function public._rocket_target(p_level int) returns bigint
language sql stable set search_path = public as $$
  select coalesce((setting_json('rocket_levels', '[3000000]') ->> (least(p_level, jsonb_array_length(setting_json('rocket_levels', '[3000000]'))) - 1))::bigint, 3000000)
$$;

create or replace function public._rocket_launch(p_room bigint)
returns void language plpgsql security definer set search_path = public as $$
declare r room_rockets; pool bigint; top_share numeric[] := array[0.40, 0.25, 0.15]; i int := 0; rest bigint; others int; each_ bigint;
        x record; winners jsonb := '[]'; rname text; maxl int := jsonb_array_length(setting_json('rocket_levels', '[3000000]'));
begin
  select * into r from room_rockets where room_id = p_room for update;
  pool := floor(_rocket_target(r.level) * setting_num('rocket_reward_pct', 0.08));
  -- top 3 givers of this rocket
  for x in select user_id, coins from rocket_fuel where room_id = p_room and day = r.day and cycle = r.cycle order by coins desc limit 3 loop
    i := i + 1;
    perform _wallet_add(x.user_id, floor(pool * top_share[i])::bigint, 0, 'rocket_reward', p_room::text, jsonb_build_object('level', r.level, 'rank', i));
    winners := winners || jsonb_build_object('user_id', x.user_id, 'rank', i, 'coins', floor(pool * top_share[i])::bigint);
    perform _notify(x.user_id, 'Rocket Top ' || i || ' 🚀', 'You won ' || floor(pool * top_share[i])::bigint || ' coins from the room rocket!', jsonb_build_object('room', p_room));
  end loop;
  -- everyone else who fuelled it shares the rest (up to 50 people)
  rest := pool - floor(pool * (top_share[1] + top_share[2] + top_share[3]));
  select count(*) into others from (select 1 from rocket_fuel where room_id = p_room and day = r.day and cycle = r.cycle order by coins desc offset 3 limit 50) z;
  if others > 0 then
    each_ := greatest(1, floor(rest / others));
    for x in select user_id from rocket_fuel where room_id = p_room and day = r.day and cycle = r.cycle order by coins desc offset 3 limit 50 loop
      perform _wallet_add(x.user_id, each_, 0, 'rocket_reward', p_room::text, jsonb_build_object('level', r.level, 'rank', 0));
      winners := winners || jsonb_build_object('user_id', x.user_id, 'rank', 0, 'coins', each_);
    end loop;
  end if;
  insert into rocket_launches(room_id, level, pool, winners) values (p_room, r.level, pool, winners);
  update room_rockets set level = least(level + 1, maxl), fuel = 0, cycle = cycle + 1, launched = launched + 1, updated_at = now() where room_id = p_room;
  select name into rname from rooms where id = p_room;
  insert into room_messages(room_id, user_id, kind, body)
    select p_room, (winners -> 0 ->> 'user_id')::uuid, 'system', '🚀 launched the Lv ' || r.level || ' rocket! ' || pool || ' coins shared with ' || jsonb_array_length(winners) || ' people'
     where jsonb_array_length(winners) > 0;
  perform _banner('rocket', p_room, (winners -> 0 ->> 'user_id')::uuid, '🚀 Rocket Lv ' || r.level || ' launched in ' || coalesce(rname, 'a room'), pool || ' coins shared — join the next one!');
end $$;
revoke all on function public._rocket_launch(bigint) from public, anon, authenticated;

-- every gift in a room is rocket fuel
create or replace function public._rocket_fuel() returns trigger
language plpgsql security definer set search_path = public as $$
declare d date := _game_day(); r room_rockets; tgt bigint; rname text;
begin
  if new.room_id is null or new.sender_id is null or new.total <= 0 then return null; end if;
  insert into room_rockets(room_id, day) values (new.room_id, d) on conflict (room_id) do nothing;
  select * into r from room_rockets where room_id = new.room_id for update;
  if r.day <> d then  -- a new day starts again at level 1
    update room_rockets set day = d, level = 1, fuel = 0, cycle = 1, launched = 0 where room_id = new.room_id returning * into r;
  end if;
  tgt := _rocket_target(r.level);
  update room_rockets set fuel = fuel + new.total, updated_at = now() where room_id = new.room_id returning * into r;
  insert into rocket_fuel(room_id, day, cycle, user_id, coins) values (new.room_id, r.day, r.cycle, new.sender_id, new.total)
    on conflict (room_id, day, cycle, user_id) do update set coins = rocket_fuel.coins + excluded.coins;
  if r.fuel >= tgt then
    perform _rocket_launch(new.room_id);
  elsif r.fuel >= tgt * 0.9 and r.fuel - new.total < tgt * 0.9 then
    select name into rname from rooms where id = new.room_id;
    perform _banner('rocket_soon', new.room_id, new.sender_id, '🚀 The rocket in ' || coalesce(rname, 'a room') || ' is about to launch!', 'Send a gift there to win a share');
  end if;
  -- very big gifts fly across every phone
  if new.total >= setting_num('banner_gift_min', 3000000) then
    perform _banner('gift', new.room_id, new.sender_id,
      coalesce((select username from profiles where id = new.sender_id), 'Someone') || ' sent ' || coalesce((select name from gifts where id = new.gift_id), 'a gift') || ' ×' || new.qty,
      'to ' || coalesce((select username from profiles where id = new.receiver_id), 'someone') || ' in ' || coalesce((select name from rooms where id = new.room_id), 'a room'));
  end if;
  return null;
exception when others then return null;  -- the rocket must never block a gift
end $$;
create or replace trigger rocket_fuel after insert on public.gift_events for each row execute function public._rocket_fuel();

create or replace function public.room_rocket(p_room bigint)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r room_rockets; d date := _game_day();
begin
  select * into r from room_rockets where room_id = p_room;
  if not found or r.day <> d then
    r.level := 1; r.fuel := 0; r.cycle := 1; r.day := d; r.launched := 0;
  end if;
  return jsonb_build_object(
    'level', r.level, 'fuel', r.fuel, 'target', _rocket_target(r.level), 'launched_today', r.launched,
    'pool', floor(_rocket_target(r.level) * setting_num('rocket_reward_pct', 0.08)),
    'levels', setting_json('rocket_levels', '[]'),
    'resets_at', (d + 1)::timestamp at time zone 'Asia/Dhaka',
    'top', coalesce((select jsonb_agg(jsonb_build_object('user_id', f.user_id, 'username', p.username, 'avatar_url', p.avatar_url,
                     'avatar_preset', p.avatar_preset, 'coins', f.coins) order by f.coins desc)
                     from (select * from rocket_fuel where room_id = p_room and day = r.day and cycle = r.cycle order by coins desc limit 10) f
                     join profiles p on p.id = f.user_id), '[]'::jsonb),
    'mine', coalesce((select coins from rocket_fuel where room_id = p_room and day = r.day and cycle = r.cycle and user_id = auth.uid()), 0),
    'last', (select jsonb_build_object('level', l.level, 'pool', l.pool, 'at', l.created_at,
                     'winners', (select coalesce(jsonb_agg(jsonb_build_object('username', p.username, 'rank', (w->>'rank')::int, 'coins', (w->>'coins')::bigint)
                                   order by (w->>'rank')::int = 0, (w->>'rank')::int, (w->>'coins')::bigint desc), '[]'::jsonb)
                                 from jsonb_array_elements(l.winners) w join profiles p on p.id = (w->>'user_id')::uuid))
               from rocket_launches l where l.room_id = p_room order by l.id desc limit 1));
end $$;
grant execute on function public.room_rocket(bigint) to authenticated;

-- ===================================================================== lucky bag: a clear message when coins are short
create or replace function public.event_bag_create(p_room bigint, p_total bigint, p_count int, p_minutes int default 30, p_title text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); w wallets; g room_games; minb bigint := setting_num('event_bag_min', 100000); rname text;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _room_member(p_room, me) then raise exception 'join the room first'; end if;
  if p_count < 1 or p_count > 500 then raise exception 'share it between 1 and 500 people'; end if;
  if p_total < greatest(minb, p_count * 100) then raise exception 'an event needs at least % coins', greatest(minb, p_count * 100); end if;
  if p_minutes not in (10, 30, 60, 180) then raise exception 'pick 10, 30, 60 or 180 minutes'; end if;
  select * into w from wallets where user_id = me for update;
  if w.coins < p_total then
    raise exception 'This Lucky Bag needs % coins but you have %. Recharge or make the bag smaller.', p_total, w.coins;
  end if;
  perform _wallet_add(me, -p_total, 0, 'luckybag_send', p_room::text, jsonb_build_object('event', true));
  insert into room_games(room_id, kind, host_id, players, max_players, stake, status, state, ends_at)
    values (p_room, 'luckybag', me, '{}', p_count, 0, 'playing',
            jsonb_build_object('total', p_total, 'count', p_count, 'left', p_total, 'left_count', p_count, 'event', true,
                               'title', coalesce(nullif(trim(p_title), ''), 'Lucky Bag')),
            now() + make_interval(mins => p_minutes))
    returning * into g;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'started a ' || p_total || ' coins Lucky Bag event 🧧 everyone who joins can grab!');
  select name into rname from rooms where id = p_room;
  perform _banner('luckybag', p_room, me, '🧧 ' || coalesce((select username from profiles where id = me), 'Someone') || ' started a Lucky Bag', p_total || ' coins in ' || coalesce(rname, 'a room') || ' — tap Go to grab!');
  return to_jsonb(g);
end $$;
