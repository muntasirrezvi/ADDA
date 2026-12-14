-- Staff roles, top to bottom:
--   Owner (Super Admin) > Admin > Superintendent (Manager) > BD > Moderator > Agent > Host > User
-- Every staff action on another person now checks rank: you can only act on people below you.
-- Coins can only be created by the owner. Money, ID photos and phone numbers are for Admin/Superintendent only.

-- rank of a person (owner on top)
create or replace function public._rank(p_user uuid) returns int
language sql stable security definer set search_path = public as $$
  select coalesce((select case when is_owner and role = 'admin' then 9 else
    case role::text when 'admin' then 7 when 'superintendent' then 6 when 'bd' then 5 when 'moderator' then 4
                    when 'agent' then 2 when 'host' then 1 else 0 end end
    from profiles where id = p_user), 0)
$$;
create or replace function public._role_rank(p_role text) returns int
language sql immutable as $$
  select case p_role when 'admin' then 7 when 'superintendent' then 6 when 'bd' then 5 when 'moderator' then 4
                     when 'agent' then 2 when 'host' then 1 else 0 end
$$;
revoke execute on function public._rank(uuid) from public, anon;
grant execute on function public._rank(uuid) to authenticated;

-- staff = people who can use the management tools (BD has moderator powers)
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role in ('admin', 'superintendent', 'bd', 'moderator'))
$$;
create or replace function public.is_bd() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role in ('admin', 'superintendent', 'bd'))
$$;
grant execute on function public.is_bd() to authenticated;

create or replace function public._mask_phone(p text) returns text
language sql immutable as $$
  select case when p is null or length(p) < 5 then p else repeat('•', length(p) - 3) || right(p, 3) end
$$;

-- who may give which role (and to whom)
create or replace function public.admin_set_role(p_user uuid, p_role user_role)
returns void language plpgsql security definer set search_path = public as $$
declare cur public.user_role; owner_ boolean; me int := _rank(auth.uid()); my_role text;
begin
  select role::text into my_role from profiles where id = auth.uid();
  select role, is_owner into cur, owner_ from profiles where id = p_user;
  if not found then raise exception 'user not found'; end if;
  if owner_ then raise exception 'the owner''s role cannot be changed'; end if;
  if p_user = auth.uid() then raise exception 'you cannot change your own role'; end if;
  if p_role = cur then return; end if;
  if cur = 'admin' or p_role = 'admin' then
    if not is_owner() then raise exception 'only the owner can make or remove admins'; end if;
  elsif my_role = 'bd' then
    -- BD brings new hosts: can turn a normal user into a host (salary still needs approval)
    if not (cur = 'user' and p_role = 'host') then raise exception 'a BD can only make a user a host'; end if;
  elsif me < 6 then
    raise exception 'only the owner, an admin or a superintendent can change roles';
  elsif _role_rank(cur::text) >= me or _role_rank(p_role::text) >= me then
    raise exception 'you can only give or change roles below your own level';
  end if;
  update profiles set role = p_role where id = p_user;
  if p_role = 'agent' then insert into agent_stock(agent_id) values (p_user) on conflict do nothing; end if;
  if p_role = 'host' then insert into hosts(user_id) values (p_user) on conflict do nothing; end if;
  perform _audit('set_role', p_user::text, jsonb_build_object('role', p_role, 'was', cur));
  perform _notify(p_user, 'Your role: ' || case p_role::text when 'superintendent' then 'Manager' when 'bd' then 'BD' else initcap(p_role::text) end,
    case when p_role = 'user' then 'You are a normal member now.' else 'Your new badge shows on your profile.' end, jsonb_build_object('type', 'profile'));
end $$;


