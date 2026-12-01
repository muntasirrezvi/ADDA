-- Room Support: each week a room climbs levels by gift income + unique visitors.
-- After the week ends, the owner and the room's partners (room admins) claim coin rewards for the level reached.

insert into public.app_settings(key, value) values
  ('room_support_levels', '[{"coins":1000000,"users":10,"owner":20000,"partner":5000},
                            {"coins":5000000,"users":20,"owner":100000,"partner":25000},
                            {"coins":20000000,"users":40,"owner":400000,"partner":100000},
                            {"coins":60000000,"users":80,"owner":1200000,"partner":300000},
                            {"coins":150000000,"users":150,"owner":3000000,"partner":750000}]'),
  ('room_support_partner_max', '4')
on conflict (key) do nothing;

create table if not exists public.room_support_week (
  room_id bigint not null references public.rooms(id) on delete cascade,
  week date not null,
  coins bigint not null default 0,
  users int not null default 0,
  primary key (room_id, week)
);
create table if not exists public.room_support_visitors (
  room_id bigint not null references public.rooms(id) on delete cascade,
  week date not null,
  user_id uuid not null references public.profiles(id) on delete cascade,
  primary key (room_id, week, user_id)
);
create table if not exists public.room_support_claims (
  room_id bigint not null references public.rooms(id) on delete cascade,
  week date not null,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null check (role in ('owner', 'partner')),
  level int not null,
  coins bigint not null,
  created_at timestamptz not null default now(),
  primary key (room_id, week, user_id)
);
alter table public.room_support_week enable row level security;
alter table public.room_support_visitors enable row level security;
alter table public.room_support_claims enable row level security;
revoke all on public.room_support_week, public.room_support_visitors, public.room_support_claims from anon, authenticated;

create or replace function public._support_week() returns date language sql stable as $$
  select date_trunc('week', now() at time zone 'Asia/Dhaka')::date
$$;

create or replace function public._support_visit(p_room bigint, p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare w date := _support_week(); n int;
begin
  if p_room is null or p_user is null then return; end if;
  insert into room_support_visitors(room_id, week, user_id) values (p_room, w, p_user) on conflict do nothing;
  get diagnostics n = row_count;
  if n > 0 then
    insert into room_support_week(room_id, week, users) values (p_room, w, 1)
      on conflict (room_id, week) do update set users = room_support_week.users + 1;
  end if;
end $$;
revoke all on function public._support_visit(bigint, uuid) from public, anon, authenticated;

create or replace function public._support_gift() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.room_id is null or new.total <= 0 then return null; end if;
  insert into room_support_week(room_id, week, coins) values (new.room_id, _support_week(), new.total)
    on conflict (room_id, week) do update set coins = room_support_week.coins + excluded.coins;
  perform _support_visit(new.room_id, new.sender_id);
  return null;
exception when others then return null;  -- never block a gift
end $$;
create or replace trigger support_gift after insert on public.gift_events for each row execute function public._support_gift();

create or replace function public._support_join() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'system' and new.body = 'joined the room' then
    perform _support_visit(new.room_id, new.user_id);
  end if;
  return null;
exception when others then return null;
end $$;
create or replace trigger support_join after insert on public.room_messages for each row execute function public._support_join();

-- highest level both targets reach (0 = none)
create or replace function public._support_level(p_coins bigint, p_users int) returns int
language sql stable set search_path = public as $$
  select coalesce(max(i::int), 0)
    from jsonb_array_elements(setting_json('room_support_levels', '[]')) with ordinality as l(v, i)
   where p_coins >= (v->>'coins')::bigint and p_users >= (v->>'users')::int
$$;

create or replace function public._support_role(p_room bigint, p_user uuid) returns text
language sql stable security definer set search_path = public as $$
  select case
    when exists (select 1 from rooms where id = p_room and owner_id = p_user) then 'owner'
    when exists (select 1 from room_members where room_id = p_room and user_id = p_user and role = 'admin') then 'partner'
  end
$$;

create or replace function public.room_support(p_room bigint)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); w date := _support_week(); cur room_support_week; prev room_support_week;
        lv int; plv int; levels jsonb := setting_json('room_support_levels', '[]'); role_ text := _support_role(p_room, auth.uid());
begin
  select * into cur from room_support_week where room_id = p_room and week = w;
  select * into prev from room_support_week where room_id = p_room and week = w - 7;
  lv := _support_level(coalesce(cur.coins, 0), coalesce(cur.users, 0));
  plv := _support_level(coalesce(prev.coins, 0), coalesce(prev.users, 0));
  return jsonb_build_object(
    'levels', levels,
    'coins', coalesce(cur.coins, 0), 'users', coalesce(cur.users, 0), 'level', lv,
    'ends_at', (w + 7)::timestamp at time zone 'Asia/Dhaka',
    'last', jsonb_build_object('coins', coalesce(prev.coins, 0), 'users', coalesce(prev.users, 0), 'level', plv,
              'owner', case when plv > 0 then (levels -> (plv - 1) ->> 'owner')::bigint else 0 end,
              'partner', case when plv > 0 then (levels -> (plv - 1) ->> 'partner')::bigint else 0 end),
    'role', role_,
    'claimed', exists (select 1 from room_support_claims where room_id = p_room and week = w - 7 and user_id = me),
    'partners', coalesce((select jsonb_agg(jsonb_build_object('user_id', p.id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset))
                            from room_members m join profiles p on p.id = m.user_id
                           where m.room_id = p_room and m.role = 'admin' and m.user_id <> (select owner_id from rooms where id = p_room)), '[]'::jsonb));
end $$;
grant execute on function public.room_support(bigint) to authenticated;

create or replace function public.room_support_claim(p_room bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); wk date := _support_week() - 7; prev room_support_week; lv int; role_ text; amt bigint; taken int;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  role_ := _support_role(p_room, me);
  if role_ is null then raise exception 'Only the room owner and room admins can claim Room Support'; end if;
  perform pg_advisory_xact_lock(hashtext('support' || p_room || wk));
  if exists (select 1 from room_support_claims where room_id = p_room and week = wk and user_id = me) then
    raise exception 'You already claimed last week''s reward';
  end if;
  select * into prev from room_support_week where room_id = p_room and week = wk;
  lv := _support_level(coalesce(prev.coins, 0), coalesce(prev.users, 0));
  if lv = 0 then raise exception 'Last week this room did not reach Level 1'; end if;
  if role_ = 'partner' then
    select count(*) into taken from room_support_claims where room_id = p_room and week = wk and role = 'partner';
    if taken >= setting_num('room_support_partner_max', 4) then raise exception 'All partner rewards for last week are already claimed'; end if;
  end if;
  amt := (setting_json('room_support_levels', '[]') -> (lv - 1) ->> role_)::bigint;
  insert into room_support_claims(room_id, week, user_id, role, level, coins) values (p_room, wk, me, role_, lv, amt);
  perform _wallet_add(me, amt, 0, 'room_support', p_room::text, jsonb_build_object('week', wk, 'level', lv, 'role', role_));
  return jsonb_build_object('coins', amt, 'level', lv, 'role', role_);
end $$;
grant execute on function public.room_support_claim(bigint) to authenticated;
revoke execute on function public.room_support(bigint), public.room_support_claim(bigint) from public, anon;
