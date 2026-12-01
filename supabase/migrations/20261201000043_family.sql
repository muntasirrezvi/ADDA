-- Family (club): people team up under a name + short tag. Gifts sent by members raise the family's
-- weekly and total points; the family levels up (more seats) and competes on a weekly ranking.
-- Leaving only sets left_at, so the history stays.

insert into public.app_settings(key, value) values
  ('family_create_cost', '500000'),
  ('family_levels', '[{"points":0,"seats":30},{"points":50000000,"seats":50},{"points":200000000,"seats":80},{"points":800000000,"seats":120},{"points":3000000000,"seats":200}]')
on conflict (key) do nothing;

create table if not exists public.families (
  id bigint generated always as identity (start with 1000) primary key,
  name text not null check (char_length(name) between 2 and 20),
  tag text not null check (char_length(tag) between 1 and 5),
  notice text not null default '' check (char_length(notice) <= 200),
  avatar_preset text not null default 'crest_1',
  owner_id uuid not null references public.profiles(id),
  points_total bigint not null default 0,
  points_week bigint not null default 0,
  week date not null default date_trunc('week', now() at time zone 'Asia/Dhaka')::date,
  join_mode text not null default 'apply' check (join_mode in ('apply', 'open')),
  status text not null default 'active' check (status in ('active', 'disbanded')),
  created_at timestamptz not null default now()
);
create unique index if not exists families_name_live on public.families(lower(name)) where status = 'active';

create table if not exists public.family_members (
  id bigint generated always as identity primary key,
  family_id bigint not null references public.families(id),
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'elder', 'member')),
  points_week bigint not null default 0,
  points_total bigint not null default 0,
  week date not null default date_trunc('week', now() at time zone 'Asia/Dhaka')::date,
  joined_at timestamptz not null default now(),
  left_at timestamptz
);
create unique index if not exists family_members_one on public.family_members(user_id) where left_at is null;
create index if not exists family_members_fam on public.family_members(family_id) where left_at is null;

create table if not exists public.family_requests (
  id bigint generated always as identity primary key,
  family_id bigint not null references public.families(id),
  user_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'cancelled')),
  created_at timestamptz not null default now(),
  decided_by uuid references public.profiles(id)
);
create unique index if not exists family_requests_open on public.family_requests(family_id, user_id) where status = 'pending';

create table if not exists public.family_messages (
  id bigint generated always as identity primary key,
  family_id bigint not null references public.families(id),
  user_id uuid references public.profiles(id) on delete set null,
  kind text not null default 'text' check (kind in ('text', 'system')),
  body text not null check (char_length(body) between 1 and 300),
  created_at timestamptz not null default now()
);
create index if not exists family_messages_fam on public.family_messages(family_id, id desc);

alter table public.profiles add column if not exists family_id bigint;
alter table public.profiles add column if not exists family_tag text;

alter table public.families enable row level security;
alter table public.family_members enable row level security;
alter table public.family_requests enable row level security;
alter table public.family_messages enable row level security;
revoke all on public.families, public.family_members, public.family_requests, public.family_messages from anon, authenticated;
grant select on public.family_messages to authenticated;
create or replace function public.my_family_id() returns bigint
language sql stable security definer set search_path = public as $$
  select family_id from family_members where user_id = auth.uid() and left_at is null limit 1
$$;
grant execute on function public.my_family_id() to authenticated;
do $$ begin
  create policy family_messages_read on public.family_messages for select to authenticated
    using (family_id = my_family_id());
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.family_messages;
exception when duplicate_object then null; end $$;

create or replace function public._fam_week() returns date language sql stable as $$
  select date_trunc('week', now() at time zone 'Asia/Dhaka')::date
$$;

create or replace function public._fam_level(p_points bigint) returns int
language sql stable set search_path = public as $$
  select coalesce(max(i::int), 1) from jsonb_array_elements(setting_json('family_levels', '[{"points":0,"seats":30}]')) with ordinality l(v, i)
   where p_points >= (v->>'points')::bigint
$$;

create or replace function public._fam_seats(p_points bigint) returns int
language sql stable set search_path = public as $$
  select coalesce((setting_json('family_levels', '[{"points":0,"seats":30}]') -> (_fam_level(p_points) - 1) ->> 'seats')::int, 30)
$$;

create or replace function public._fam_mine(p_user uuid) returns family_members
language sql stable security definer set search_path = public as $$
  select * from family_members where user_id = p_user and left_at is null limit 1
