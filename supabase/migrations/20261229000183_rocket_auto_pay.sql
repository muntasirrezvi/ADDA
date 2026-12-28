-- Room Rocket flies by itself when its mission is complete, and the coins are added at that moment (no Collect).
-- rocket_claim / rocket_my_prizes stay for the APK that still has the button.
CREATE OR REPLACE FUNCTION public._rocket_launch(p_room bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare lid bigint; r room_rockets; pool bigint; prizes jsonb := setting_json('rocket_top_items', '[[["ent_spark",1],["frame_fire",1]],[["frame_ice",1]],[["crown_silver",1]]]'); it jsonb; got jsonb; top_share numeric[] := array[0.40, 0.25, 0.15]; i int := 0; rest bigint; others int; each_ bigint;
        x record; winners jsonb := '[]'; rname text; maxl int := jsonb_array_length(setting_json('rocket_levels', '[3000000]'));
begin
  select * into r from room_rockets where room_id = p_room for update;
  pool := floor(_rocket_target(r.level) * setting_num('rocket_reward_pct', 0.08));
  -- top 3 givers of this rocket
  for x in select user_id, coins from rocket_fuel where room_id = p_room and day = r.day and cycle = r.cycle order by coins desc limit 3 loop
    i := i + 1;
    -- Yari-style extras for the top 3: entrance / frame / crown for a day or more (more days on higher rockets)
    got := '[]';
    for it in select * from jsonb_array_elements(coalesce(prizes -> (i - 1), '[]')) loop
      if _give_item(x.user_id, it ->> 0, ((it ->> 1)::int) * greatest(1, r.level)) is not null then
        got := got || jsonb_build_object('id', it ->> 0, 'days', ((it ->> 1)::int) * greatest(1, r.level));
      end if;
    end loop;
    winners := winners || jsonb_build_object('user_id', x.user_id, 'rank', i, 'coins', floor(pool * top_share[i])::bigint, 'items', got);
    perform _notify(x.user_id, 'Rocket Top ' || i || ' 🚀', 'You won ' || floor(pool * top_share[i])::bigint || ' coins!', jsonb_build_object('room', p_room));
  end loop;
  -- everyone else who fuelled it shares the rest (up to 50 people)
  rest := pool - floor(pool * (top_share[1] + top_share[2] + top_share[3]));
  select count(*) into others from (select 1 from rocket_fuel where room_id = p_room and day = r.day and cycle = r.cycle order by coins desc offset 3 limit 50) z;
  if others > 0 then
    each_ := greatest(1, floor(rest / others));
    for x in select user_id from rocket_fuel where room_id = p_room and day = r.day and cycle = r.cycle order by coins desc offset 3 limit 50 loop
      winners := winners || jsonb_build_object('user_id', x.user_id, 'rank', 0, 'coins', each_);
    end loop;
  end if;
  insert into rocket_launches(room_id, level, pool, winners) values (p_room, r.level, pool, winners) returning id into lid;
  -- every share is recorded once and paid at once
  insert into rocket_prizes(launch_id, room_id, user_id, level, rank, coins, day)
    select lid, p_room, (w ->> 'user_id')::uuid, r.level, (w ->> 'rank')::int, (w ->> 'coins')::bigint, r.day
      from jsonb_array_elements(winners) w where (w ->> 'coins')::bigint > 0;
  for x in select id from rocket_prizes where launch_id = lid and claimed_at is null order by user_id loop
    perform _rocket_pay(x.id);
  end loop;
  update room_rockets set level = least(level + 1, maxl), fuel = 0, cycle = cycle + 1, launched = launched + 1, updated_at = now() where room_id = p_room;
  select name into rname from rooms where id = p_room;
  insert into room_messages(room_id, user_id, kind, body)
    select p_room, (winners -> 0 ->> 'user_id')::uuid, 'system', '🚀 launched the Lv ' || r.level || ' rocket! ' || pool || ' coins shared with ' || jsonb_array_length(winners) || ' people'
     where jsonb_array_length(winners) > 0;
  perform _banner('rocket', p_room, (winners -> 0 ->> 'user_id')::uuid, '🚀 Rocket Lv ' || r.level || ' launched in ' || coalesce(rname, 'a room'), pool || ' coins shared — join the next one!');
end $function$;
revoke all on function public._rocket_launch(bigint) from public, anon, authenticated;

-- pay whatever was still waiting for Collect
do $$
declare x record;
begin
  for x in select id from rocket_prizes where claimed_at is null order by id loop
    perform _rocket_pay(x.id);
  end loop;
end $$;
