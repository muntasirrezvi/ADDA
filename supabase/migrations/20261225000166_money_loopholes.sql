-- Money audit fixes.

-- 1. Taking a bet back is off in every game. wheel_withdraw also read the bets without a lock,
--    so two calls sent together could refund the same bet twice.
revoke all on function public.wheel_withdraw(text, text) from public, anon, authenticated;
revoke all on function public.wheel_undo(text) from public, anon, authenticated;

-- 2. Bonuses on top of the games' own payback added up to more than was played (up to about 108%).
update app_settings set value = '0.005'::jsonb where key = 'chest_reward_pct';
update app_settings set value = '[0.0005,0.001,0.001,0.001,0.0015]'::jsonb where key = 'room_box_pct';

-- 3. Agents, moderators, BDs and hosts never receive coins from a user's account,
--    and only accounts that may move coins can donate (same rule as lucky bags).
create or replace function public._coin_flow_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare earner boolean;
begin
  if new.kind = 'donation_sent' and not _can_move_coins(new.user_id) then
    raise exception 'Donations can be sent by accounts older than 7 days that have bought coins';
  end if;
  if new.kind in ('donation_received', 'luckybag_grab', 'party_stake') or (new.kind = 'game_bet' and new.ref = 'carrom') then
    earner := exists (select 1 from profiles where id = new.user_id and role in ('agent', 'moderator', 'bd'))
           or exists (select 1 from hosts where user_id = new.user_id and status = 'active');
    if earner then
      if new.kind = 'donation_received' then raise exception 'this person cannot receive coins'; end if;
      raise exception 'Hosts and team accounts cannot take coins from other users';
    end if;
  end if;
  return new;
end $$;
revoke all on function public._coin_flow_guard() from public, anon, authenticated;
drop trigger if exists coin_flow_guard on public.transactions;
create trigger coin_flow_guard before insert on public.transactions
  for each row execute function public._coin_flow_guard();
