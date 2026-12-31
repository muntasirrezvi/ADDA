-- Room Support v2: 15 weekly levels, both targets (visitors and room coins) needed.
-- A week is Sunday 00:00 to Saturday 23:59 (Bangladesh time); Sunday is closing day. On Sunday the owner
-- chooses partners from everyone who visited the room in those 7 days. Nothing is paid automatically:
-- the team checks in the console and the Super Admin sends the rewards.
update public.app_settings set value =
 '[{"users":20,"coins":13500000,"owner":1270000,"partner":340000,"n":1},
   {"users":50,"coins":27000000,"owner":2740000,"partner":500000,"n":2},
   {"users":75,"coins":57000000,"owner":6590000,"partner":820000,"n":3},
   {"users":100,"coins":87000000,"owner":10130000,"partner":1270000,"n":3},
   {"users":150,"coins":150000000,"owner":18050000,"partner":1750000,"n":4},
   {"users":200,"coins":225000000,"owner":27210000,"partner":2710000,"n":4},
   {"users":300,"coins":315000000,"owner":38930000,"partner":3280000,"n":5},
   {"users":350,"coins":447000000,"owner":56300000,"partner":4050000,"n":5},
   {"users":400,"coins":597000000,"owner":76620000,"partner":4570000,"n":6},
   {"users":450,"coins":700000000,"owner":90150000,"partner":5750000,"n":6},
   {"users":500,"coins":800000000,"owner":104330000,"partner":6070000,"n":6},
   {"users":550,"coins":900000000,"owner":118850000,"partner":6260000,"n":7},
   {"users":600,"coins":1000000000,"owner":133700000,"partner":6300000,"n":7},
   {"users":650,"coins":1100000000,"owner":148900000,"partner":6200000,"n":8},
   {"users":700,"coins":1200000000,"owner":164440000,"partner":5960000,"n":8}]'
 where key = 'room_support_levels';
delete from public.app_settings where key = 'room_support_partner_max';

alter table public.room_support_week add column if not exists level int;
alter table public.room_support_week add column if not exists settled_at timestamptz;
alter table public.room_support_week add column if not exists paid_by uuid;
alter table public.room_support_week add column if not exists reject_reason text;

create or replace function public._support_week_of(p timestamptz) returns date language sql immutable as $$
  select (date_trunc('week', (p at time zone 'Asia/Dhaka') + interval '1 day') - interval '1 day')::date
$$;
create or replace function public._support_week() returns date language sql stable as $$
  select public._support_week_of(now())
$$;
-- weeks used to start on Monday; move them to the Sunday before
update public.room_support_week set week = week - 1 where extract(isodow from week) = 1;
update public.room_support_visitors set week = week - 1 where extract(isodow from week) = 1;
-- weeks that ended before this change used the old rules; nothing is paid for them again
update public.room_support_week set settled_at = now() where week < public._support_week() and settled_at is null;

create table if not exists public.room_support_partners (
  room_id bigint not null references public.rooms(id) on delete cascade,
  week date not null,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (room_id, week, user_id)
);
alter table public.room_support_partners enable row level security;
revoke all on public.room_support_partners from anon, authenticated;

