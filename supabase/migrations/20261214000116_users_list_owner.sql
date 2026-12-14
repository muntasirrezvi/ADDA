-- the console needs to know which row is the owner (no role box or frame box for the owner)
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
            'banned_until', banned_until, 'deleted_at', deleted_at, 'created_at', created_at, 'archived_at', archived_at, 'is_owner', is_owner) order by rn)
           from (select f.*, row_number() over (order by case when p_sort = 'new' then null else lower(f.username) end, f.created_at desc) rn
                   from f order by rn offset greatest(p_offset, 0) limit least(greatest(p_limit, 1), 200)) t), '[]'::jsonb)
    into tot, rows;
  return jsonb_build_object('total', tot, 'rows', rows,
    'active', (select count(*) from profiles where archived_at is null),
    'archived', (select count(*) from profiles where archived_at is not null));
end $$;

-- BD has moderator powers, including sending their own coins to people
create or replace function public.user_transfer(p_to_public bigint, p_coins bigint, p_diamonds bigint, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); to_id uuid; w wallets;
  c bigint := greatest(coalesce(p_coins, 0), 0); d bigint := greatest(coalesce(p_diamonds, 0), 0);
  fee bigint; sent_c bigint; sent_d bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not exists (select 1 from profiles where id = me and role in ('agent', 'moderator', 'bd', 'superintendent', 'admin')) then
    raise exception 'Sending coins or diamonds to other people is only for agents and moderators. Send a gift instead.';
  end if;
  if coalesce(setting('transfer_enabled'), 'true'::jsonb) <> 'true'::jsonb then raise exception 'transfers are switched off right now'; end if;
  if d > 0 and coalesce(setting('transfer_diamonds_enabled'), 'true'::jsonb) <> 'true'::jsonb then raise exception 'diamond transfers are switched off right now'; end if;
  if c = 0 and d = 0 then raise exception 'enter an amount'; end if;
  if c > 0 and c < setting_num('transfer_min_coins', 1000) then raise exception 'minimum is % coins', setting_num('transfer_min_coins', 1000); end if;
  to_id := _public_to_id(p_to_public);
  if to_id = me then raise exception 'you cannot send to yourself'; end if;
  if exists (select 1 from blocks where (blocker_id = to_id and blocked_id = me) or (blocker_id = me and blocked_id = to_id)) then raise exception 'you cannot send to this person'; end if;
  select coalesce(sum(coins), 0), coalesce(sum(diamonds), 0) into sent_c, sent_d from coin_transfers
   where from_id = me and kind = 'user' and created_at >= date_trunc('day', now());
  if sent_c + c > setting_num('transfer_daily_max_coins', 1000000000) then raise exception 'daily limit reached for coins'; end if;
  if sent_d + d > setting_num('transfer_daily_max_diamonds', 100000000) then raise exception 'daily limit reached for diamonds'; end if;
  fee := ceil(c * setting_num('transfer_fee_pct', 0) / 100.0)::bigint;
  select * into w from wallets where user_id = me for update;
  if w.coins < c + fee or w.diamonds < d then raise exception 'not enough balance'; end if;
  perform _wallet_add(me, -(c + fee), -d, 'transfer_out', to_id::text, jsonb_build_object('fee', fee));
  perform _wallet_add(to_id, c, d, 'transfer_in', me::text, '{}');
  insert into coin_transfers(from_id, to_id, coins, diamonds, fee_coins, kind, note) values (me, to_id, c, d, fee, 'user', left(p_note, 120));
  perform _notify(to_id, 'You received ' || concat_ws(' + ', case when c > 0 then c || ' coins' end, case when d > 0 then d || ' diamonds' end),
                  'From ' || (select username from profiles where id = me) || coalesce(': ' || nullif(left(p_note, 80), ''), ''),
                  jsonb_build_object('type', 'wallet'));
  return jsonb_build_object('ok', true, 'coins', w.coins - c - fee, 'diamonds', w.diamonds - d, 'fee', fee);
end $$;
