-- Closing abuse gaps found in the full-app check.
-- 1. Reel views count once per person (a script could add millions of views and farm diamonds).
-- 2. Reel likes only count toward diamond tasks from real accounts (older than 7 days, not the owner).
-- 3. Premium room themes can't be set without buying them (create_room and direct room edits).
-- 4. Chat photos/files and voice notes: only the people in that chat (or room) can open them.
-- 5. Store prices (frames, crowns) can only be changed by the owner.
-- 6. Free coins can't be piped from new throw-away accounts: making a lucky bag event or donating to a reel
--    needs an account at least 7 days old that has bought coins at least once.

-- ---------------------------------------------------------------- 1. unique reel views
create table if not exists public.reel_views (
  reel_id uuid not null references public.reels(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (reel_id, user_id)
);
alter table public.reel_views enable row level security;
revoke all on public.reel_views from anon, authenticated;

create or replace function public.view_reel(p_reel uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return; end if;
  insert into reel_views(reel_id, user_id) values (p_reel, auth.uid()) on conflict do nothing;
  if found then update reels set views = views + 1 where id = p_reel and status = 'active'; end if;
end $$;

-- ---------------------------------------------------------------- 2. real likes / views for diamond tasks
create or replace function public._real_likes(p_reel uuid, p_owner uuid) returns bigint language sql stable security definer set search_path = public as $$
  select count(*) from reel_likes l join profiles p on p.id = l.user_id
   where l.reel_id = p_reel and l.user_id <> p_owner and p.created_at < now() - interval '7 days'
     and p.deleted_at is null and (p.banned_until is null or p.banned_until < now())
$$;
create or replace function public._real_views(p_reel uuid, p_owner uuid) returns bigint language sql stable security definer set search_path = public as $$
  select count(*) from reel_views v join profiles p on p.id = v.user_id
   where v.reel_id = p_reel and v.user_id <> p_owner and p.created_at < now() - interval '7 days'
$$;
revoke all on function public._real_likes(uuid, uuid), public._real_views(uuid, uuid) from public, anon, authenticated;

create or replace function public._diamond_open(p_user uuid, p_task text)
returns setof text language plpgsql stable security definer set search_path = public as $$
declare w0 timestamptz := _salary_week(now()); lw timestamptz := _salary_week(now()) - interval '7 days'; n int;
begin
  if p_task like 'reel_likes_%' then
    n := substring(p_task from 'reel_likes_(\d+)')::int;
    return query select r.id::text from reels r where r.user_id = p_user and r.status = 'active' and r.likes >= n
      and _real_likes(r.id, p_user) >= n
      and not exists (select 1 from diamond_rewards d where d.user_id = p_user and d.task = p_task and d.ref = r.id::text);
  elsif p_task = 'reel_views_10k' then
    return query select r.id::text from reels r where r.user_id = p_user and r.status = 'active' and r.views >= 10000
      and _real_views(r.id, p_user) >= 10000
      and not exists (select 1 from diamond_rewards d where d.user_id = p_user and d.task = p_task and d.ref = r.id::text);
  elsif p_task = 'checkin_week' then
    if (select count(*) from daily_checkins where user_id = p_user and day >= (lw at time zone 'Asia/Dhaka')::date and day < (w0 at time zone 'Asia/Dhaka')::date) >= 7 then
      return query select (lw at time zone 'Asia/Dhaka')::date::text where not exists (select 1 from diamond_rewards d where d.user_id = p_user and d.task = p_task and d.ref = (lw at time zone 'Asia/Dhaka')::date::text);
    end if;
  elsif p_task = 'gifts_week' then
    if (select coalesce(sum(-coins), 0) from transactions where user_id = p_user and kind = 'gift_sent' and created_at >= w0) >= _dt('gifts_week_coins') then
      return query select (w0 at time zone 'Asia/Dhaka')::date::text where not exists (select 1 from diamond_rewards d where d.user_id = p_user and d.task = p_task and d.ref = (w0 at time zone 'Asia/Dhaka')::date::text);
    end if;
  elsif p_task = 'invite_buyer' then
    return query select distinct e.buyer_id::text from referral_earnings e where e.referrer_id = p_user and e.status <> 'void'
      and not exists (select 1 from diamond_rewards d where d.user_id = p_user and d.task = p_task and d.ref = e.buyer_id::text);
  elsif p_task = 'room_week' then
    if (select coalesce(sum(c.gifts + c.games), 0) from room_contrib c join rooms r on r.id = c.room_id
         where r.owner_id = p_user and c.user_id <> p_user and c.day >= (w0 at time zone 'Asia/Dhaka')::date) >= _dt('room_week_coins') then
      return query select (w0 at time zone 'Asia/Dhaka')::date::text where not exists (select 1 from diamond_rewards d where d.user_id = p_user and d.task = p_task and d.ref = (w0 at time zone 'Asia/Dhaka')::date::text);
    end if;
  end if;
end $$;

-- ---------------------------------------------------------------- 3. premium themes must be owned
create or replace function public._room_theme_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare price bigint;
begin
  if tg_op = 'UPDATE' and new.theme is not distinct from old.theme then return new; end if;
  select t.price into price from room_themes t where t.id = new.theme;
  if price is null then
    if tg_op = 'UPDATE' then new.theme := old.theme; else new.theme := 'majlis'; end if;
    return new;
  end if;
  if price > 0 and not is_admin() and not exists (select 1 from user_themes u where u.user_id = new.owner_id and u.theme_id = new.theme) then
    raise exception 'buy this theme first';
  end if;
  return new;
end $$;
do $$ begin
  create trigger rooms_theme_guard before insert or update of theme on public.rooms for each row execute function public._room_theme_guard();
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------- 4. private chat files and voice notes
alter policy "read chat files" on storage.objects using (
  bucket_id = 'chat-files' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or exists (select 1 from public.direct_messages d where d.media_url = storage.objects.name and (d.sender_id = auth.uid() or d.receiver_id = auth.uid()))
  )
);
alter policy "play voice notes" on storage.objects using (
  bucket_id = 'voice' and (
    (storage.foldername(name))[1] = auth.uid()::text
    or exists (select 1 from public.direct_messages d where d.media_url = storage.objects.name and (d.sender_id = auth.uid() or d.receiver_id = auth.uid()))
    or exists (select 1 from public.room_messages m where m.media_url = storage.objects.name)
  )
);

-- ---------------------------------------------------------------- 5. only the owner prices store items
alter policy store_items_admin on public.store_items using (public.is_super_admin()) with check (public.is_super_admin());

-- ---------------------------------------------------------------- 6. no coin pipes from throw-away accounts
create or replace function public._can_move_coins(p_user uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles p where p.id = p_user and (p.role in ('admin', 'superintendent', 'agent')
    or (p.created_at < now() - interval '7 days' and exists (select 1 from transactions t where t.user_id = p_user and t.coins > 0 and t.kind in ('topup', 'agent_buy', 'store_transfer')))))
$$;
revoke all on function public._can_move_coins(uuid) from public, anon, authenticated;

create or replace function public._coin_pipe_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'luckybag' and not _can_move_coins(new.host_id) then
    raise exception 'Lucky bags can be made by accounts older than 7 days that have bought coins';
  end if;
  return new;
end $$;
do $$ begin
  create trigger room_games_pipe_guard before insert on public.room_games for each row execute function public._coin_pipe_guard();
exception when duplicate_object then null; end $$;

create or replace function public._donation_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'donation_sent' and not _can_move_coins(new.user_id) then
    raise exception 'Reel donations need an account older than 7 days that has bought coins';
  end if;
  return new;
end $$;
do $$ begin
  create trigger transactions_donation_guard before insert on public.transactions for each row when (new.kind = 'donation_sent') execute function public._donation_guard();
exception when duplicate_object then null; end $$;