-- the owner is not a visitor of their own room
create or replace function public._support_visit(p_room bigint, p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare w date := _support_week(); n int;
begin
  if p_room is null or p_user is null then return; end if;
  if exists (select 1 from rooms where id = p_room and owner_id = p_user) then return; end if;
  insert into room_support_visitors(room_id, week, user_id) values (p_room, w, p_user) on conflict do nothing;
  get diagnostics n = row_count;
  if n > 0 then
    insert into room_support_week(room_id, week, users) values (p_room, w, 1)
      on conflict (room_id, week) do update set users = room_support_week.users + 1;
  end if;
end $$;
revoke all on function public._support_visit(bigint, uuid) from public, anon, authenticated;

-- room coins are gifts only. Lucky gifts give most coins back to the sender, so they do not count.
create or replace function public._support_gift() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.room_id is null or new.total <= 0 then return null; end if;
  if not exists (select 1 from gifts where id = new.gift_id and category = 'lucky') then
    insert into room_support_week(room_id, week, coins) values (new.room_id, _support_week(), new.total)
      on conflict (room_id, week) do update set coins = room_support_week.coins + excluded.coins;
  end if;
  perform _support_visit(new.room_id, new.sender_id);
  return null;
exception when others then return null;  -- never block a gift
end $$;

-- this week's numbers again, under the new rule
update public.room_support_week w set coins = coalesce((select sum(e.total) from public.gift_events e join public.gifts g on g.id = e.gift_id
   where e.room_id = w.room_id and g.category <> 'lucky' and public._support_week_of(e.created_at) = w.week), 0)
 where w.week = public._support_week();

create or replace function public._support_pick(p_room bigint, p_owner uuid, p_users uuid[], p_now timestamptz)
returns void language plpgsql security definer set search_path = public as $$
declare wk date := _support_week_of(p_now) - 7; row_ room_support_week; lv int; n int; u uuid;
        cnt int := coalesce(array_length(p_users, 1), 0);
begin
  if p_owner is null or not active_user(p_owner) then raise exception 'account restricted'; end if;
  if not exists (select 1 from rooms where id = p_room and owner_id = p_owner) then
    raise exception 'Only the room owner can choose partners';
  end if;
  select * into row_ from room_support_week where room_id = p_room and week = wk for update;
  lv := _support_level(coalesce(row_.coins, 0), coalesce(row_.users, 0));
  if lv = 0 or row_.settled_at is not null then raise exception 'There is no reward to share for last week'; end if;
  if exists (select 1 from room_support_partners where room_id = p_room and week = wk) then
    raise exception 'Partners are already chosen for last week';
  end if;
  n := (setting_json('room_support_levels', '[]') -> (lv - 1) ->> 'n')::int;
  if cnt < 1 or cnt > n then raise exception 'Choose 1 to % partners', n; end if;
  if (select count(distinct x) from unnest(p_users) x) <> cnt then raise exception 'Choose different people'; end if;
  foreach u in array p_users loop
    if u = p_owner then raise exception 'You cannot choose yourself'; end if;
    if not exists (select 1 from room_support_visitors where room_id = p_room and week = wk and user_id = u)
       or exists (select 1 from room_members where room_id = p_room and user_id = u and role = 'banned')
       or not active_user(u) then
      raise exception 'Only people who were in your room last week can be chosen';
    end if;
    insert into room_support_partners(room_id, week, user_id) values (p_room, wk, u);
  end loop;
end $$;
revoke all on function public._support_pick(bigint, uuid, uuid[], timestamptz) from public, anon, authenticated;

create or replace function public.room_support_pick(p_room bigint, p_users uuid[])
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  perform _support_pick(p_room, auth.uid(), p_users, now());
end $$;
revoke all on function public.room_support_pick(bigint, uuid[]) from public, anon;
grant execute on function public.room_support_pick(bigint, uuid[]) to authenticated;

create or replace function public.room_support(p_room bigint)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); w date := _support_week(); cur room_support_week; prev room_support_week;
        lv int; plv int; levels jsonb := setting_json('room_support_levels', '[]'); l jsonb; owner_ uuid; role_ text;
        picked boolean; can boolean;