$$;

create or replace function public._fam_say(p_fam bigint, p_user uuid, p_body text) returns void
language sql security definer set search_path = public as $$
  insert into family_messages(family_id, user_id, kind, body) values (p_fam, p_user, 'system', left(p_body, 300));
$$;

create or replace function public._fam_add(p_fam bigint, p_user uuid, p_role text) returns void
language plpgsql security definer set search_path = public as $$
declare f families;
begin
  select * into f from families where id = p_fam for update;
  if (select count(*) from family_members where family_id = p_fam and left_at is null) >= _fam_seats(f.points_total) then
    raise exception 'This family is full. It gets more seats when it levels up.';
  end if;
  insert into family_members(family_id, user_id, role) values (p_fam, p_user, p_role);
  update profiles set family_id = p_fam, family_tag = f.tag where id = p_user;
  update family_requests set status = 'cancelled' where user_id = p_user and status = 'pending';
  perform _fam_say(p_fam, p_user, 'joined the family 🎉');
end $$;

create or replace function public._fam_out(p_user uuid, p_msg text) returns void
language plpgsql security definer set search_path = public as $$
declare m family_members := _fam_mine(p_user);
begin
  if m.id is null then return; end if;
  update family_members set left_at = now() where id = m.id;
  update profiles set family_id = null, family_tag = null where id = p_user;
  perform _fam_say(m.family_id, p_user, p_msg);
end $$;
revoke all on function public._fam_mine(uuid), public._fam_say(bigint, uuid, text), public._fam_add(bigint, uuid, text), public._fam_out(uuid, text)
  from public, anon, authenticated;

-- gifts sent by a member count for the family
create or replace function public._fam_gift() returns trigger
language plpgsql security definer set search_path = public as $$
declare m family_members; w date := _fam_week();
begin
  if new.sender_id is null or new.total <= 0 then return null; end if;
  m := _fam_mine(new.sender_id);
  if m.id is null then return null; end if;
  update family_members set points_total = points_total + new.total,
         points_week = case when week = w then points_week else 0 end + new.total, week = w
   where id = m.id;
  update families set points_total = points_total + new.total,
         points_week = case when week = w then points_week else 0 end + new.total, week = w
   where id = m.family_id;
  return null;
exception when others then return null;
end $$;
create or replace trigger family_gift after insert on public.gift_events for each row execute function public._fam_gift();

create or replace function public._fam_json(f families) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', f.id, 'name', f.name, 'tag', f.tag, 'notice', f.notice, 'avatar_preset', f.avatar_preset,
    'owner_id', f.owner_id, 'owner', (select username from profiles where id = f.owner_id),
    'level', _fam_level(f.points_total), 'seats', _fam_seats(f.points_total),
    'points_total', f.points_total, 'points_week', case when f.week = _fam_week() then f.points_week else 0 end,
    'members', (select count(*) from family_members where family_id = f.id and left_at is null),
    'join_mode', f.join_mode)
$$;

create or replace function public.family_create(p_name text, p_tag text, p_notice text default '')
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); cost bigint := setting_num('family_create_cost', 500000); w wallets; f families;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if (_fam_mine(me)).id is not null then raise exception 'Leave your current family first'; end if;
  p_name := trim(p_name); p_tag := upper(trim(p_tag));
  if char_length(p_name) < 2 or char_length(p_name) > 20 then raise exception 'Family name must be 2 to 20 letters'; end if;
  if char_length(p_tag) < 1 or char_length(p_tag) > 5 then raise exception 'Tag must be 1 to 5 letters'; end if;
  if exists (select 1 from families where lower(name) = lower(p_name) and status = 'active') then raise exception 'That family name is taken'; end if;
  select * into w from wallets where user_id = me for update;
  if w.coins < cost then raise exception 'Creating a family costs % coins but you have %', cost, w.coins; end if;
  perform _wallet_add(me, -cost, 0, 'family_create', null, jsonb_build_object('name', p_name));
  insert into families(name, tag, notice, owner_id) values (p_name, p_tag, left(coalesce(p_notice, ''), 200), me) returning * into f;
  perform _fam_add(f.id, me, 'owner');
  return _fam_json(f);
end $$;

