-- Lucky bags use bought coins only, and "My earnings" shows this month by source.
CREATE OR REPLACE FUNCTION public.party_create(p_room bigint, p_kind text, p_opts jsonb DEFAULT '{}'::jsonb)
 RETURNS room_games
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  me uuid := auth.uid(); g room_games; w wallets;
  stake bigint := coalesce((p_opts->>'stake')::bigint, 0);
  minb bigint := setting_num('min_bet', 10000)::bigint;
  maxb bigint := setting_num('max_bet', 50000000)::bigint;
  tot bigint; cnt int; a uuid; b uuid; mins int; seated uuid[]; target uuid; nplayers int;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _room_member(p_room, me) then raise exception 'join the room first'; end if;
  if p_kind not in ('luckybag','pk','ludo','ttt','rps','bottle') then raise exception 'unknown game'; end if;

  if p_kind in ('pk','ludo','ttt','rps') and exists (
       select 1 from room_games where room_id = p_room
          and (case when p_kind = 'pk' then kind = 'pk' else kind in ('ludo','ttt','rps') end)
          and status in ('waiting','playing') and (ends_at is null or ends_at > now() - interval '1 minute')
          and updated_at > now() - interval '15 minutes') then
    raise exception 'a game is already running in this room';
  end if;

  if p_kind = 'luckybag' then
    tot := coalesce((p_opts->>'total')::bigint, 0);
    cnt := coalesce((p_opts->>'count')::int, 0);
    if cnt < 1 or cnt > 50 then raise exception 'a lucky bag can be shared by 1 to 50 people'; end if;
    if tot < greatest(minb, cnt * 100) then raise exception 'a lucky bag needs at least % coins', greatest(minb, cnt * 100); end if;
    if maxb > 0 and tot > maxb then raise exception 'maximum is % coins', maxb; end if;
    select * into w from wallets where user_id = me for update;
    -- as in the approved design: free coins cannot be used for a lucky bag
    if w.coins < tot or w.paid_coins < tot then raise exception 'not enough coins — free coins cannot be used for lucky bags'; end if;
    perform _wallet_add(me, -tot, 0, 'luckybag_send', p_room::text, '{}');
    update wallets set paid_coins = greatest(0, w.paid_coins - tot) where user_id = me;
    -- like Yari: the bag opens after a countdown, so people from other rooms can tap Go and come to grab
    insert into room_games(room_id, kind, host_id, players, max_players, stake, status, state, ends_at)
      values (p_room, 'luckybag', me, '{}', cnt, 0, 'playing',
              jsonb_build_object('total', tot, 'count', cnt, 'left', tot, 'left_count', cnt,
                                 'opens_at', now() + make_interval(secs => setting_num('luckybag_wait_seconds', 60))),
              now() + make_interval(secs => setting_num('luckybag_wait_seconds', 60)) + interval '10 minutes')
      returning * into g;
    insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'sent a Lucky Bag 🧧 it opens soon — be here to grab!');
    insert into global_banners(kind, room_id, user_id, ends_at, title, body)
      values ('luckybag', p_room, me, (g.state->>'opens_at')::timestamptz, left(coalesce((select username from profiles where id = me), 'Someone') || ' sent a ' || tot || ' coins Lucky Bag', 80),
              left('in ' || coalesce((select name from rooms where id = p_room), 'a room') || ' · opens in ' || setting_num('luckybag_wait_seconds', 60)::int || 's', 120));
    return g;
  end if;

  if p_kind = 'pk' then
    if not _room_staff(p_room, me) then raise exception 'only the room owner or an admin can start a PK'; end if;
    a := (p_opts->>'a')::uuid; b := (p_opts->>'b')::uuid;
    mins := least(10, greatest(1, coalesce((p_opts->>'minutes')::int, 3)));
    if a is null or b is null or a = b then raise exception 'pick two different people on the mic'; end if;
    if (select count(*) from room_seats where room_id = p_room and user_id in (a, b)) < 2 then
      raise exception 'both people must be on the mic';
    end if;
    insert into room_games(room_id, kind, host_id, players, max_players, status, state, ends_at)
      values (p_room, 'pk', me, array[a, b], 2, 'playing', jsonb_build_object('minutes', mins),
              now() + make_interval(mins => mins))
      returning * into g;
    insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system', 'started a PK battle ⚔️ send gifts to vote!');
    return g;
  end if;

  if p_kind = 'bottle' then
    if exists (select 1 from room_games where room_id = p_room and kind = 'bottle' and created_at > now() - interval '4 seconds') then
      raise exception 'the bottle is still spinning';
    end if;
    select array_agg(user_id) into seated from room_seats where room_id = p_room and user_id is not null;
    if coalesce(array_length(seated, 1), 0) < 2 then raise exception 'at least two people need to be on the mic'; end if;
    target := seated[floor(_rand() * array_length(seated, 1))::int + 1];
    insert into room_games(room_id, kind, host_id, players, status, state, winner)
      values (p_room, 'bottle', me, seated, 'done',
              jsonb_build_object('target', target, 'turns', 4 + floor(_rand() * 3)::int,
                                 'seat', (select seat from room_seats where room_id = p_room and user_id = target),
                                 'jitter', round((_rand() * 0.6 - 0.3)::numeric, 3)),
              target)
      returning * into g;
    return g;
  end if;

  -- ludo, ttt, rps: stake is held until the game ends
  if stake <> 0 and (stake < minb or (maxb > 0 and stake > maxb)) then raise exception 'stake must be 0 or at least % coins', minb; end if;
  if stake > 0 then
    if not exists (select 1 from profiles where id = me and games_ok_at is not null) then raise exception 'confirm you are 18 or older first'; end if;
    select * into w from wallets where user_id = me for update;
    if w.coins < stake then raise exception 'insufficient coins'; end if;
    perform _wallet_add(me, -stake, 0, 'party_stake', p_kind, jsonb_build_object('room', p_room));
  end if;
  nplayers := case when p_kind = 'ludo' then least(4, greatest(2, coalesce((p_opts->>'players')::int, 2))) else 2 end;
  insert into room_games(room_id, kind, host_id, players, max_players, stake, status)
    values (p_room, p_kind, me, array[me], nplayers, stake, 'waiting')
    returning * into g;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system',
    'opened ' || case p_kind when 'ttt' then 'Tic-Tac-Toe' when 'rps' then 'Rock Paper Scissors' else 'Ludo' end
    || case when stake > 0 then ' · stake ' || stake || ' coins' else '' end || ' — tap to join 🎮');
  return g;
end $function$;

create or replace function public.my_earnings()
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare me uuid := auth.uid(); m date := _dhaka_month(now()); gift numeric; ref numeric; bought numeric; r text; is_host boolean;
begin
  if me is null then raise exception 'sign in first'; end if;
  select role::text into r from profiles where id = me;
  is_host := exists (select 1 from hosts where user_id = me and status = 'active');
  select coalesce(sum(diamonds), 0) into gift from diamond_holds
   where host_id = me and status in ('pending', 'flagged', 'released') and _dhaka_month(created_at) = m;
  select coalesce(sum(bdt), 0), coalesce(sum(paid_bdt), 0) into ref, bought from referral_earnings
   where referrer_id = me and status <> 'void' and _dhaka_month(created_at) = m;
  return jsonb_build_object('month', m, 'role', r, 'is_host', is_host,
    'host_bdt', _dia_bdt(gift::bigint), 'referral_bdt', ref,
    'bonus_bdt', round(bought * setting_num('referral_monthly_pct', 0.03), 2));
end $$;
revoke all on function public.my_earnings() from public, anon;
grant execute on function public.my_earnings() to authenticated;
