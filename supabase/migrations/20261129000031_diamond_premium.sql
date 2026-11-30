-- Diamonds are the premium currency.
-- 1. Premium store items (frames, crowns) are bought with diamonds, not coins.
-- 2. Diamond tasks: a few hard-to-earn ways to get diamonds (reel shares, reel milestones, a full check-in week,
--    weekly gifting, friends who buy, a busy room). Amounts are in app_settings.diamond_tasks.
-- 3. Chat files bucket (photos, files) for direct messages.
-- 4. Room delete.

-- ---------------------------------------------------------------- 1. premium store
alter table public.store_items add column if not exists currency text not null default 'coins';
do $$ begin
  alter table public.store_items add constraint store_items_currency_check check (currency in ('coins', 'diamonds'));
exception when duplicate_object then null; end $$;

insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, currency) values
  ('pframe_inferno',   'frame', 'Inferno Wings',     1600000, 5500000, 0, 21, 'diamonds'),
  ('pframe_celestial', 'frame', 'Celestial Orbit',   1800000, 6000000, 0, 22, 'diamonds'),
  ('pframe_imperial',  'frame', 'Imperial Majesty',  2000000, 6500000, 0, 23, 'diamonds'),
  ('pframe_dragon',    'frame', 'Golden Dragon',     2400000, 8000000, 0, 24, 'diamonds'),
  ('pcrown_tiara',     'crown', 'Diamond Tiara',     1800000, 6000000, 0, 31, 'diamonds'),
  ('pcrown_celestial', 'crown', 'Celestial Crown',   2000000, 6500000, 0, 32, 'diamonds'),
  ('pcrown_dragon',    'crown', 'Dragon Crown',      2200000, 7000000, 0, 33, 'diamonds'),
  ('pcrown_emperor',   'crown', 'Emperor Crown',     2600000, 8500000, 0, 34, 'diamonds')
on conflict (id) do nothing;

create or replace function public.store_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'kind', i.kind, 'name', i.name, 'price_7', i.price_7, 'price_30', i.price_30,
               'min_vip', i.min_vip, 'currency', i.currency, 'expires_at', u.expires_at) order by i.kind, i.sort)
             from store_items i left join user_items u on u.item_id = i.id and u.user_id = auth.uid() where i.active), '[]'::jsonb),
    'frame', (select case when frame_until > now() then frame_id end from profiles where id = auth.uid()),
    'crown', (select case when crown_until > now() then crown_id end from profiles where id = auth.uid()),
    'vip', (select case when vip_until > now() then coalesce(vip_level, 0) else 0 end from profiles where id = auth.uid()),
    'diamonds', (select diamonds from wallets where user_id = auth.uid()))
$$;

create or replace function public.store_buy(p_item text, p_days int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); i store_items; price bigint; w wallets; until timestamptz; p profiles;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into i from store_items where id = p_item and active;
  if not found then raise exception 'item not found'; end if;
  if p_days not in (7, 30) then raise exception 'pick 7 or 30 days'; end if;
  select * into p from profiles where id = me;
  if i.min_vip > 0 and (p.vip_until is null or p.vip_until < now() or coalesce(p.vip_level, 0) < i.min_vip) then
    raise exception 'this item needs VIP %', i.min_vip;
  end if;
  price := case when p_days = 7 then i.price_7 else i.price_30 end;
  select * into w from wallets where user_id = me for update;
  if i.currency = 'diamonds' then
    if w.diamonds < price then raise exception 'not enough diamonds — this is a premium item'; end if;
    w := _wallet_add(me, 0, -price, 'store', p_item, jsonb_build_object('days', p_days, 'currency', 'diamonds'));
  else
    if w.coins < price then raise exception 'insufficient coins'; end if;
    w := _wallet_add(me, -price, 0, 'store', p_item, jsonb_build_object('days', p_days));
  end if;
  insert into user_items(user_id, item_id, expires_at) values (me, p_item, now() + make_interval(days => p_days))
  on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now()) + make_interval(days => p_days), bought_at = now()
  returning expires_at into until;
  if i.kind = 'frame' then update profiles set frame_id = p_item, frame_until = until where id = me;
  else update profiles set crown_id = p_item, crown_until = until where id = me; end if;
  return jsonb_build_object('coins', w.coins, 'diamonds', w.diamonds, 'expires_at', until);
end $$;

-- ---------------------------------------------------------------- 2. diamond tasks
insert into public.app_settings(key, value) values ('diamond_tasks', '{
  "reel_share": 2000, "reel_share_daily": 3,
  "reel_likes_100": 20000, "reel_likes_500": 100000, "reel_likes_1000": 250000,
  "reel_views_10k": 50000,
  "checkin_week": 25000,
  "gifts_week": 30000, "gifts_week_coins": 10000000,
  "invite_buyer": 50000,
  "room_week": 100000, "room_week_coins": 200000000
}'::jsonb) on conflict (key) do nothing;

