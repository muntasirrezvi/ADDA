-- Frames and badges from the approved prototype come first: its frames in the store and in rewards,
-- its VIP frame for VIP, its 12 medals, and a Frame of the month for Adda Plus members.
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('frame_golden_wing', 'frame', 'Golden Wing', 300000, 1050000, 0, -30, true, 'coins'),
  ('frame_rose_ring', 'frame', 'Rose Ring', 200000, 700000, 0, -12, true, 'coins'),
  ('frame_sapphire_crown', 'frame', 'Sapphire Crown', 250000, 875000, 0, -11, true, 'coins'),
  ('frame_gold_jewel', 'frame', 'Gold Frame', 0, 0, 0, 110, false, 'coins'),
  ('frame_plus_heart', 'frame', 'Ruby Heart', 0, 0, 0, 111, false, 'coins'),
  ('frame_plus_leaf', 'frame', 'Emerald Leaf', 0, 0, 0, 112, false, 'coins'),
  ('frame_plus_ice', 'frame', 'Ice Star', 0, 0, 0, 113, false, 'coins')
on conflict (id) do update set name = excluded.name, price_7 = excluded.price_7, price_30 = excluded.price_30, sort = excluded.sort, active = excluded.active;

update public.level_rewards set items = replace(replace(replace(replace(replace(replace(items::text,
  '"frame_laurel"', '"frame_emerald_wreath"'), '"frame_ice"', '"frame_frost_sapphire"'),
  '"frame_royal"', case when kind = 'level' then '"frame_gold_jewel"' else '"frame_arabian_gold"' end),
  '"frame_diamond"', '"frame_galaxy_amethyst"'), '"pframe_gold_flame"', '"frame_phoenix_flame"'), '"pframe_dragon"', '"frame_black_dragon"')::jsonb;

update public.app_settings set value = '"frame_golden_wing"' where key = 'host_goal_frame';

CREATE OR REPLACE FUNCTION public._vip_frame(p_user uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when vip_until > now() and coalesce(vip_level, 0) > 0 then
           'frame_golden_wing'
         end
    from profiles where id = p_user
$function$;

CREATE OR REPLACE FUNCTION public.points_chest_open(p_tier integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me uuid := auth.uid(); c jsonb := setting_json('points_chests', '[]')->p_tier; w wallets;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if c is null then raise exception 'unknown chest'; end if;
  if _today_points(me) < (c->>0)::int then raise exception 'Earn % points today to open this chest', (c->>0); end if;
  insert into points_chest_claims(user_id, day, tier) values (me, _game_day(), p_tier) on conflict do nothing;
  if not found then raise exception 'Already opened today'; end if;
  perform _give_item(me, 'frame_emerald_wreath', 1);
  select * into w from wallets where user_id = me;
  return jsonb_build_object('coins', w.coins, 'got', 0, 'item', 'frame_emerald_wreath', 'days', 1);
end $function$;

-- Adda Plus: this month's frame, yours forever. The three frames take turns month by month.
create or replace function public.plus_claim_frame()
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare me uuid := auth.uid(); d date := (now() at time zone 'Asia/Dhaka')::date; fr text;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _is_plus(me) then raise exception 'This is for Adda Plus members'; end if;
  fr := (array['frame_plus_heart', 'frame_plus_leaf', 'frame_plus_ice'])[((extract(year from d)::int * 12 + extract(month from d)::int - 1) % 3) + 1];
  if exists (select 1 from user_items where user_id = me and item_id = fr and expires_at > now() + interval '1 year') then
    return jsonb_build_object('item', fr, 'had', true);
  end if;
  perform _give_item(me, fr, 36500);
  return jsonb_build_object('item', fr, 'had', false);
end $$;
revoke all on function public.plus_claim_frame() from public, anon;
grant execute on function public.plus_claim_frame() to authenticated;

-- The 12 medals of the prototype. A medal is either locked (0) or won (1).
create or replace function public.user_medals(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare sent bigint; recv bigint; lv int; out jsonb := '[]'; d record;
begin
  select coalesce(user_level, 1) into lv from profiles where id = p_user;
  select coalesce(sum(-coins) filter (where kind = 'gift_sent'), 0), coalesce(sum(diamonds) filter (where kind = 'gift_received'), 0)
    into sent, recv from transactions where user_id = p_user and kind in ('gift_sent', 'gift_received');
  for d in select * from (values
      ('top_gifter', 'Top gifter', 'Send gifts worth 2,000,000 coins', sent >= 2000000),
      ('veteran', 'Veteran', 'Be on Adda for 6 months', exists (select 1 from profiles where id = p_user and created_at < now() - interval '180 days')),
      ('sweet_couple', 'Sweet couple', 'Have a CP', exists (select 1 from relationships where kind = 'cp' and status = 'accepted' and (from_id = p_user or to_id = p_user))),
      ('mic_star', 'Mic star', 'Talk on the mic for 10 hours', (select coalesce(sum(seconds), 0) from host_mic_daily where user_id = p_user) >= 36000),
      ('room_king', 'Room king', 'Receive gifts worth 1,000,000 diamonds', recv >= 1000000),
      ('task_master', 'Task master', 'Finish daily tasks on 7 days', (select count(distinct day) from daily_task_progress where user_id = p_user and claimed) >= 7),
      ('big_giver', 'Big giver', 'Send gifts worth 10,000,000 coins', sent >= 10000000),
      ('rocket_man', 'Rocket man', 'Send a rocket gift', exists (select 1 from gift_events where sender_id = p_user and gift_id::text like '%rocket')),
      ('galaxy', 'Galaxy', 'Send a Galaxy gift', exists (select 1 from gift_events where sender_id = p_user and gift_id::text like 'galaxy%')),
      ('pk_champion', 'PK champion', 'Win 5 PK battles', (select count(*) from room_games where kind = 'pk' and winner = p_user) >= 5),
      ('treasure_hunter', 'Treasure hunter', 'Help fill the room treasure box on 10 days', (select count(distinct day) from room_treasure_contrib where user_id = p_user) >= 10),
      ('diamond_host', 'Diamond host', 'Receive gifts worth 10,000,000 diamonds', recv >= 10000000)
    ) v(id, name, how, won) loop
    out := out || jsonb_build_object('id', d.id, 'name', d.name, 'how', d.how, 'stars', case when d.won then 1 else 0 end);
  end loop;
  return jsonb_build_object('medals', out, 'level', lv,
    'worn', coalesce((select to_jsonb(array(select w from unnest(medals_worn) w where w in (select e->>'id' from jsonb_array_elements(out) e))) from profiles where id = p_user), '[]'));
end $$;
