-- What the approved staff console needs: mute, ban appeals, targeted broadcast, one-call overview.

-- mute: the person can read, but not write chat, messages or comments
alter table profiles add column if not exists muted_until timestamptz;

create or replace function public._block_muted() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if to_jsonb(new)->>'kind' is not null and to_jsonb(new)->>'kind' not in ('text', 'image', 'voice', 'audio', 'sticker', 'photo') then return new; end if;
  if exists (select 1 from profiles where id = auth.uid() and muted_until > now()) then
    raise exception 'You are muted for now. You can write again later.';
  end if;
  return new;
end $$;
drop trigger if exists muted_room on room_messages;
create trigger muted_room before insert on room_messages for each row execute function _block_muted();
drop trigger if exists muted_dm on direct_messages;
create trigger muted_dm before insert on direct_messages for each row execute function _block_muted();
drop trigger if exists muted_reel on reel_comments;
create trigger muted_reel before insert on reel_comments for each row execute function _block_muted();

create or replace function public.admin_mute(p_user uuid, p_hours int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'staff only'; end if;
  if p_user = auth.uid() or (not is_owner() and _rank(p_user) >= _rank(auth.uid())) then raise exception 'you can only restrict people below your level'; end if;
  if p_hours < 0 or p_hours > 720 then raise exception 'choose up to 30 days'; end if;
  update profiles set muted_until = case when p_hours = 0 then null else now() + make_interval(hours => p_hours) end where id = p_user;
  if p_hours > 0 then perform _notify(p_user, 'You are muted', 'You cannot write messages for ' || p_hours || ' hours.', '{}'); end if;
  perform _audit(case when p_hours = 0 then 'unmute' else 'mute' end, p_user::text, jsonb_build_object('hours', p_hours));
end $$;

-- only Super Admin and Admin may ban for more than 30 days
create or replace function public._ban_limit() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.banned_until > now() + interval '31 days' and new.banned_until is distinct from old.banned_until
     and exists (select 1 from profiles where id = auth.uid() and role in ('superintendent', 'bd', 'moderator')) then
    raise exception 'You can ban for up to 30 days. Permanent bans need an Admin.';
  end if;
  return new;
end $$;
drop trigger if exists ban_limit on profiles;
create trigger ban_limit before update of banned_until on profiles for each row execute function _ban_limit();

-- ban appeals
create table if not exists ban_appeals (
  id bigint generated always as identity primary key,
  user_id uuid not null references profiles(id) on delete cascade,
  message text not null,
  status text not null default 'open',
  handled_by uuid references profiles(id),
  created_at timestamptz not null default now(),
  handled_at timestamptz
);
alter table ban_appeals enable row level security;
drop policy if exists appeals_read on ban_appeals;
create policy appeals_read on ban_appeals for select to authenticated using (user_id = (select auth.uid()) or (select is_admin()));

create or replace function public.submit_appeal(p_message text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if length(trim(coalesce(p_message, ''))) < 5 then raise exception 'write a few words about what happened'; end if;
  if not exists (select 1 from profiles where id = auth.uid() and (banned_until > now() or muted_until > now())) then raise exception 'your account is not restricted'; end if;
  if exists (select 1 from ban_appeals where user_id = auth.uid() and status = 'open') then raise exception 'your appeal is already waiting'; end if;
  insert into ban_appeals(user_id, message) values (auth.uid(), left(trim(p_message), 500));
end $$;

create or replace function public.admin_decide_appeal(p_id bigint, p_lift boolean)
returns void language plpgsql security definer set search_path = public as $$
declare a ban_appeals;
begin
  if not is_admin() then raise exception 'staff only'; end if;
  select * into a from ban_appeals where id = p_id and status = 'open' for update;
  if not found then raise exception 'this appeal is already handled'; end if;
  if p_lift then
    if not is_owner() and _rank(a.user_id) >= _rank(auth.uid()) then raise exception 'you can only act on people below your level'; end if;
    update profiles set banned_until = null, muted_until = null where id = a.user_id;
  end if;
  update ban_appeals set status = case when p_lift then 'lifted' else 'kept' end, handled_by = auth.uid(), handled_at = now() where id = p_id;
  perform _notify(a.user_id, 'Your appeal', case when p_lift then 'The restriction was lifted. Welcome back.' else 'We looked again. The restriction stays.' end, '{}');
  perform _audit('appeal', a.user_id::text, jsonb_build_object('lifted', p_lift));
end $$;

create or replace function public.admin_broadcast_to(p_title text, p_body text, p_to text)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not is_super_admin() then raise exception 'only Super Admin or Admin can broadcast'; end if;
  if length(trim(coalesce(p_body, ''))) = 0 then raise exception 'write a message first'; end if;
  insert into notifications(user_id, title, body, data)
    select id, p_title, p_body, '{"type":"promo"}'::jsonb from profiles p where deleted_at is null and case p_to
      when 'all' then true
      when 'bd' then p.country = 'Bangladesh'
      when 'me' then p.country in ('Saudi Arabia', 'United Arab Emirates', 'Kuwait', 'Oman', 'Qatar', 'Bahrain')
      when 'vip' then p.vip_until > now()
      when 'hosts' then p.role = 'host'
      else false end;
  get diagnostics n = row_count;
  perform _audit('broadcast', null, jsonb_build_object('title', p_title, 'count', n, 'to', p_to));
  return n;
end $$;

-- everything the Overview page shows, in one call. Money figures are for Admin and above.
create or replace function public.admin_overview()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  today timestamptz := date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka';
  money boolean := exists (select 1 from profiles where id = auth.uid() and role in ('admin', 'superintendent'));
begin
  if not is_admin() then raise exception 'staff only'; end if;
  return jsonb_build_object(
    'days', case when money then (
      with inc as (
        select created_at at, bdt from agent_stock_purchases
        union all select p.paid_at, c.usd * 122 from payments p join coin_packs c on c.id = p.pack_id where p.status = 'paid'
        union all select t.handled_at, case when t.currency = 'BDT' then t.amount else t.amount * 122 end from topup_orders t
          join profiles a on a.id = t.agent_id and a.is_owner where t.status = 'approved'
      )
      select jsonb_agg(jsonb_build_object('day', d::date, 'bdt', (select coalesce(sum(bdt), 0) from inc where (at at time zone 'Asia/Dhaka')::date = d::date)) order by d)
      from generate_series((now() at time zone 'Asia/Dhaka')::date - 13, (now() at time zone 'Asia/Dhaka')::date, interval '1 day') d) end,
    'topup_coins', (select coalesce(sum(coins), 0) from topup_orders where status = 'approved' and handled_at >= today),
    'topup_coins_yesterday', (select coalesce(sum(coins), 0) from topup_orders where status = 'approved' and handled_at >= today - interval '1 day' and handled_at < today),
    'online', (select count(distinct user_id) from room_presence),
    'live_rooms', (select count(distinct room_id) from room_presence),
    'new_users', (select count(*) from profiles where created_at >= today),
    'new_users_yesterday', (select count(*) from profiles where created_at >= today - interval '1 day' and created_at < today),
    'open_reports', (select count(*) from reports where status = 'new'),
    'appeals', (select count(*) from ban_appeals where status = 'open'),
    'topups_waiting', (select count(*) from topup_orders where status = 'submitted'),
    'payouts_waiting', (select count(*) from payouts where status in ('pending', 'approved')),
    'agents', (select coalesce(jsonb_agg(x order by x.coins desc), '[]') from (
        select p.username name, sum(t.coins) coins from coin_transfers t join profiles p on p.id = t.from_id
        where t.kind = 'agent' and t.created_at > now() - interval '7 days' group by p.username order by 2 desc limit 4) x),
    'hours', (select jsonb_agg((select count(*) from topup_orders where status = 'approved' and handled_at >= today
        and extract(hour from handled_at at time zone 'Asia/Dhaka')::int = h) order by h) from generate_series(0, 23) h),
    'feed', (select coalesce(jsonb_agg(f order by f.at desc), '[]') from (
        (select p.username, p.avatar_url, p.avatar_preset, 'sent a gift' what, (-t.coins)::text v, t.created_at at from transactions t join profiles p on p.id = t.user_id where t.kind = 'gift_sent' order by t.id desc limit 6)
        union all (select username, avatar_url, avatar_preset, 'joined Adda', 'new', created_at from profiles order by created_at desc limit 4)
        union all (select p.username, p.avatar_url, p.avatar_preset, 'topped up coins', o.coins::text, o.handled_at from topup_orders o join profiles p on p.id = o.user_id where o.status = 'approved' order by o.handled_at desc limit 4)
        order by at desc limit 7) f)
  );
end $$;

revoke execute on function public.admin_mute(uuid, int), public.submit_appeal(text), public.admin_decide_appeal(bigint, boolean),
  public.admin_broadcast_to(text, text, text), public.admin_overview() from public, anon;
grant execute on function public.admin_mute(uuid, int), public.submit_appeal(text), public.admin_decide_appeal(bigint, boolean),
  public.admin_broadcast_to(text, text, text), public.admin_overview() to authenticated;
revoke execute on function public._block_muted(), public._ban_limit() from public, anon, authenticated;

-- phone numbers are hidden from Superintendents, as in the approved console
do $$ declare d text; begin
  select pg_get_functiondef(oid) into d from pg_proc where pronamespace = 'public'::regnamespace and proname = 'admin_list_users';
  d := replace(d, 'case when is_finance() then pp.phone else _mask_phone(pp.phone) end', 'case when is_super_admin() then pp.phone else _mask_phone(pp.phone) end');
  execute d;
end $$;
