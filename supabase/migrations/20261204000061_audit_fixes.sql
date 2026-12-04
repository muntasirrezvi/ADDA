-- Audit fixes: the Super Mic counts as on mic on the home page and can be picked for a solo PK;
-- carrom helper gets a fixed search_path; helpers that only make sense for signed-in people are closed to anon.

create or replace function public.home_rooms(p_tab text default 'hot', p_region text default null, p_limit int default 40, p_offset int default 0)
returns table (id bigint, name text, topic text, language text, region text, cover_url text, cover_template text, cover_image text,
               theme text, seats int, locked boolean, featured boolean, listeners int, score_today bigint,
               owner_id uuid, owner_name text, owner_avatar text, owner_preset int, owner_public_id bigint, on_mic int)
language sql stable security definer set search_path = public as $$
  select r.id, r.name, r.topic, r.language, r.region, r.cover_url, r.cover_template,
         coalesce(r.cover_url, t.image_url) as cover_image,
         r.theme, r.seats, r.locked, r.featured, r.listeners, r.score_today,
         p.id, p.username, p.avatar_url, p.avatar_preset, p.public_id,
         (select count(*)::int from room_seats s where s.room_id = r.id and s.user_id is not null)
           + (case when r.super_mic_id is not null then 1 else 0 end)
    from rooms r
    join profiles p on p.id = r.owner_id
    left join room_cover_templates t on t.id = r.cover_template
   where r.status = 'open'
     and (p_region is null or r.region = p_region)
     and (p_tab <> 'following' or exists (select 1 from room_follows f where f.room_id = r.id and f.user_id = auth.uid()))
     and (p_tab <> 'new' or r.created_at > now() - interval '7 days')
     and not exists (select 1 from blocks b where b.blocker_id = auth.uid() and b.blocked_id = r.owner_id)
   order by case when p_tab = 'new' then 0 else (case when r.featured then 0 else 1 end) end,
            case when r.featured and p_tab <> 'new' then r.home_order else 0 end,
            case when p_tab = 'new' then extract(epoch from r.created_at) else r.listeners + r.score_today / 100000.0 end desc
   limit least(p_limit, 100) offset p_offset
$$;

create or replace function public.pk_start(p_room bigint, p_mode text, p_minutes int, p_a uuid default null, p_b uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); red uuid[]; blue uuid[]; g room_games; mins int := least(15, greatest(1, coalesce(p_minutes, 3)));
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _room_staff(p_room, me) then raise exception 'only the room owner or an admin can start a PK'; end if;
  if exists (select 1 from room_games where room_id = p_room and kind = 'pk' and status = 'playing' and ends_at > now()) then
    raise exception 'a PK is already running';
  end if;
  if p_mode = 'team' then
    select array_agg(user_id) filter (where (seat - 1) % 4 < 2), array_agg(user_id) filter (where (seat - 1) % 4 >= 2)
      into red, blue from room_seats where room_id = p_room and seat > 0 and user_id is not null;
    if coalesce(array_length(red, 1), 0) = 0 or coalesce(array_length(blue, 1), 0) = 0 then
      raise exception 'both sides need at least one person on the mic (left seats red, right seats blue)';
    end if;
  elsif p_mode = 'solo' then
    if p_a is null or p_b is null or p_a = p_b then raise exception 'pick two different people on the mic'; end if;
    if (select count(distinct u) from (select user_id u from room_seats where room_id = p_room and user_id in (p_a, p_b)
                                       union all select super_mic_id from rooms where id = p_room and super_mic_id in (p_a, p_b)) x) < 2 then raise exception 'both people must be on the mic'; end if;
    red := array[p_a]; blue := array[p_b];
  else
    raise exception 'unknown PK mode';
  end if;
  insert into room_games(room_id, kind, host_id, players, max_players, status, state, ends_at)
    values (p_room, 'pk', me, red || blue, coalesce(array_length(red || blue, 1), 2), 'playing',
            jsonb_build_object('mode', p_mode, 'minutes', mins, 'red', to_jsonb(red), 'blue', to_jsonb(blue)),
            now() + make_interval(mins => mins))
    returning * into g;
  insert into room_messages(room_id, user_id, kind, body) values (p_room, me, 'system',
    case when p_mode = 'team' then 'started a team PK ⚔️ red vs blue — send gifts to your team!' else 'started a PK battle ⚔️ send gifts to vote!' end);
  return to_jsonb(g);
end $$;

alter function public._carrom_rack() set search_path = public;

revoke execute on function public.game_top_winners(text), public.is_owner(), public.is_superintendent(), public.room_admin_ids(bigint), public.room_rocket(bigint), public.user_badge_wall(uuid) from public, anon;
grant execute on function public.game_top_winners(text), public.is_owner(), public.is_superintendent(), public.room_admin_ids(bigint), public.room_rocket(bigint), public.user_badge_wall(uuid) to authenticated, service_role;