create table if not exists public.diamond_rewards (
  user_id uuid not null references public.profiles(id) on delete cascade,
  task text not null,
  ref text not null,
  amount bigint not null,
  created_at timestamptz not null default now(),
  primary key (user_id, task, ref)
);
alter table public.diamond_rewards enable row level security;
do $$ begin
  create policy diamond_rewards_read on public.diamond_rewards for select to authenticated using (user_id = auth.uid() or public.is_admin());
exception when duplicate_object then null; end $$;
revoke all on public.diamond_rewards from anon, authenticated;
grant select on public.diamond_rewards to authenticated;

create or replace function public._dt(p_key text) returns bigint language sql stable set search_path = public as $$
  select coalesce((setting_json('diamond_tasks', '{}') ->> p_key)::bigint, 0)
$$;

-- refs that can be claimed right now for one task
create or replace function public._diamond_open(p_user uuid, p_task text)
returns setof text language plpgsql stable security definer set search_path = public as $$
declare w0 timestamptz := _salary_week(now()); lw timestamptz := _salary_week(now()) - interval '7 days'; n int;
begin
  if p_task like 'reel_likes_%' then
    n := substring(p_task from 'reel_likes_(\d+)')::int;
    return query select r.id::text from reels r where r.user_id = p_user and r.likes >= n
      and not exists (select 1 from diamond_rewards d where d.user_id = p_user and d.task = p_task and d.ref = r.id::text);
  elsif p_task = 'reel_views_10k' then
    return query select r.id::text from reels r where r.user_id = p_user and r.views >= 10000
      and not exists (select 1 from diamond_rewards d where d.user_id = p_user and d.task = p_task and d.ref = r.id::text);
  elsif p_task = 'checkin_week' then
    -- the last full week (Sat–Fri) with a check-in every day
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
         where r.owner_id = p_user and c.day >= (w0 at time zone 'Asia/Dhaka')::date) >= _dt('room_week_coins') then
      return query select (w0 at time zone 'Asia/Dhaka')::date::text where not exists (select 1 from diamond_rewards d where d.user_id = p_user and d.task = p_task and d.ref = (w0 at time zone 'Asia/Dhaka')::date::text);
    end if;
  end if;
end $$;

create or replace function public.diamond_tasks()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); w0 timestamptz := _salary_week(now()); out jsonb := '[]'; t text; open_n int;
        shares_today int; gifts bigint; roomt bigint; checkins int;
begin
  if me is null then raise exception 'sign in first'; end if;
  select count(*) into shares_today from diamond_rewards where user_id = me and task = 'reel_share' and created_at >= date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka';
  select coalesce(sum(-coins), 0) into gifts from transactions where user_id = me and kind = 'gift_sent' and created_at >= w0;
  select coalesce(sum(c.gifts + c.games), 0) into roomt from room_contrib c join rooms r on r.id = c.room_id where r.owner_id = me and c.day >= (w0 at time zone 'Asia/Dhaka')::date;
  select count(*) into checkins from daily_checkins where user_id = me and day >= (w0 at time zone 'Asia/Dhaka')::date;
  out := jsonb_build_array(
    jsonb_build_object('task', 'reel_share', 'title', 'Share a reel', 'sub', 'Share any reel with a friend — up to ' || _dt('reel_share_daily') || ' a day',
      'amount', _dt('reel_share'), 'open', 0, 'progress', shares_today, 'goal', _dt('reel_share_daily'), 'auto', true),
    jsonb_build_object('task', 'reel_likes_100', 'title', 'Reel with 100 likes', 'sub', 'For each of your reels that reaches 100 likes', 'amount', _dt('reel_likes_100')),
    jsonb_build_object('task', 'reel_likes_500', 'title', 'Reel with 500 likes', 'sub', 'For each of your reels that reaches 500 likes', 'amount', _dt('reel_likes_500')),
    jsonb_build_object('task', 'reel_likes_1000', 'title', 'Reel with 1,000 likes', 'sub', 'For each of your reels that reaches 1,000 likes', 'amount', _dt('reel_likes_1000')),
    jsonb_build_object('task', 'reel_views_10k', 'title', 'Reel with 10K views', 'sub', 'For each of your reels watched 10,000 times', 'amount', _dt('reel_views_10k')),
    jsonb_build_object('task', 'checkin_week', 'title', 'Perfect week', 'sub', 'Collect the daily reward all 7 days of a week (Sat–Fri)', 'amount', _dt('checkin_week'), 'progress', checkins, 'goal', 7),
    jsonb_build_object('task', 'gifts_week', 'title', 'Generous week', 'sub', 'Send gifts worth ' || _dt('gifts_week_coins') || ' coins this week', 'amount', _dt('gifts_week'), 'progress', gifts, 'goal', _dt('gifts_week_coins')),
    jsonb_build_object('task', 'invite_buyer', 'title', 'Friend who buys', 'sub', 'For each friend you invited who buys coins', 'amount', _dt('invite_buyer')),
    jsonb_build_object('task', 'room_week', 'title', 'Busy room', 'sub', 'Your room gets ' || _dt('room_week_coins') || ' coins of gifts and games this week', 'amount', _dt('room_week'), 'progress', roomt, 'goal', _dt('room_week_coins')));
  -- how many of each can be claimed now
  select jsonb_agg(x || jsonb_build_object('open', case when x->>'task' = 'reel_share' then 0 else (select count(*) from _diamond_open(me, x->>'task')) end))
    into out from jsonb_array_elements(out) x;
  return jsonb_build_object('tasks', out,
    'earned', (select coalesce(sum(amount), 0) from diamond_rewards where user_id = me),
    'diamonds', (select diamonds from wallets where user_id = me));