create or replace function public.admin_ban(p_user uuid, p_days int, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare target text; me text; owner_ boolean;
begin
  if not is_admin() then raise exception 'admins only'; end if;
  select role::text, is_owner into target, owner_ from profiles where id = p_user;
  select role::text into me from profiles where id = auth.uid();
  if p_user = auth.uid() then raise exception 'you cannot ban yourself'; end if;
  if owner_ then raise exception 'the owner cannot be banned'; end if;
  if not is_owner() and _rank(p_user) >= _rank(auth.uid()) then raise exception 'you can only restrict people below your level'; end if;
  update profiles set banned_until = case when p_days <= 0 then null else now() + make_interval(days => p_days) end where id = p_user;
  if p_days > 0 then
    update room_seats set user_id = null where user_id = p_user;
    perform _notify(p_user, 'Account restricted', 'Your account is restricted for ' || p_days || ' days. Reason: ' || coalesce(p_reason, 'community rules'), '{}');
  end if;
  perform _audit(case when p_days <= 0 then 'unban' else 'ban' end, p_user::text, jsonb_build_object('days', p_days, 'reason', p_reason));
end $$;

create or replace function public.admin_official_give(p_user uuid, p_item text default 'frame_official', p_days int default 3650, p_wear boolean default true)
returns jsonb language plpgsql security definer set search_path = public as $$
declare until timestamptz; who text;
begin
  if not is_admin() then raise exception 'only staff can give official frames'; end if;
  if not is_owner() and _rank(p_user) >= _rank(auth.uid()) then raise exception 'you can only give frames to people below your level'; end if;
  if p_item not in ('frame_official', 'frame_high_roller', 'frame_super_admin') then raise exception 'not an official frame'; end if;
  if p_item = 'frame_super_admin' and not is_owner() then raise exception 'only the Super Admin can give the Super Admin frame'; end if;
  if p_days is null or p_days < 1 or p_days > 3650 then raise exception 'pick 1 to 3650 days'; end if;
  if not exists (select 1 from profiles where id = p_user) then raise exception 'user not found'; end if;
  insert into user_items(user_id, item_id, expires_at) values (p_user, p_item, now() + make_interval(days => p_days))
  on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now()) + make_interval(days => p_days)
  returning expires_at into until;
  if p_item in ('frame_official', 'frame_super_admin') then update profiles set official = true where id = p_user; end if;
  if p_wear then perform _store_wear(p_user, 'frame', p_item, until); end if;
  select username into who from profiles where id = auth.uid();
  perform _notify(p_user, 'You are now Official ✨', format('%s gave you the %s frame. Find it in Store → Frames.',
                  coalesce(who, 'Adda'), (select name from store_items where id = p_item)),
                  jsonb_build_object('type', 'store_gift', 'item', p_item, 'kind', 'frame'));
  perform _audit('official_give', p_user::text, jsonb_build_object('item', p_item, 'days', p_days, 'until', until));
  return jsonb_build_object('ok', true, 'expires_at', until);
end $$;

