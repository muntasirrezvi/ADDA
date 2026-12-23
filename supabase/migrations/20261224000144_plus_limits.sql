-- Free-user limits: 20 inbox messages per person, calls for Adda Plus only, and a daily cap on free coins.
-- All three are OFF until the team switches them on (Plus cannot be bought yet).

alter table public.profiles add column if not exists plus_until timestamptz;

insert into public.app_settings(key, value) values
  ('plus_limits_on', '0'), ('plus_free_messages', '20'), ('free_coin_daily_cap', '0')
on conflict (key) do nothing;

-- only the server may give Plus
create or replace function public._plus_guard() returns trigger language plpgsql as $$
begin
  if new.plus_until is distinct from old.plus_until and current_user in ('authenticated', 'anon') then new.plus_until := old.plus_until; end if;
  return new;
end $$;
drop trigger if exists profiles_plus_guard on public.profiles;
create trigger profiles_plus_guard before update on public.profiles for each row execute function public._plus_guard();

create or replace function public._is_plus(p_user uuid) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = p_user and plus_until > now())
$$;

create or replace function public.plus_status(p_user uuid default null) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'on', setting_num('plus_limits_on', 0) = 1,
    'plus', _is_plus(auth.uid()),
    'left', greatest(0, setting_num('plus_free_messages', 20)::int
              - (select count(*)::int from direct_messages where sender_id = auth.uid() and receiver_id = p_user and kind <> 'call')))
$$;

create or replace function public._dm_limit() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if setting_num('plus_limits_on', 0) = 1 and new.kind <> 'call' and new.sender_id = auth.uid() and not _is_plus(new.sender_id)
     and (select count(*) from direct_messages where sender_id = new.sender_id and receiver_id = new.receiver_id and kind <> 'call')
         >= setting_num('plus_free_messages', 20) then
    raise exception 'Free messages to this person are used up. Get Adda Plus to keep chatting.';
  end if;
  return new;
end $$;
drop trigger if exists direct_messages_limit on public.direct_messages;
create trigger direct_messages_limit before insert on public.direct_messages for each row execute function public._dm_limit();

create or replace function public._call_limit() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if setting_num('plus_limits_on', 0) = 1 and not _is_plus(new.caller_id) then
    raise exception 'Voice and video calls are for Adda Plus members.';
  end if;
  return new;
end $$;
drop trigger if exists calls_limit on public.calls;
create trigger calls_limit before insert on public.calls for each row execute function public._call_limit();

-- the daily cap covers reward coins (check-in, levels, chests); the one-time welcome bonus is left alone
create or replace function public._wallet_add(p_user uuid, p_coins bigint, p_dia bigint, p_kind text, p_ref text, p_meta jsonb default '{}')
returns wallets language plpgsql security definer set search_path = public as $$
declare w wallets; cap bigint;
begin
  select * into w from wallets where user_id = p_user for update;
  if not found then raise exception 'wallet not found'; end if;
  if p_kind = 'payout' and p_dia < 0 and w.wd_diamonds + p_dia < 0 then raise exception 'not enough withdrawable diamonds'; end if;
  if p_kind = 'reward' and p_coins > 0 and p_ref is distinct from 'welcome' then
    cap := setting_num('free_coin_daily_cap', 0)::bigint;
    if cap > 0 then
      p_coins := least(p_coins, greatest(0, cap - coalesce((select sum(coins) from transactions
                   where user_id = p_user and kind = 'reward' and ref is distinct from 'welcome' and created_at >= date_trunc('day', now())), 0)::bigint));
    end if;
  end if;
  update wallets set
    coins = coins + p_coins,
    diamonds = diamonds + p_dia,
    paid_coins = case when p_kind = 'refund' and p_coins < 0 then paid_coins + p_coins else paid_coins end,
    wd_diamonds = case when p_kind = 'payout' then wd_diamonds + p_dia else wd_diamonds end,
    updated_at = now()
   where user_id = p_user returning * into w;
  insert into transactions(user_id, kind, coins, diamonds, ref, meta) values (p_user, p_kind, p_coins, p_dia, p_ref, p_meta);
  return w;
end $$;

revoke execute on function public._is_plus(uuid), public._dm_limit(), public._call_limit(), public._wallet_add(uuid,bigint,bigint,text,text,jsonb) from public, anon, authenticated;
revoke execute on function public.plus_status(uuid) from public, anon;
grant execute on function public.plus_status(uuid) to authenticated;