create or replace function public.family_list(p_search text default '', p_limit int default 50)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(_fam_json(f) order by case when f.week = _fam_week() then f.points_week else 0 end desc, f.points_total desc), '[]'::jsonb)
    from (select * from families where status = 'active'
            and (coalesce(p_search, '') = '' or name ilike '%' || p_search || '%' or tag ilike p_search or id::text = p_search)
          order by case when week = _fam_week() then points_week else 0 end desc, points_total desc limit least(p_limit, 100)) f
$$;

create or replace function public.family_detail(p_family bigint default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); mine family_members := _fam_mine(auth.uid()); f families; fid bigint := coalesce(p_family, mine.family_id);
begin
  if fid is null then return null; end if;
  select * into f from families where id = fid and status = 'active';
  if not found then return null; end if;
  return _fam_json(f) || jsonb_build_object(
    'my_role', case when mine.family_id = fid then mine.role end,
    'in_other', mine.id is not null and mine.family_id <> fid,
    'applied', exists (select 1 from family_requests where family_id = fid and user_id = me and status = 'pending'),
    'requests', case when mine.family_id = fid and mine.role in ('owner', 'elder') then
        (select count(*) from family_requests where family_id = fid and status = 'pending') else 0 end,
    'list', coalesce((select jsonb_agg(jsonb_build_object('user_id', p.id, 'username', p.username, 'avatar_url', p.avatar_url,
                 'avatar_preset', p.avatar_preset, 'role', m.role,
                 'points_week', case when m.week = _fam_week() then m.points_week else 0 end, 'points_total', m.points_total)
               order by case m.role when 'owner' then 0 when 'elder' then 1 else 2 end, case when m.week = _fam_week() then m.points_week else 0 end desc)
               from family_members m join profiles p on p.id = m.user_id where m.family_id = fid and m.left_at is null), '[]'::jsonb));
end $$;

create or replace function public.family_apply(p_family bigint)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); f families;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if (_fam_mine(me)).id is not null then raise exception 'Leave your current family first'; end if;
  select * into f from families where id = p_family and status = 'active';
  if not found then raise exception 'Family not found'; end if;
  if f.join_mode = 'open' then
    perform _fam_add(f.id, me, 'member');
    return 'joined';
  end if;
  insert into family_requests(family_id, user_id) values (f.id, me) on conflict do nothing;
  perform _notify(m.user_id, 'Family request', coalesce((select username from profiles where id = me), 'Someone') || ' wants to join ' || f.name, jsonb_build_object('action', 'family'))
     from family_members m where m.family_id = f.id and m.left_at is null and m.role in ('owner', 'elder');
  return 'applied';
end $$;

create or replace function public.family_requests_list()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare mine family_members := _fam_mine(auth.uid());
begin
  if mine.id is null or mine.role not in ('owner', 'elder') then return '[]'::jsonb; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'user_id', p.id, 'username', p.username, 'avatar_url', p.avatar_url,
                    'avatar_preset', p.avatar_preset, 'user_level', p.user_level, 'at', r.created_at) order by r.id)
                    from family_requests r join profiles p on p.id = r.user_id where r.family_id = mine.family_id and r.status = 'pending'), '[]'::jsonb);
end $$;

create or replace function public.family_answer(p_request bigint, p_accept boolean)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); mine family_members := _fam_mine(auth.uid()); r family_requests; fname text;
begin
  select * into r from family_requests where id = p_request and status = 'pending' for update;
  if not found then raise exception 'Request not found'; end if;
  if mine.id is null or mine.family_id <> r.family_id or mine.role not in ('owner', 'elder') then raise exception 'Only the family owner and elders can answer'; end if;
  select name into fname from families where id = r.family_id;
  if p_accept then
    if (_fam_mine(r.user_id)).id is not null then
      update family_requests set status = 'cancelled', decided_by = me where id = r.id;
      raise exception 'They already joined another family';
    end if;
    perform _fam_add(r.family_id, r.user_id, 'member');
    update family_requests set status = 'accepted', decided_by = me where id = r.id;
    perform _notify(r.user_id, 'Welcome to ' || fname || ' 🎉', 'Your family request was accepted', jsonb_build_object('action', 'family'));
  else
    update family_requests set status = 'declined', decided_by = me where id = r.id;
  end if;
end $$;

create or replace function public.family_leave()
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); mine family_members := _fam_mine(auth.uid()); others int; x record;
begin
  if mine.id is null then return; end if;
  if mine.role = 'owner' then
    select count(*) into others from family_members where family_id = mine.family_id and left_at is null and user_id <> me;
    if others > 0 then raise exception 'Make someone else the owner first, or disband the family'; end if;
    update families set status = 'disbanded' where id = mine.family_id;
  end if;
  perform _fam_out(me, 'left the family');