end $$;

create or replace function public.diamond_claim(p_task text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); r text; amt bigint := _dt(p_task); total bigint := 0; w wallets;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if amt <= 0 or p_task = 'reel_share' then raise exception 'nothing to claim'; end if;
  for r in select * from _diamond_open(me, p_task) loop
    insert into diamond_rewards(user_id, task, ref, amount) values (me, p_task, r, amt) on conflict do nothing;
    if found then total := total + amt; end if;
  end loop;
  if total = 0 then raise exception 'nothing to claim yet'; end if;
  w := _wallet_add(me, 0, total, 'diamond_task', p_task, '{}');
  return jsonb_build_object('diamonds', w.diamonds, 'earned', total);
end $$;

-- called after the share sheet: once per reel, a few a day
create or replace function public.reel_shared(p_reel uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); today int; amt bigint := _dt('reel_share'); w wallets;
begin
  if me is null or not active_user(me) then return jsonb_build_object('earned', 0); end if;
  if not exists (select 1 from reels where id = p_reel) then return jsonb_build_object('earned', 0); end if;
  select count(*) into today from diamond_rewards where user_id = me and task = 'reel_share'
     and created_at >= date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka';
  if today >= _dt('reel_share_daily') then return jsonb_build_object('earned', 0, 'reason', 'daily limit'); end if;
  insert into diamond_rewards(user_id, task, ref, amount) values (me, 'reel_share', p_reel::text, amt) on conflict do nothing;
  if not found then return jsonb_build_object('earned', 0, 'reason', 'already shared'); end if;
  w := _wallet_add(me, 0, amt, 'diamond_task', 'reel_share', jsonb_build_object('reel', p_reel));
  return jsonb_build_object('earned', amt, 'diamonds', w.diamonds);
end $$;

revoke all on function public._diamond_open(uuid, text), public._dt(text) from public, anon, authenticated;
revoke all on function public.diamond_tasks(), public.diamond_claim(text), public.reel_shared(uuid) from public, anon;
grant execute on function public.diamond_tasks(), public.diamond_claim(text), public.reel_shared(uuid) to authenticated;

-- ---------------------------------------------------------------- 3. chat files (photos and files in direct messages)
insert into storage.buckets (id, name, public, file_size_limit)
values ('chat-files', 'chat-files', false, 26214400)
on conflict (id) do nothing;
do $$ begin
  create policy "upload chat files" on storage.objects for insert to authenticated
    with check (bucket_id = 'chat-files' and (storage.foldername(name))[1] = auth.uid()::text);
exception when duplicate_object then null; end $$;
do $$ begin
  create policy "read chat files" on storage.objects for select to authenticated using (bucket_id = 'chat-files');
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------- 4. room delete
alter table public.rooms add column if not exists deleted_at timestamptz;

create or replace function public.delete_room(p_room bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  update rooms set status = 'closed', listeners = 0, featured = false, deleted_at = now()
   where id = p_room and (owner_id = auth.uid() or is_admin()) and deleted_at is null;
  if not found then raise exception 'only the owner can delete this room'; end if;
  update room_seats set user_id = null where room_id = p_room;
  update mic_requests set status = 'cancelled', answered_at = now() where room_id = p_room and status = 'pending';
  insert into room_messages(room_id, user_id, kind, body) values (p_room, auth.uid(), 'system', 'This room was deleted');
  perform _audit('room_deleted', p_room::text, '{}');
end $$;
revoke all on function public.delete_room(bigint) from public, anon;
grant execute on function public.delete_room(bigint) to authenticated;

create or replace function public.reopen_room(p_room bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from rooms where owner_id = auth.uid() and status = 'open') then raise exception 'you already have an open room'; end if;
  update rooms set status = 'open' where id = p_room and owner_id = auth.uid() and status = 'closed' and deleted_at is null;
  if not found then raise exception 'room cannot be reopened'; end if;
  update room_seats set user_id = auth.uid() where room_id = p_room and seat = 0;
end $$;