begin
  if me is null then raise exception 'not signed in'; end if;
  select owner_id into owner_ from rooms where id = p_room;
  select * into cur from room_support_week where room_id = p_room and week = w;
  select * into prev from room_support_week where room_id = p_room and week = w - 7;
  lv := _support_level(coalesce(cur.coins, 0), coalesce(cur.users, 0));
  plv := _support_level(coalesce(prev.coins, 0), coalesce(prev.users, 0));
  l := case when plv > 0 then levels -> (plv - 1) end;
  picked := exists (select 1 from room_support_partners where room_id = p_room and week = w - 7);
  role_ := case when owner_ = me then 'owner'
                when exists (select 1 from room_support_partners where room_id = p_room and week = w - 7 and user_id = me) then 'partner' end;
  can := owner_ = me and plv > 0 and not picked and prev.settled_at is null;
  return jsonb_build_object(
    'levels', levels,
    'coins', coalesce(cur.coins, 0), 'users', coalesce(cur.users, 0), 'level', lv,
    'ends_at', (w + 7)::timestamp at time zone 'Asia/Dhaka',
    'role', role_,
    'picked', picked,
    'can_pick', coalesce(can, false),
    'claimed', prev.settled_at is not null,
    'last', jsonb_build_object('coins', coalesce(prev.coins, 0), 'users', coalesce(prev.users, 0), 'level', plv,
              'owner', coalesce((l->>'owner')::bigint, 0), 'partner', coalesce((l->>'partner')::bigint, 0),
              'n', coalesce((l->>'n')::int, 0), 'each', coalesce((l->>'partner')::bigint / (l->>'n')::int, 0),
              'settled', prev.settled_at is not null, 'rejected', prev.reject_reason is not null),
    'partners', coalesce((select jsonb_agg(jsonb_build_object('user_id', p.id, 'public_id', p.public_id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset))
                            from room_support_partners s join profiles p on p.id = s.user_id
                           where s.room_id = p_room and s.week = w - 7), '[]'::jsonb),
    'candidates', case when coalesce(can, false) then
       coalesce((select jsonb_agg(jsonb_build_object('user_id', p.id, 'public_id', p.public_id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset)
                         order by lower(p.username))
                   from room_support_visitors v join profiles p on p.id = v.user_id
                  where v.room_id = p_room and v.week = w - 7 and v.user_id <> owner_ and active_user(v.user_id)
                    and not exists (select 1 from room_members m where m.room_id = p_room and m.user_id = v.user_id and m.role = 'banned')), '[]'::jsonb)
       else '[]'::jsonb end);
end $$;
revoke all on function public.room_support(bigint) from public, anon;
grant execute on function public.room_support(bigint) to authenticated;

-- console: one room's week with what would be sent
create or replace function public._support_row(r public.room_support_week) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare lv int := coalesce(r.level, _support_level(r.coins, r.users)); l jsonb; each_ bigint;
begin
  l := setting_json('room_support_levels', '[]') -> (lv - 1);
  each_ := (l->>'partner')::bigint / (l->>'n')::int;
  return (select jsonb_build_object('room_id', r.room_id, 'room', rm.name, 'week', r.week, 'users', r.users, 'coins', r.coins, 'level', lv,
      'owner', jsonb_build_object('username', o.username, 'public_id', o.public_id, 'amount', (l->>'owner')::bigint),
      'n', (l->>'n')::int, 'each', each_,
      'partners', coalesce((select jsonb_agg(jsonb_build_object('username', p.username, 'public_id', p.public_id, 'amount', each_) order by s.created_at, p.username)
                              from room_support_partners s join profiles p on p.id = s.user_id
                             where s.room_id = r.room_id and s.week = r.week), '[]'::jsonb),
      'settled_at', r.settled_at, 'rejected', r.reject_reason,
      'sent', (select coalesce(sum(coins), 0) from room_support_claims c where c.room_id = r.room_id and c.week = r.week))
    from rooms rm join profiles o on o.id = rm.owner_id where rm.id = r.room_id);
end $$;
revoke all on function public._support_row(public.room_support_week) from public, anon, authenticated;

create or replace function public.admin_room_support()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare w date := _support_week();
begin
  if not exists (select 1 from profiles where id = auth.uid() and role in ('admin', 'superintendent')) then
    raise exception 'not allowed';
  end if;
  return jsonb_build_object('week', w,
    'pending', coalesce((select jsonb_agg(_support_row(s) order by s.week, s.coins desc) from room_support_week s
                          where s.week < w and s.settled_at is null and _support_level(s.coins, s.users) > 0), '[]'::jsonb),
    'done', coalesce((select jsonb_agg(_support_row(s) order by s.week desc, s.coins desc) from room_support_week s
                       where s.settled_at is not null and s.level > 0 and s.week >= w - 56), '[]'::jsonb),
    'running', coalesce((select jsonb_agg(jsonb_build_object('room_id', s.room_id, 'room', rm.name, 'users', s.users, 'coins', s.coins,
                                  'level', _support_level(s.coins, s.users)) order by s.coins desc)
                           from room_support_week s join rooms rm on rm.id = s.room_id where s.week = w), '[]'::jsonb));
