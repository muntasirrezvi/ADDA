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