create or replace function public.admin_official_remove(p_user uuid, p_item text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'only staff can remove official frames'; end if;
  if not is_owner() and _rank(p_user) >= _rank(auth.uid()) then raise exception 'you can only change people below your level'; end if;
  if p_item is not null and p_item not in ('frame_official', 'frame_high_roller', 'frame_super_admin') then raise exception 'not an official frame'; end if;
  if (p_item = 'frame_super_admin' or p_item is null) and not is_owner()
     and exists (select 1 from user_items where user_id = p_user and item_id = 'frame_super_admin' and expires_at > now()) then
    if p_item = 'frame_super_admin' then raise exception 'only the Super Admin can remove the Super Admin frame'; end if;
  end if;
  update user_items set expires_at = now()
   where user_id = p_user and expires_at > now()
     and item_id in ('frame_official', 'frame_high_roller', 'frame_super_admin')
     and (p_item is null or item_id = p_item)
     and (item_id <> 'frame_super_admin' or is_owner());
  update profiles set frame_id = null, frame_until = null
   where id = p_user and frame_id in ('frame_official', 'frame_high_roller', 'frame_super_admin')
     and not exists (select 1 from user_items where user_id = p_user and item_id = frame_id and expires_at > now());
  update profiles set official = false
   where id = p_user and not exists (select 1 from user_items where user_id = p_user and item_id in ('frame_official', 'frame_super_admin') and expires_at > now());
  perform _audit('official_remove', p_user::text, jsonb_build_object('item', p_item));
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.admin_add_agent_stock(p_agent uuid, p_coins bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_owner() then raise exception 'only the owner can create or remove coins'; end if;
  insert into agent_stock(agent_id, coins) values (p_agent, p_coins)
    on conflict (agent_id) do update set coins = agent_stock.coins + p_coins;
  perform _audit('agent_stock', p_agent::text, jsonb_build_object('coins', p_coins));
end $$;

create or replace function public.admin_adjust_coins(p_user uuid, p_delta bigint, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare w wallets;
begin
  if not is_owner() then raise exception 'only the owner can create or remove coins'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'a reason is required'; end if;
  select * into w from wallets where user_id = p_user for update;
  if w.coins + p_delta < 0 then raise exception 'balance would go below zero'; end if;
  w := _wallet_add(p_user, p_delta, 0, 'admin_adjust', p_reason, jsonb_build_object('by', auth.uid()));
  perform _audit('adjust_coins', p_user::text, jsonb_build_object('delta', p_delta, 'reason', p_reason));
  return jsonb_build_object('coins', w.coins);
end $$;

create or replace function public.admin_grant(p_user uuid, p_coins bigint, p_diamonds bigint, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare w wallets;
begin
  if not is_owner() then raise exception 'only the owner can create or remove coins'; end if;
  if coalesce(p_coins, 0) = 0 and coalesce(p_diamonds, 0) = 0 then raise exception 'enter an amount'; end if;
  select * into w from wallets where user_id = p_user for update;
  if not found then raise exception 'user not found'; end if;
  if w.coins + coalesce(p_coins, 0) < 0 or w.diamonds + coalesce(p_diamonds, 0) < 0 then raise exception 'balance would go below zero'; end if;
  w := _wallet_add(p_user, coalesce(p_coins, 0), coalesce(p_diamonds, 0), 'admin_grant', nullif(p_reason, ''), jsonb_build_object('by', auth.uid()));
  insert into coin_transfers(from_id, to_id, coins, diamonds, kind, note) values (auth.uid(), p_user, coalesce(p_coins, 0), coalesce(p_diamonds, 0), 'admin', p_reason);
  if coalesce(p_coins, 0) > 0 or coalesce(p_diamonds, 0) > 0 then
    perform _notify(p_user, 'Gift from Adda 🎁',
      concat_ws(' and ', case when p_coins > 0 then p_coins || ' coins' end, case when p_diamonds > 0 then p_diamonds || ' diamonds' end) || ' added to your wallet',
      jsonb_build_object('type', 'wallet'));
  end if;
  perform _audit('grant', p_user::text, jsonb_build_object('coins', p_coins, 'diamonds', p_diamonds, 'reason', p_reason));
  return jsonb_build_object('coins', w.coins, 'diamonds', w.diamonds);
end $$;

create or replace function public.admin_level_reward_set(p_kind text, p_level int, p_coins bigint, p_vip int, p_vip_days int, p_items jsonb, p_theme text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not is_owner() then raise exception 'only the owner can change level rewards'; end if;
  if p_kind not in ('level', 'wealth') or p_level < 1 then raise exception 'bad level'; end if;
  insert into level_rewards(kind, level, coins, vip, vip_days, items, theme)
  values (p_kind, p_level, greatest(coalesce(p_coins, 0), 0), coalesce(p_vip, 0), coalesce(p_vip_days, 0), coalesce(p_items, '[]'), nullif(p_theme, ''))
  on conflict (kind, level) do update set coins = excluded.coins, vip = excluded.vip, vip_days = excluded.vip_days, items = excluded.items, theme = excluded.theme;
  insert into audit_log(actor_id, action, target, meta) values (auth.uid(), 'level_reward_set', p_kind || ':' || p_level, jsonb_build_object('coins', p_coins, 'items', p_items));
end $$;

create or replace function public.admin_archive_users(p_ids uuid[] default null, p_on boolean default true, p_tests boolean default false)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not is_super_admin() then raise exception 'admins only'; end if;
  update profiles p set archived_at = case when p_on then coalesce(p.archived_at, now()) end
   where (p_ids is not null and p.id = any(p_ids))
      or (p_tests and exists (select 1 from auth.users u where u.id = p.id and u.email ilike '%@adda-test.dev'));
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function public.admin_set_public_id(p_user uuid, p_new bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare old bigint;
begin
  if not is_super_admin() then raise exception 'admins only'; end if;
  if not is_owner() and p_user <> auth.uid() and _rank(p_user) >= _rank(auth.uid()) then raise exception 'you can only change people below your level'; end if;
  if p_new is null or p_new < 1 or p_new > 9999999999 then raise exception 'pick an ID from 1 to 9999999999'; end if;
  if exists (select 1 from profiles where id = p_user and is_owner) and not is_owner() then raise exception 'only the owner can change the owner''s ID'; end if;
  if exists (select 1 from profiles where public_id = p_new and id <> p_user) then raise exception 'ID % is already taken', p_new; end if;
  select public_id into old from profiles where id = p_user for update;
  if not found then raise exception 'user not found'; end if;
  update profiles set public_id = p_new where id = p_user;
  perform _audit('set_public_id', p_user::text, jsonb_build_object('from', old, 'to', p_new));
  if p_user <> auth.uid() then
    perform _notify(p_user, 'Your new ID: ' || p_new || ' ✨', 'Your Adda ID was changed from ' || old || ' to ' || p_new || '.', jsonb_build_object('type', 'profile'));
  end if;
  return jsonb_build_object('ok', true, 'from', old, 'to', p_new);
end $$;

create or replace function public.admin_host_salaries(p_week timestamptz default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare w0 timestamptz := _salary_week(coalesce(p_week, now() - interval '7 days')); d0 date; rows jsonb;
begin
  if not is_finance() then raise exception 'admin or superintendent only'; end if;
  d0 := (w0 at time zone 'Asia/Dhaka')::date;
  select coalesce(jsonb_agg(r order by (r->>'coins')::bigint desc, (r->>'gifts')::bigint desc), '[]'::jsonb) into rows from (
    select _host_calc(u, w0) || jsonb_build_object('user_id', u, 'username', p.username, 'public_id', p.public_id,
             'paid', exists (select 1 from host_salaries s where s.user_id = u and s.week_start = w0)) r
      from (select receiver_id u from gift_events where created_at >= w0 and created_at < w0 + interval '7 days' and receiver_id is not null
            union select user_id from host_mic_daily where day >= d0 and day < d0 + 7) x
      join profiles p on p.id = x.u
  ) y where (r->>'gifts')::bigint > 0 or (r->>'valid_days')::int > 0;
  return jsonb_build_object('week_start', w0, 'week_end', w0 + interval '7 days', 'finished', w0 + interval '7 days' <= now(),
    'rows', rows, 'total_coins', (select coalesce(sum((e->>'coins')::bigint), 0) from jsonb_array_elements(rows) e));
end $$;

create or replace function public.agent_overview()
returns table (agent_id uuid, username text, public_id bigint, display_name text, coins bigint, accepts_topups boolean,
               waiting bigint, approved_today bigint, coins_today bigint)
language sql stable security definer set search_path = public as $$
  select s.agent_id, p.username, p.public_id, s.display_name, s.coins, s.accepts_topups,
    (select count(*) from topup_orders t where t.agent_id = s.agent_id and t.status = 'submitted'),
    (select count(*) from topup_orders t where t.agent_id = s.agent_id and t.status = 'approved' and t.handled_at::date = current_date),
    (select coalesce(sum(t.coins), 0) from topup_orders t where t.agent_id = s.agent_id and t.status = 'approved' and t.handled_at::date = current_date)::bigint
  from agent_stock s join profiles p on p.id = s.agent_id
  where is_finance() or s.agent_id = auth.uid()
  order by s.accepts_topups desc, p.username
$$;

create or replace function public.admin_review_verification(p_id bigint, p_approve boolean, p_note text default null)
returns void language plpgsql security definer set search_path = public as $$
declare v verifications;
begin
  if not is_finance() then raise exception 'admin or superintendent only'; end if;
  select * into v from verifications where id = p_id;
  if v.user_id = auth.uid() then raise exception 'you cannot review your own ID'; end if;
  if p_approve and not is_super_admin() and (exists (select 1 from profiles where id = v.user_id and referred_by = auth.uid()) or _same_phone(auth.uid(), v.user_id)) then
    raise exception 'this person is linked to you — ask the owner';
  end if;
  update verifications set status = case when p_approve then 'approved' else 'rejected' end, note = p_note, reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_id and status = 'pending' returning * into v;
  if not found then raise exception 'not pending'; end if;
  if p_approve then update profiles set verified = true where id = v.user_id; end if;
  perform _notify(v.user_id, case when p_approve then 'You are verified' else 'Verification not approved' end,
    case when p_approve then 'You can now receive payouts and referral commission.' else coalesce(p_note, 'Please upload clearer photos and try again.') end, '{}');
  perform _audit('review_verification', p_id::text, jsonb_build_object('approve', p_approve));
end $$;

create or replace function public.admin_find_users(p_q text default '', p_limit int default 50)
returns table (id uuid, public_id bigint, username text, email text, phone text, role public.user_role, coins bigint, diamonds bigint,
               lifetime_usd numeric, wealth_level int, verified boolean, banned_until timestamptz, deleted_at timestamptz, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'admins only'; end if;
  return query
  select p.id, p.public_id, p.username, case when is_owner() then pp.email else _mask_email(pp.email) end, case when is_finance() then pp.phone else _mask_phone(pp.phone) end, p.role, w.coins, w.diamonds, p.lifetime_usd, p.wealth_level, p.verified, p.banned_until, p.deleted_at, p.created_at
    from profiles p left join profile_private pp on pp.user_id = p.id left join wallets w on w.user_id = p.id
   where p_q = '' or p.username ilike '%' || p_q || '%' or (is_owner() and pp.email ilike '%' || p_q || '%') or pp.phone ilike '%' || p_q || '%' or p.public_id::text = p_q
   order by p.created_at desc limit least(p_limit, 200);
end $$;

create or replace function public.admin_list_users(p_q text default '', p_archived boolean default false, p_sort text default 'name', p_offset int default 0, p_limit int default 50)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare tot bigint; rows jsonb;
begin
  if not is_admin() then raise exception 'admins only'; end if;
  with f as (
    select p.*, pp.email, case when is_finance() then pp.phone else _mask_phone(pp.phone) end phone, w.coins, w.diamonds
      from profiles p left join profile_private pp on pp.user_id = p.id left join wallets w on w.user_id = p.id
     where (p.archived_at is not null) = p_archived
       and (coalesce(p_q, '') = '' or p.username ilike '%' || p_q || '%' or (is_owner() and pp.email ilike '%' || p_q || '%')
            or pp.phone ilike '%' || p_q || '%' or p.public_id::text = p_q)
  )
  select (select count(*) from f),
         coalesce((select jsonb_agg(jsonb_build_object(
            'id', id, 'public_id', public_id, 'username', username,
            'email', case when is_owner() then email else _mask_email(email) end, 'phone', phone, 'role', role,
            'coins', coins, 'diamonds', diamonds, 'lifetime_usd', lifetime_usd, 'wealth_level', wealth_level, 'verified', verified,
            'banned_until', banned_until, 'deleted_at', deleted_at, 'created_at', created_at, 'archived_at', archived_at) order by rn)
           from (select f.*, row_number() over (order by case when p_sort = 'new' then null else lower(f.username) end, f.created_at desc) rn
                   from f order by rn offset greatest(p_offset, 0) limit least(greatest(p_limit, 1), 200)) t), '[]'::jsonb)
    into tot, rows;
  return jsonb_build_object('total', tot, 'rows', rows,
    'active', (select count(*) from profiles where archived_at is null),
    'archived', (select count(*) from profiles where archived_at is not null));
end $$;

create or replace function public.admin_user_detail(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare a jsonb;
begin
  if not is_admin() then raise exception 'admins only'; end if;
  select to_jsonb(u) into a from auth.users u where u.id = p_user;
  return jsonb_build_object(
    'profile', (select to_jsonb(p) from profiles p where p.id = p_user),
    'private', (select (to_jsonb(v) - 'user_id') || case when is_owner() then '{}'::jsonb else jsonb_build_object('email', _mask_email(v.email)) end
                  || case when is_finance() then '{}'::jsonb else jsonb_build_object('phone', _mask_phone(v.phone)) end from profile_private v where v.user_id = p_user),
    'auth', jsonb_build_object('email', case when is_owner() then a->'email' else to_jsonb(_mask_email(a->>'email')) end, 'phone', case when is_finance() then a->'phone' else to_jsonb(_mask_phone(a->>'phone')) end, 'created_at', a->'created_at',
                               'last_sign_in_at', a->'last_sign_in_at', 'email_confirmed_at', a->'email_confirmed_at',
                               'phone_confirmed_at', a->'phone_confirmed_at', 'providers', a->'raw_app_meta_data'->'providers',
                               'signup_data', case when is_owner() then a->'raw_user_meta_data' else (a->'raw_user_meta_data') - 'email' end),
    'wallet', (select to_jsonb(w) - 'user_id' from wallets w where w.user_id = p_user),
    'stats', jsonb_build_object(
      'followers', (select count(*) from user_follows where followee_id = p_user),
      'following', (select count(*) from user_follows where follower_id = p_user),
      'rooms_owned', (select count(*) from rooms where owner_id = p_user),
      'rooms_joined', (select count(*) from room_members where user_id = p_user),
      'gifts_sent_coins', (select coalesce(sum(total), 0) from gift_events where sender_id = p_user),
      'gifts_received_coins', (select coalesce(sum(total), 0) from gift_events where receiver_id = p_user),
      'game_bets', (select coalesce(sum(bet), 0) from game_plays where user_id = p_user),
      'game_payouts', (select coalesce(sum(payout), 0) from game_plays where user_id = p_user),
      'topups_coins', (select coalesce(sum(coins), 0) from topup_orders where user_id = p_user and status = 'approved'),
      'payments_paid', (select count(*) from payments where user_id = p_user and status = 'paid'),
      'withdrawn_usd', (select coalesce(sum(amount_usd), 0) from payouts where user_id = p_user and status = 'paid'),
      'reports_against', (select count(*) from reports where target_user = p_user),
      'messages_sent', (select count(*) from room_messages where user_id = p_user),
      'reels', (select count(*) from reels where user_id = p_user)),
    'devices', (select coalesce(jsonb_agg(jsonb_build_object('platform', platform, 'updated_at', updated_at) order by updated_at desc), '[]') from devices where user_id = p_user),
    'verifications', case when is_finance() then (select coalesce(jsonb_agg(to_jsonb(v) order by v.id desc), '[]') from verifications v where v.user_id = p_user) else '[]'::jsonb end,
    'rooms', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'status', status, 'listeners', listeners, 'created_at', created_at) order by id desc), '[]') from rooms where owner_id = p_user),
    'joined', (select coalesce(jsonb_agg(x order by x.joined_at desc), '[]') from (
                 select r.id, r.name, m.role, m.joined_at from room_members m join rooms r on r.id = m.room_id where m.user_id = p_user order by m.joined_at desc limit 30) x),
    'transactions', (select coalesce(jsonb_agg(t order by t.id desc), '[]') from (
                 select id, kind, coins, diamonds, ref, created_at from transactions where user_id = p_user order by id desc limit 60) t),
    'gifts_sent', (select coalesce(jsonb_agg(g order by g.created_at desc), '[]') from (
                 select ge.created_at, ge.total, ge.qty, gf.name gift, pr.username other, ge.room_id from gift_events ge
                   left join gifts gf on gf.id = ge.gift_id left join profiles pr on pr.id = ge.receiver_id
                  where ge.sender_id = p_user order by ge.created_at desc limit 30) g),
    'gifts_received', (select coalesce(jsonb_agg(g order by g.created_at desc), '[]') from (
                 select ge.created_at, ge.total, ge.qty, gf.name gift, pr.username other, ge.room_id from gift_events ge
                   left join gifts gf on gf.id = ge.gift_id left join profiles pr on pr.id = ge.sender_id
                  where ge.receiver_id = p_user order by ge.created_at desc limit 30) g),
    'games', (select coalesce(jsonb_agg(g order by g.id desc), '[]') from (
                 select id, game, bet, payout, room_id, created_at from game_plays where user_id = p_user order by id desc limit 40) g),
    'party_games', (select coalesce(jsonb_agg(g order by g.id desc), '[]') from (
                 select id, kind, status, stake, room_id, winner = p_user as won, created_at from room_games
                  where p_user = any(players) or host_id = p_user order by id desc limit 30) g),
    'topups', case when is_finance() then (select coalesce(jsonb_agg(t order by t.created_at desc), '[]') from (
                 select id, coins, amount, currency, method, status, trx_id, sender_number, created_at from topup_orders
                  where user_id = p_user order by created_at desc limit 30) t) else '[]'::jsonb end,
    'payments', case when is_finance() then (select coalesce(jsonb_agg(t order by t.created_at desc), '[]') from (
                 select id, provider, amount, currency, coins, status, created_at from payments where user_id = p_user order by created_at desc limit 30) t) else '[]'::jsonb end,
    'payouts', case when is_finance() then (select coalesce(jsonb_agg(to_jsonb(p) order by p.id desc), '[]') from payouts p where p.user_id = p_user) else '[]'::jsonb end,
    'checkins', (select coalesce(jsonb_agg(c order by c.day desc), '[]') from (
                 select day, reward, streak_day from daily_checkins where user_id = p_user order by day desc limit 30) c),
    'reports_against', (select coalesce(jsonb_agg(r order by r.id desc), '[]') from (
                 select r.id, r.reason, r.details, r.status, r.created_at, pr.username reporter from reports r
                   left join profiles pr on pr.id = r.reporter_id where r.target_user = p_user order by r.id desc limit 30) r),
    'reports_made', (select coalesce(jsonb_agg(r order by r.id desc), '[]') from (
                 select r.id, r.reason, r.status, r.created_at, pr.username target from reports r
                   left join profiles pr on pr.id = r.target_user where r.reporter_id = p_user order by r.id desc limit 30) r),
    'avatars', (select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc), '[]') from (select * from ai_avatars where user_id = p_user order by id desc limit 12) x),
    'audit', (select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc), '[]') from (select * from audit_log where target = p_user::text order by id desc limit 30) x)
  );
end $$;

create or replace function public.admin_staff()
returns jsonb language sql stable security definer set search_path = public as $$
  select case when not is_admin() then '[]'::jsonb else coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'public_id', p.public_id,
           'username', p.username, 'role', p.role, 'avatar_url', p.avatar_url, 'created_at', p.created_at) order by
           array_position(array['admin','superintendent','bd','moderator','agent','host']::text[], p.role::text), p.username)
     from profiles p where p.role in ('admin', 'superintendent', 'bd', 'moderator', 'agent', 'host') and p.deleted_at is null), '[]'::jsonb) end
