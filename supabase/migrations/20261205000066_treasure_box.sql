-- Treasure Box, like Viya: every gift sent in a room fills the room's box for the day (Bangladesh time).
-- Five levels; each opens the moment the room reaches its target:
--   * the room's biggest gifter of the day gets half the level's coins (and a frame or vehicle on levels 3–5)
--   * the other half is shared by up to 8 lucky people who are in the room right then
-- The coins of a level are 3% of the gifts it took to fill it, so the box can never pay out more than was spent.

insert into public.app_settings(key, value) values
  ('treasure_levels', '[
    {"lv": 1, "need": 300000,   "item": null},
    {"lv": 2, "need": 1000000,  "item": null},
    {"lv": 3, "need": 3000000,  "item": "frame_angel"},
    {"lv": 4, "need": 8000000,  "item": "ent_silver"},
    {"lv": 5, "need": 20000000, "item": "ent_heli"}
  ]'),
  ('treasure_pct', '0.03'),
  ('treasure_item_days', '3'),
  ('treasure_lucky_people', '8')
on conflict (key) do nothing;

create table if not exists public.room_treasure (
  room_id bigint not null references public.rooms(id) on delete cascade,
  day date not null,
  progress bigint not null default 0,
  opened int not null default 0,
  updated_at timestamptz not null default now(),
  primary key (room_id, day)
);
create table if not exists public.room_treasure_contrib (
  room_id bigint not null references public.rooms(id) on delete cascade,
  day date not null,
  user_id uuid not null references public.profiles(id) on delete cascade,
  coins bigint not null default 0,
  primary key (room_id, day, user_id)
);
create table if not exists public.room_treasure_opens (
  id bigserial primary key,
  room_id bigint not null references public.rooms(id) on delete cascade,
  day date not null,
  level int not null,
  top_user uuid references public.profiles(id) on delete set null,
  top_coins bigint not null default 0,
  item text,
  lucky jsonb not null default '[]',
  created_at timestamptz not null default now(),
  unique (room_id, day, level)
);
create index if not exists room_treasure_contrib_top on public.room_treasure_contrib(room_id, day, coins desc);
alter table public.room_treasure enable row level security;
alter table public.room_treasure_contrib enable row level security;
alter table public.room_treasure_opens enable row level security;
revoke all on public.room_treasure, public.room_treasure_contrib, public.room_treasure_opens from anon, authenticated;

-- gives a store item for some days (adds to what they have) and puts it on if they wear nothing of that kind
create or replace function public._give_item(p_user uuid, p_item text, p_days int)
returns timestamptz language plpgsql security definer set search_path = public as $$
declare k text; until timestamptz; t profiles;
begin
  select kind into k from store_items where id = p_item;
  if k is null then return null; end if;
  insert into user_items(user_id, item_id, expires_at) values (p_user, p_item, now() + make_interval(days => p_days))
  on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now()) + make_interval(days => p_days)
  returning expires_at into until;
  select * into t from profiles where id = p_user;
  if not coalesce(case k when 'frame' then t.frame_until > now() when 'crown' then t.crown_until > now() when 'entrance' then t.entrance_until > now() end, false)
     or (case k when 'frame' then t.frame_id when 'crown' then t.crown_id when 'entrance' then t.entrance_id end) = p_item then
    perform _store_wear(p_user, k, p_item, until);
  end if;
  return until;
end $$;

-- opens one level: pays the top gifter and the lucky people in the room
create or replace function public._treasure_open(p_room bigint, p_day date, p_level jsonb, p_prev bigint)
returns void language plpgsql security definer set search_path = public as $$
declare
  lv int := (p_level->>'lv')::int; need bigint := (p_level->>'need')::bigint; item text := p_level->>'item';
  pool bigint; top uuid; top_name text; half bigint; lucky uuid[]; each bigint; u uuid; names text; days int := setting_num('treasure_item_days', 3)::int;