end $$;
revoke all on function public.admin_room_support() from public, anon;
grant execute on function public.admin_room_support() to authenticated;

-- creating coins is for the Super Admin only
create or replace function public.admin_room_support_pay(p_room bigint, p_week date)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r room_support_week; lv int; l jsonb; owner_ uuid; amt bigint; each_ bigint; u uuid; total bigint := 0;
begin
  if not is_owner() then raise exception 'only the Super Admin can send rewards'; end if;
  if p_week >= _support_week() then raise exception 'This week has not ended yet'; end if;
  select * into r from room_support_week where room_id = p_room and week = p_week for update;
  if r.room_id is null then raise exception 'not found'; end if;
  if r.settled_at is not null then raise exception 'Already settled'; end if;
  lv := _support_level(r.coins, r.users);
  if lv = 0 then raise exception 'This room did not reach Level 1'; end if;
  l := setting_json('room_support_levels', '[]') -> (lv - 1);
  select owner_id into owner_ from rooms where id = p_room;
  amt := (l->>'owner')::bigint;
  if owner_ is not null and active_user(owner_)
     and not exists (select 1 from room_support_claims where room_id = p_room and week = p_week and user_id = owner_) then
    insert into room_support_claims(room_id, week, user_id, role, level, coins) values (p_room, p_week, owner_, 'owner', lv, amt);
    perform _wallet_add(owner_, amt, 0, 'room_support', p_room::text, jsonb_build_object('week', p_week, 'level', lv, 'role', 'owner', 'by', auth.uid()));
    perform _notify(owner_, 'Room Support reward', 'Level ' || lv || ': you got ' || amt || ' coins', jsonb_build_object('type', 'room_support', 'room', p_room));
    total := total + amt;
  end if;
  each_ := (l->>'partner')::bigint / (l->>'n')::int;
  for u in select user_id from room_support_partners where room_id = p_room and week = p_week loop
    if active_user(u) and not exists (select 1 from room_support_claims where room_id = p_room and week = p_week and user_id = u) then
      insert into room_support_claims(room_id, week, user_id, role, level, coins) values (p_room, p_week, u, 'partner', lv, each_);
      perform _wallet_add(u, each_, 0, 'room_support', p_room::text, jsonb_build_object('week', p_week, 'level', lv, 'role', 'partner', 'by', auth.uid()));
      perform _notify(u, 'Room Support partner reward', 'You got ' || each_ || ' coins', jsonb_build_object('type', 'room_support', 'room', p_room));
      total := total + each_;
    end if;
  end loop;
  update room_support_week set settled_at = now(), level = lv, paid_by = auth.uid() where room_id = p_room and week = p_week;
  perform _audit('room_support_pay', p_room::text, jsonb_build_object('week', p_week, 'level', lv, 'coins', total));
  return jsonb_build_object('coins', total);
end $$;
revoke all on function public.admin_room_support_pay(bigint, date) from public, anon;
grant execute on function public.admin_room_support_pay(bigint, date) to authenticated;

create or replace function public.admin_room_support_reject(p_room bigint, p_week date, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_owner() then raise exception 'only the Super Admin can reject rewards'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'a reason is required'; end if;
  if p_week >= _support_week() then raise exception 'This week has not ended yet'; end if;
  update room_support_week set settled_at = now(), level = _support_level(coins, users), paid_by = auth.uid(), reject_reason = trim(p_reason)
   where room_id = p_room and week = p_week and settled_at is null;
  if not found then raise exception 'Already settled'; end if;
  perform _audit('room_support_reject', p_room::text, jsonb_build_object('week', p_week, 'reason', trim(p_reason)));
end $$;
revoke all on function public.admin_room_support_reject(bigint, date, text) from public, anon;
grant execute on function public.admin_room_support_reject(bigint, date, text) to authenticated;

-- older app versions still have a claim button
create or replace function public.room_support_claim(p_room bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  raise exception 'Room Support rewards are now sent by the Adda team after closing on Sunday';
end $$;
revoke all on function public.room_support_claim(bigint) from public, anon;