end $$;

create or replace function public.family_disband()
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); mine family_members := _fam_mine(auth.uid()); x record;
begin
  if mine.id is null or mine.role <> 'owner' then raise exception 'Only the owner can disband the family'; end if;
  for x in select user_id from family_members where family_id = mine.family_id and left_at is null and user_id <> me loop
    perform _fam_out(x.user_id, 'family disbanded');
    perform _notify(x.user_id, 'Family disbanded', 'Your family was closed by its owner', '{}'::jsonb);
  end loop;
  update families set status = 'disbanded' where id = mine.family_id;
  perform _fam_out(me, 'disbanded the family');
end $$;

create or replace function public.family_kick(p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); mine family_members := _fam_mine(auth.uid()); them family_members := _fam_mine(p_user);
begin
  if mine.id is null or them.id is null or mine.family_id <> them.family_id then raise exception 'Not in your family'; end if;
  if mine.role = 'member' or them.role = 'owner' or (mine.role = 'elder' and them.role = 'elder') then raise exception 'You cannot remove this person'; end if;
  perform _fam_out(p_user, 'was removed from the family');
end $$;

create or replace function public.family_set_role(p_user uuid, p_role text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); mine family_members := _fam_mine(auth.uid()); them family_members := _fam_mine(p_user);
begin
  if mine.id is null or mine.role <> 'owner' then raise exception 'Only the owner can change roles'; end if;
  if them.id is null or them.family_id <> mine.family_id or p_user = me then raise exception 'Not in your family'; end if;
  if p_role not in ('owner', 'elder', 'member') then raise exception 'bad role'; end if;
  if p_role = 'owner' then
    update family_members set role = 'elder' where id = mine.id;
    update families set owner_id = p_user where id = mine.family_id;
  end if;
  update family_members set role = p_role where id = them.id;
  perform _fam_say(mine.family_id, p_user, case p_role when 'owner' then 'is the new family owner 👑' when 'elder' then 'is now an elder' else 'is now a member' end);
end $$;

create or replace function public.family_update(p_notice text default null, p_join_mode text default null, p_tag text default null)
returns void language plpgsql security definer set search_path = public as $$
declare mine family_members := _fam_mine(auth.uid());
begin
  if mine.id is null or mine.role not in ('owner', 'elder') then raise exception 'Only the owner and elders can edit the family'; end if;
  if p_join_mode is not null and p_join_mode not in ('apply', 'open') then raise exception 'bad join mode'; end if;
  if p_tag is not null and (char_length(trim(p_tag)) < 1 or char_length(trim(p_tag)) > 5 or mine.role <> 'owner') then raise exception 'Only the owner can change the tag (1 to 5 letters)'; end if;
  update families set notice = coalesce(left(p_notice, 200), notice), join_mode = coalesce(p_join_mode, join_mode),
         tag = coalesce(upper(trim(p_tag)), tag) where id = mine.family_id;
  if p_tag is not null then
    update profiles set family_tag = upper(trim(p_tag)) where family_id = mine.family_id;
  end if;
end $$;

create or replace function public.family_send(p_body text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); mine family_members := _fam_mine(auth.uid());
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if mine.id is null then raise exception 'Join a family first'; end if;
  if char_length(trim(coalesce(p_body, ''))) = 0 then return; end if;
  insert into family_messages(family_id, user_id, body) values (mine.family_id, me, left(trim(p_body), 300));
end $$;

grant execute on function public.family_create(text, text, text), public.family_list(text, int), public.family_detail(bigint),
  public.family_apply(bigint), public.family_requests_list(), public.family_answer(bigint, boolean), public.family_leave(),
  public.family_disband(), public.family_kick(uuid), public.family_set_role(uuid, text), public.family_update(text, text, text),
  public.family_send(text) to authenticated;
revoke execute on function public.family_create(text, text, text), public.family_list(text, int), public.family_detail(bigint),
  public.family_apply(bigint), public.family_requests_list(), public.family_answer(bigint, boolean), public.family_leave(),
  public.family_disband(), public.family_kick(uuid), public.family_set_role(uuid, text), public.family_update(text, text, text),
  public.family_send(text) from public, anon;