$$;

create or replace function public._can_dm(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select a is not null and b is not null and (
       exists (select 1 from profiles where id in (a, b) and role in ('admin', 'superintendent', 'bd', 'moderator', 'agent'))
    or (exists (select 1 from user_follows where follower_id = a and followee_id = b)
        and exists (select 1 from user_follows where follower_id = b and followee_id = a))
    or exists (select 1 from relationships where status = 'accepted' and ((from_id = a and to_id = b) or (from_id = b and to_id = a)))
    or exists (select 1 from dm_requests where status = 'accepted' and ((from_id = a and to_id = b) or (from_id = b and to_id = a)))
    or exists (select 1 from direct_messages where kind in ('text', 'voice')
                 and least(sender_id, receiver_id) = least(a, b) and greatest(sender_id, receiver_id) = greatest(a, b)
                 and created_at < coalesce((setting('dm_friends_from') #>> '{}')::timestamptz, now())))
$$;


-- private data: phone/email table, ID photos, host pay only for Admin/Superintendent
alter policy private_read on public.profile_private using (user_id = auth.uid() or is_finance());
alter policy verif_read on public.verifications using (user_id = auth.uid() or is_finance());
alter policy host_salaries_own on public.host_salaries using (user_id = auth.uid() or is_finance());
alter policy host_mic_own on public.host_mic_daily using (user_id = auth.uid() or is_finance());

-- BD work: people each BD brought in (by their referral code), and what they recharged
create or replace function public.bd_report(p_days int default 30)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare since timestamptz := now() - make_interval(days => greatest(1, least(coalesce(p_days, 30), 365)));
begin
  if not is_bd() then raise exception 'BD, superintendent or admin only'; end if;
  return coalesce((select jsonb_agg(r order by (r->>'recharge_coins')::bigint desc, (r->>'people')::int desc) from (
    select jsonb_build_object('id', b.id, 'username', b.username, 'public_id', b.public_id, 'role', b.role,
      'people', (select count(*) from profiles x where x.referred_by = b.id and x.deleted_at is null),
      'new_people', (select count(*) from profiles x where x.referred_by = b.id and x.created_at >= since),
      'hosts', (select count(*) from profiles x where x.referred_by = b.id and x.role = 'host'),
      'agents', (select count(*) from profiles x where x.referred_by = b.id and x.role = 'agent'),
      'recharge_coins', (select coalesce(sum(t.coins), 0) from transactions t join profiles x on x.id = t.user_id
                          where x.referred_by = b.id and t.coins > 0 and t.kind in ('topup', 'agent_buy', 'store_transfer') and t.created_at >= since),
      'payers', (select count(distinct t.user_id) from transactions t join profiles x on x.id = t.user_id
                  where x.referred_by = b.id and t.coins > 0 and t.kind in ('topup', 'agent_buy', 'store_transfer') and t.created_at >= since)) r
    from profiles b
   where b.role = 'bd' and (is_finance() or b.id = auth.uid())) y), '[]'::jsonb);
end $$;

create or replace function public.bd_people(p_bd uuid default null, p_days int default 30)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare who uuid := coalesce(p_bd, auth.uid()); since timestamptz := now() - make_interval(days => greatest(1, least(coalesce(p_days, 30), 365)));
begin
  if not is_bd() then raise exception 'BD, superintendent or admin only'; end if;
  if who <> auth.uid() and not is_finance() then raise exception 'you can only see your own people'; end if;
  return coalesce((select jsonb_agg(r order by (r->>'recharge_coins')::bigint desc, r->>'joined' desc) from (
    select jsonb_build_object('id', x.id, 'username', x.username, 'public_id', x.public_id, 'role', x.role, 'joined', x.created_at,
      'recharge_coins', (select coalesce(sum(t.coins), 0) from transactions t
                          where t.user_id = x.id and t.coins > 0 and t.kind in ('topup', 'agent_buy', 'store_transfer') and t.created_at >= since)) r
    from profiles x where x.referred_by = who and x.deleted_at is null limit 500) y), '[]'::jsonb);
end $$;
grant execute on function public.bd_report(int) to authenticated;
grant execute on function public.bd_people(uuid, int) to authenticated;

