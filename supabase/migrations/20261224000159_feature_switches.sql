-- Feature switches (Super Admin turns them on from the console), support tickets, hidden visits,
-- 21 seats and private rooms for Adda Plus. Every new feature starts switched off.

insert into public.app_settings(key, value) values
  ('feature_voice_changer', 'false'), ('feature_translate', 'false'), ('feature_hidden_visits', 'false'),
  ('feature_big_room', 'false'), ('feature_private_plus', 'false'), ('feature_login_google', 'false'),
  ('feature_login_facebook', 'false'), ('feature_support_tickets', 'false'), ('feature_online_cards', 'false')
on conflict (key) do nothing;

create or replace function public.feature_on(p_key text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select value #>> '{}' from app_settings where key = 'feature_' || p_key), 'false') in ('true', '1')
$$;
revoke all on function public.feature_on(text) from public, anon;
grant execute on function public.feature_on(text) to authenticated, service_role;

-- only the Super Admin may flip a feature switch
create or replace function public.admin_set_setting(p_key text, p_value jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_super_admin() then raise exception 'super admins only'; end if;
  if p_key like 'feature\_%' and not is_owner() then raise exception 'only the Super Admin can change features'; end if;
  insert into app_settings(key, value, updated_at) values (p_key, p_value, now())
    on conflict (key) do update set value = excluded.value, updated_at = now();
  perform _audit('setting', p_key, jsonb_build_object('value', p_value));
end $$;

-- ------------------------------------------------ 21 seats (host + 20) for Adda Plus
alter table public.rooms drop constraint if exists rooms_mics_check;
alter table public.rooms add constraint rooms_mics_check check (mics in (5, 8, 10, 12, 15, 16, 20));
alter table public.room_seats drop constraint if exists room_seats_seat_check;
alter table public.room_seats add constraint room_seats_seat_check check (seat between 0 and 20);

create or replace function public.room_set_mics(p_room bigint, p_mics int)
returns int language plpgsql security definer set search_path = public as $$
declare i int; own uuid;
begin
  select owner_id into own from rooms where id = p_room;
  if own is null or (own is distinct from auth.uid() and not is_admin()) then raise exception 'only the room owner can change the mic count'; end if;
  if p_mics not in (5, 8, 10, 12, 15, 16, 20) then raise exception 'pick 5, 8, 10, 12, 15, 16 or 20 mics'; end if;
  if p_mics = 20 then
    if not feature_on('big_room') then raise exception 'big rooms are not open yet'; end if;
    if not _is_plus(own) then raise exception '21 seats are for Adda Plus members'; end if;
  end if;
  for i in 1 .. p_mics loop
    insert into room_seats(room_id, seat) values (p_room, i) on conflict do nothing;
  end loop;
  update room_seats set user_id = null, locked = false where room_id = p_room and seat > p_mics and seat < 99;
  update rooms set mics = p_mics where id = p_room;
  return p_mics;
end $$;

create or replace function public.create_room_mics(p_name text, p_topic text, p_language text, p_mics int,
  p_cover_url text default null, p_cover_template text default 'lantern', p_theme text default 'majlis', p_password text default null)
returns public.rooms language plpgsql security definer set search_path = public as $$
declare r rooms;
begin
  if p_mics not in (5, 8, 10, 12, 15, 16, 20) then raise exception 'pick 5, 8, 10, 12, 15, 16 or 20 mics'; end if;
  r := create_room(p_name, p_topic, p_language, case when p_mics <= 8 then 8 when p_mics <= 12 then 12 else 16 end, p_cover_url, p_cover_template, p_theme, p_password);
  perform room_set_mics(r.id, p_mics);
  select * into r from rooms where id = r.id;
  return r;
end $$;

-- the mic queue counts the real number of mics (it used the old seats column, capped at 16)
do $$
declare d text; fn regprocedure;
begin
  for fn in select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
             where n.nspname = 'public' and p.prosrc like '%select seats from rooms where id = p_room%' loop
    d := pg_get_functiondef(fn);
    execute replace(d, 'select seats from rooms where id = p_room', 'select coalesce(mics, seats) from rooms where id = p_room');
  end loop;
end $$;

-- ------------------------------------------------ private rooms: Adda Plus only, when switched on
create or replace function public._private_plus() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.password_hash is not null and (tg_op = 'INSERT' or new.password_hash is distinct from old.password_hash)
     and feature_on('private_plus') and not _is_plus(new.owner_id) then
    raise exception 'Private rooms are for Adda Plus members';
  end if;
  return new;
end $$;
drop trigger if exists rooms_private_plus on public.rooms;
create trigger rooms_private_plus before insert or update of password_hash on public.rooms for each row execute function public._private_plus();

-- ------------------------------------------------ hidden visits
create table if not exists public.user_prefs (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  hidden_visits boolean not null default false,
  voice int not null default 0
);
alter table public.user_prefs enable row level security;
revoke all on public.user_prefs from anon, authenticated;
grant select on public.user_prefs to authenticated;
grant all on public.user_prefs to service_role;
drop policy if exists user_prefs_own on public.user_prefs;
create policy user_prefs_own on public.user_prefs for select to authenticated using (user_id = auth.uid());

create or replace function public.set_hidden_visits(p_on boolean)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if p_on and not (feature_on('hidden_visits') and _is_plus(auth.uid())) then raise exception 'Hidden visits are for Adda Plus members'; end if;
  insert into user_prefs(user_id, hidden_visits) values (auth.uid(), p_on)
    on conflict (user_id) do update set hidden_visits = excluded.hidden_visits;
  return p_on;
end $$;
revoke all on function public.set_hidden_visits(boolean) from public, anon;
grant execute on function public.set_hidden_visits(boolean) to authenticated;

create or replace function public.record_visit(p_user uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or p_user = auth.uid() then return; end if;
  if feature_on('hidden_visits') and _is_plus(auth.uid())
     and exists (select 1 from user_prefs where user_id = auth.uid() and hidden_visits) then return; end if;
  insert into profile_visits(owner_id, viewer_id) values (p_user, auth.uid())
  on conflict (owner_id, viewer_id) do update set last_at = now(), visits = profile_visits.visits + 1
   where profile_visits.last_at < now() - interval '10 minutes';
end $$;

-- ------------------------------------------------ support tickets
create table if not exists public.support_tickets (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  topic text not null,
  body text not null,
  status text not null default 'open' check (status in ('open', 'answered', 'closed')),
  reply text,
  answered_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  answered_at timestamptz
);
create index if not exists support_tickets_status_idx on public.support_tickets(status, id desc);
create index if not exists support_tickets_user_idx on public.support_tickets(user_id, id desc);
alter table public.support_tickets enable row level security;
revoke all on public.support_tickets from anon, authenticated;
grant select on public.support_tickets to authenticated;
grant all on public.support_tickets to service_role;
drop policy if exists tickets_read on public.support_tickets;
create policy tickets_read on public.support_tickets for select to authenticated using (user_id = auth.uid() or public.is_admin());

create or replace function public.ticket_send(p_topic text, p_body text)
returns bigint language plpgsql security definer set search_path = public as $$
declare n bigint; b text := trim(coalesce(p_body, ''));
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if not feature_on('support_tickets') then raise exception 'support messages are not open yet'; end if;
  if char_length(b) < 10 or char_length(b) > 1000 then raise exception 'write between 10 and 1000 letters'; end if;
  if (select count(*) from support_tickets where user_id = auth.uid() and status = 'open') >= 3 then
    raise exception 'You already have 3 open messages. Please wait for a reply.';
  end if;
  insert into support_tickets(user_id, topic, body) values (auth.uid(), left(coalesce(p_topic, 'Other'), 40), b) returning id into n;
  return n;
end $$;

create or replace function public.admin_ticket_reply(p_id bigint, p_reply text, p_close boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare t support_tickets; r text := nullif(trim(coalesce(p_reply, '')), '');
begin
  if not is_admin() then raise exception 'staff only'; end if;
  select * into t from support_tickets where id = p_id for update;
  if t.id is null then raise exception 'message not found'; end if;
  if r is null and not p_close then raise exception 'write a reply'; end if;
  update support_tickets set reply = coalesce(left(r, 1000), reply), status = case when p_close then 'closed' else 'answered' end,
         answered_by = auth.uid(), answered_at = now() where id = p_id;
  if r is not null then perform _notify(t.user_id, 'Reply from Adda support', left(r, 200), '{}'); end if;
  perform _audit('ticket_reply', t.user_id::text, jsonb_build_object('ticket', p_id, 'closed', p_close));
end $$;
revoke all on function public.ticket_send(text, text), public.admin_ticket_reply(bigint, text, boolean) from public, anon;
grant execute on function public.ticket_send(text, text), public.admin_ticket_reply(bigint, text, boolean) to authenticated;