begin
  pool := floor((need - p_prev) * setting_num('treasure_pct', 0.03));
  select user_id into top from room_treasure_contrib where room_id = p_room and day = p_day order by coins desc, user_id limit 1;
  select array_agg(user_id) into lucky from (
    select p.user_id from room_presence p
     where p.room_id = p_room and p.left_at is null and p.last_ping > now() - interval '3 minutes'
       and p.user_id is distinct from top and active_user(p.user_id)
     order by random() limit setting_num('treasure_lucky_people', 8)::int) x;
  half := case when coalesce(array_length(lucky, 1), 0) = 0 then pool else pool / 2 end;
  if top is not null and half > 0 then
    perform _wallet_add(top, half, 0, 'treasure', 'room', jsonb_build_object('room', p_room, 'level', lv, 'top', true));
  end if;
  if top is not null and item is not null then perform _give_item(top, item, days); end if;
  if coalesce(array_length(lucky, 1), 0) > 0 then
    each := (pool - half) / array_length(lucky, 1);
    if each > 0 then
      foreach u in array lucky loop
        perform _wallet_add(u, each, 0, 'treasure', 'room', jsonb_build_object('room', p_room, 'level', lv));
      end loop;
    end if;
  end if;
  insert into room_treasure_opens(room_id, day, level, top_user, top_coins, item, lucky)
  values (p_room, p_day, lv, top, half, item,
          coalesce((select jsonb_agg(jsonb_build_object('user_id', l, 'coins', each)) from unnest(lucky) l), '[]'::jsonb))
  on conflict do nothing;
  select username into top_name from profiles where id = top;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, top, 'system',
    left(format('opened Treasure Box Lv%s 🎁 +%s coins%s%s', lv, half,
                case when item is not null then ' and ' || coalesce((select name from store_items where id = item), 'a prize') || ' for ' || days || ' days' else '' end,
                case when coalesce(array_length(lucky, 1), 0) > 0 then format(' · %s lucky people got %s coins each', array_length(lucky, 1), each) else '' end), 300));
end $$;

-- every gift in a room fills its box
create or replace function public._treasure_gift() returns trigger
language plpgsql security definer set search_path = public as $$
declare d date := _game_day(); t room_treasure; prev bigint; x jsonb;
begin
  if new.room_id is null or new.total <= 0 then return new; end if;
  insert into room_treasure_contrib(room_id, day, user_id, coins) values (new.room_id, d, new.sender_id, new.total)
  on conflict (room_id, day, user_id) do update set coins = room_treasure_contrib.coins + excluded.coins;
  insert into room_treasure(room_id, day, progress) values (new.room_id, d, new.total)
  on conflict (room_id, day) do update set progress = room_treasure.progress + excluded.progress, updated_at = now()
  returning * into t;
  for x in select value from jsonb_array_elements(coalesce(setting('treasure_levels'), '[]'::jsonb)) order by (value->>'lv')::int loop
    if (x->>'lv')::int > t.opened and t.progress >= (x->>'need')::bigint then
      prev := coalesce((select (y->>'need')::bigint from jsonb_array_elements(setting('treasure_levels')) y where (y->>'lv')::int = (x->>'lv')::int - 1), 0);
      update room_treasure set opened = (x->>'lv')::int where room_id = new.room_id and day = d and opened < (x->>'lv')::int;
      if found then perform _treasure_open(new.room_id, d, x, prev); end if;
    end if;
  end loop;
  return new;
end $$;
create or replace trigger treasure_gift after insert on public.gift_events for each row execute function public._treasure_gift();

create or replace function public.room_treasure_state(p_room bigint)
returns jsonb language sql stable security definer set search_path = public as $$
  with d as (select _game_day() as day)
  select jsonb_build_object(
    'progress', coalesce((select progress from room_treasure t, d where t.room_id = p_room and t.day = d.day), 0),
    'opened', coalesce((select opened from room_treasure t, d where t.room_id = p_room and t.day = d.day), 0),
    'pct', setting_num('treasure_pct', 0.03),
    'item_days', setting_num('treasure_item_days', 3),
    'levels', (select coalesce(jsonb_agg(l || jsonb_build_object('item_name', (select name from store_items where id = l->>'item'),
                                                              'item_kind', (select kind from store_items where id = l->>'item'))
                                          order by (l->>'lv')::int), '[]'::jsonb)
                 from jsonb_array_elements(coalesce(setting('treasure_levels'), '[]'::jsonb)) l),
    'mine', coalesce((select coins from room_treasure_contrib c, d where c.room_id = p_room and c.day = d.day and c.user_id = auth.uid()), 0),
    'top', coalesce((select jsonb_agg(jsonb_build_object('user_id', c.user_id, 'coins', c.coins, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset) order by c.coins desc)
               from (select c.* from room_treasure_contrib c, d where c.room_id = p_room and c.day = d.day order by c.coins desc limit 5) c
               join profiles p on p.id = c.user_id), '[]'::jsonb),
    'opens', coalesce((select jsonb_agg(jsonb_build_object('level', o.level, 'top_user', o.top_user, 'top_name', p.username, 'top_coins', o.top_coins, 'item', o.item,
                                                           'lucky', o.lucky, 'me_lucky', o.lucky @> jsonb_build_array(jsonb_build_object('user_id', auth.uid())),
                                                           'created_at', o.created_at) order by o.level)
               from room_treasure_opens o left join profiles p on p.id = o.top_user, d where o.room_id = p_room and o.day = d.day), '[]'::jsonb))
$$;
revoke all on function public._give_item(uuid, text, int), public._treasure_open(bigint, date, jsonb, bigint), public._treasure_gift() from public, anon, authenticated;
revoke all on function public.room_treasure_state(bigint) from public, anon;
grant execute on function public.room_treasure_state(bigint) to authenticated;
