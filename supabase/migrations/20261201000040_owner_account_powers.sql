-- Owner-only account powers:
--  * only the owner sees people's login email (others see r***@gmail.com)
--  * only the owner can set a new password for someone or delete an account (done through the account-help function)

create or replace function public._mask_email(e text) returns text
language sql immutable as $$
  select case when e is null or position('@' in e) = 0 then e
              else left(e, 1) || '***' || substr(e, position('@' in e)) end
$$;

create or replace function public.owner_delete_account(p_user uuid, p_reason text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare p profiles;
begin
  if not is_owner() then raise exception 'only the owner can delete accounts'; end if;
  select * into p from profiles where id = p_user for update;
  if not found then raise exception 'user not found'; end if;
  if p_user = auth.uid() or p.is_owner then raise exception 'the owner account cannot be deleted here'; end if;
  update profiles set deleted_at = now(), banned_until = now() + interval '100 years',
         role = case when role in ('admin', 'superintendent', 'moderator', 'agent') then 'user' else role end
   where id = p_user;
  update rooms set status = 'closed' where owner_id = p_user;
  update room_seats set user_id = null where user_id = p_user;
  perform _audit('owner_delete_account', p_user::text, jsonb_build_object('username', p.username, 'public_id', p.public_id, 'reason', p_reason));
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.owner_delete_account(uuid, text) from public, anon;
grant execute on function public.owner_delete_account(uuid, text) to authenticated;

create or replace function public.admin_find_users(p_q text default '', p_limit int default 50)
returns table (id uuid, public_id bigint, username text, email text, phone text, role public.user_role, coins bigint, diamonds bigint,
               lifetime_usd numeric, wealth_level int, verified boolean, banned_until timestamptz, deleted_at timestamptz, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'admins only'; end if;
  return query
  select p.id, p.public_id, p.username, case when is_owner() then pp.email else _mask_email(pp.email) end, pp.phone, p.role, w.coins, w.diamonds, p.lifetime_usd, p.wealth_level, p.verified, p.banned_until, p.deleted_at, p.created_at
    from profiles p left join profile_private pp on pp.user_id = p.id left join wallets w on w.user_id = p.id
   where p_q = '' or p.username ilike '%' || p_q || '%' or (is_owner() and pp.email ilike '%' || p_q || '%') or pp.phone ilike '%' || p_q || '%' or p.public_id::text = p_q
   order by p.created_at desc limit least(p_limit, 200);
end $$;

create or replace function public.admin_user_detail(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare a jsonb;
begin
  if not is_admin() then raise exception 'admins only'; end if;
  select to_jsonb(u) into a from auth.users u where u.id = p_user;
  return jsonb_build_object(
    'profile', (select to_jsonb(p) from profiles p where p.id = p_user),
    'private', (select (to_jsonb(v) - 'user_id') || case when is_owner() then '{}'::jsonb else jsonb_build_object('email', _mask_email(v.email)) end from profile_private v where v.user_id = p_user),
    'auth', jsonb_build_object('email', case when is_owner() then a->'email' else to_jsonb(_mask_email(a->>'email')) end, 'phone', a->'phone', 'created_at', a->'created_at',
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
    'verifications', (select coalesce(jsonb_agg(to_jsonb(v) order by v.id desc), '[]') from verifications v where v.user_id = p_user),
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
    'topups', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]') from (
                 select id, coins, amount, currency, method, status, trx_id, sender_number, created_at from topup_orders
                  where user_id = p_user order by created_at desc limit 30) t),
    'payments', (select coalesce(jsonb_agg(t order by t.created_at desc), '[]') from (
                 select id, provider, amount, currency, coins, status, created_at from payments where user_id = p_user order by created_at desc limit 30) t),
    'payouts', (select coalesce(jsonb_agg(to_jsonb(p) order by p.id desc), '[]') from payouts p where p.user_id = p_user),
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
