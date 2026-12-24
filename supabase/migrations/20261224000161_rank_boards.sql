-- Ranking as in the prototype: Gifters, Stars, Rooms and Families, per calendar day, week or month
-- (Dhaka time), so "resets in" on the screen is true.

create or replace function public._board_from(p_period text)
returns timestamptz language sql stable set search_path = public as $$
  select case p_period
           when 'day' then date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka'
           when 'week' then date_trunc('week', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka'
           when 'month' then date_trunc('month', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka'
           else '-infinity'::timestamptz end
$$;

create or replace function public.leaderboard(p_kind text default 'wealth', p_period text default 'week', p_limit int default 50)
returns table (rank int, user_id uuid, username text, avatar_url text, avatar_preset int, public_id bigint, wealth_level int, score bigint)
language sql stable security definer set search_path = public as $$
  with s as (
    select case when p_kind = 'charm' then g.receiver_id else g.sender_id end as uid, sum(g.total)::bigint as score
      from gift_events g
     where g.created_at >= _board_from(p_period)
     group by 1)
  select (row_number() over (order by s.score desc))::int, p.id, p.username, p.avatar_url, p.avatar_preset, p.public_id, p.wealth_level, s.score
    from s join profiles p on p.id = s.uid
   where p.deleted_at is null
   order by s.score desc
   limit least(p_limit, 100)
$$;

-- rooms by gifts sent in them; families by gifts their members sent while in the family
create or replace function public.group_board(p_kind text, p_period text default 'week', p_limit int default 50)
returns table (rank int, id bigint, name text, sub text, score bigint)
language sql stable security definer set search_path = public as $$
  with s as (
    select g.room_id as gid, sum(g.total)::bigint as score
      from gift_events g
     where p_kind = 'rooms' and g.room_id is not null and g.created_at >= _board_from(p_period)
     group by 1
    union all
    select m.family_id, sum(g.total)::bigint
      from gift_events g
      join family_members m on m.user_id = g.sender_id and g.created_at >= m.joined_at and (m.left_at is null or g.created_at < m.left_at)
     where p_kind = 'families' and g.created_at >= _board_from(p_period)
     group by 1),
  n as (
    select s.gid, r.name::text as name, p.username::text as sub, s.score
      from s join rooms r on r.id = s.gid join profiles p on p.id = r.owner_id
     where p_kind = 'rooms'
    union all
    select s.gid, f.name::text, f.tag::text, s.score
      from s join families f on f.id = s.gid
     where p_kind = 'families' and f.status = 'active')
  select (row_number() over (order by n.score desc))::int, n.gid, n.name, n.sub, n.score
    from n
   order by n.score desc
   limit least(p_limit, 100)
$$;

revoke all on function public._board_from(text), public.group_board(text, text, int) from public, anon;
grant execute on function public.group_board(text, text, int) to authenticated;

-- Profile visitors: this week and who of them followed me, as on the prototype page
create or replace function public.my_visitors()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare prem boolean := is_premium(auth.uid());
begin
  return jsonb_build_object(
    'premium', prem,
    'vip_until', (select vip_until from profiles where id = auth.uid()),
    'total', (select count(*) from profile_visits where owner_id = auth.uid()),
    'today', (select count(*) from profile_visits where owner_id = auth.uid() and last_at > now() - interval '24 hours'),
    'week', (select count(*) from profile_visits where owner_id = auth.uid() and last_at > now() - interval '7 days'),
    'followed', (select count(*) from profile_visits v join user_follows f on f.follower_id = v.viewer_id and f.followee_id = v.owner_id
                  where v.owner_id = auth.uid()),
    'list', coalesce((select jsonb_agg(case when prem then jsonb_build_object('user_id', p.id, 'username', p.username, 'avatar_url', p.avatar_url,
                   'avatar_preset', p.avatar_preset, 'public_id', p.public_id, 'wealth_level', p.wealth_level, 'vip_level', p.vip_level,
                   'last_at', v.last_at, 'visits', v.visits)
               else jsonb_build_object('last_at', v.last_at, 'avatar_preset', p.avatar_preset) end order by v.last_at desc)
        from (select * from profile_visits where owner_id = auth.uid() order by last_at desc limit 100) v join profiles p on p.id = v.viewer_id), '[]'::jsonb));
end $$;

-- Who can message me: everyone (friends chat, others send a request), friends only, or no one
alter table public.user_prefs add column if not exists dm_from text not null default 'everyone'
  check (dm_from in ('everyone', 'friends', 'none'));

create or replace function public.set_dm_from(p_from text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  insert into user_prefs(user_id, dm_from) values (auth.uid(), p_from)
    on conflict (user_id) do update set dm_from = excluded.dm_from;
end $$;
revoke all on function public.set_dm_from(text) from public, anon;
grant execute on function public.set_dm_from(text) to authenticated;

create or replace function public._dm_choice()
returns trigger language plpgsql security definer set search_path = public as $$
declare a uuid; b uuid; choice text;
begin
  if tg_table_name = 'dm_requests' then a := new.from_id; b := new.to_id;
  else
    if new.kind not in ('text', 'voice') then return new; end if;
    a := new.sender_id; b := new.receiver_id;
  end if;
  select dm_from into choice from user_prefs where user_id = b;
  -- the team can always reach a person, and a person can always write to the team
  if exists (select 1 from profiles where id in (a, b) and role in ('admin', 'superintendent', 'bd', 'moderator', 'agent')) then return new; end if;
  if choice = 'none' or (choice = 'friends' and tg_table_name = 'dm_requests') then
    raise exception 'This person is not taking messages';
  end if;
  return new;
end $$;
drop trigger if exists dm_choice on public.direct_messages;
create trigger dm_choice before insert on public.direct_messages for each row execute function public._dm_choice();
drop trigger if exists dm_choice on public.dm_requests;
create trigger dm_choice before insert on public.dm_requests for each row execute function public._dm_choice();
