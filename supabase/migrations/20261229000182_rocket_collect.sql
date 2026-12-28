-- Room Rocket: each winner collects their share by tapping Collect on that level's card (the app then plays
-- that level's launch). Nothing is ever lost: whatever is not collected is added by itself after midnight.
create table if not exists public.rocket_prizes (
  id bigint generated always as identity primary key,
  launch_id bigint not null references public.rocket_launches(id) on delete cascade,
  room_id bigint not null references public.rooms(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  level int not null,
  rank int not null,
  coins bigint not null check (coins > 0),
  day date not null,
  created_at timestamptz not null default now(),
  claimed_at timestamptz,
  unique (launch_id, user_id)
);
create index if not exists rocket_prizes_mine on public.rocket_prizes(user_id, room_id, day);
create index if not exists rocket_prizes_open on public.rocket_prizes(day) where claimed_at is null;
alter table public.rocket_prizes enable row level security;
revoke all on public.rocket_prizes from anon, authenticated;

-- pays one waiting prize, exactly once (the update takes the row lock)
create or replace function public._rocket_pay(p_id bigint)
returns public.rocket_prizes language plpgsql security definer set search_path = public as $$
declare z rocket_prizes;
begin
  update rocket_prizes set claimed_at = now() where id = p_id and claimed_at is null returning * into z;
  if found then
    perform _wallet_add(z.user_id, z.coins, 0, 'rocket_reward', z.room_id::text, jsonb_build_object('level', z.level, 'rank', z.rank));
  end if;
  return z;
end $$;
revoke all on function public._rocket_pay(bigint) from public, anon, authenticated;

create or replace function public._rocket_settle(p_user uuid default null)
returns void language plpgsql security definer set search_path = public as $$
declare x record;
begin
  for x in select id from rocket_prizes where claimed_at is null and day < _game_day() and (p_user is null or user_id = p_user)
            order by id limit 500 for update skip locked loop
    begin
      perform _rocket_pay(x.id);
    exception when others then null;  -- one broken wallet must not hold back the others
    end;
  end loop;
end $$;
revoke all on function public._rocket_settle(uuid) from public, anon, authenticated;

-- today's prizes of the caller in this room (for the level cards)
create or replace function public.rocket_my_prizes(p_room bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'sign in first'; end if;
  perform _rocket_settle(me);
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'level', level, 'rank', rank, 'coins', coins, 'claimed', claimed_at is not null) order by id)
                     from rocket_prizes where user_id = me and room_id = p_room and day = _game_day()), '[]'::jsonb);
end $$;
revoke all on function public.rocket_my_prizes(bigint) from public, anon;
grant execute on function public.rocket_my_prizes(bigint) to authenticated;

create or replace function public.rocket_claim(p_id bigint)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); z rocket_prizes;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select * into z from rocket_prizes where id = p_id and user_id = me;
  if not found then raise exception 'no such reward'; end if;
  z := _rocket_pay(p_id);
  if z.id is null then raise exception 'already collected'; end if;
  return jsonb_build_object('coins', z.coins, 'level', z.level, 'rank', z.rank);
end $$;
revoke all on function public.rocket_claim(bigint) from public, anon;
grant execute on function public.rocket_claim(bigint) to authenticated;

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
    perform _notify(x.user_id, 'Rocket Top ' || i || ' 🚀', 'You won ' || floor(pool * top_share[i])::bigint || ' coins! Tap Collect on the room rocket (added by itself after midnight).', jsonb_build_object('room', p_room));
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
  -- the coins wait on the level card until the winner taps Collect
  insert into rocket_prizes(launch_id, room_id, user_id, level, rank, coins, day)
    select lid, p_room, (w ->> 'user_id')::uuid, r.level, (w ->> 'rank')::int, (w ->> 'coins')::bigint, r.day
      from jsonb_array_elements(winners) w where (w ->> 'coins')::bigint > 0;
  update room_rockets set level = least(level + 1, maxl), fuel = 0, cycle = cycle + 1, launched = launched + 1, updated_at = now() where room_id = p_room;
  select name into rname from rooms where id = p_room;
  insert into room_messages(room_id, user_id, kind, body)
    select p_room, (winners -> 0 ->> 'user_id')::uuid, 'system', '🚀 launched the Lv ' || r.level || ' rocket! ' || pool || ' coins shared with ' || jsonb_array_length(winners) || ' people'
     where jsonb_array_length(winners) > 0;
  perform _banner('rocket', p_room, (winners -> 0 ->> 'user_id')::uuid, '🚀 Rocket Lv ' || r.level || ' launched in ' || coalesce(rname, 'a room'), pool || ' coins shared — join the next one!');
end $function$;
revoke all on function public._rocket_launch(bigint) from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('rocket-settle', '*/10 * * * *', 'select public._rocket_settle()');
  end if;
end $$;
