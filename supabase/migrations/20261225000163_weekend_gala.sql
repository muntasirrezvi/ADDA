-- Weekend Gala, as in the prototype: every Friday 00:00 to Saturday 22:00 (Dhaka time).
-- Top gifters (gifts sent) and top hosts (gifts received) are ranked by coins. When a gala ends,
-- the top 3 of each list get their prizes by themselves. Starts switched off (feature_gala).

insert into public.app_settings(key, value) values ('feature_gala', 'false') on conflict (key) do nothing;
insert into public.app_settings(key, value) values ('gala', '{"top": 20, "prizes": [
  {"title": "Royal Carriage", "item": "ent_p_carriage", "days": 7, "coins": 10000000, "art": "carriage"},
  {"title": "Golden Wing", "item": "frame_golden_wing", "days": 7, "coins": 5000000, "art": "framewing"},
  {"title": "Gala medal", "item": null, "days": 0, "coins": 2000000, "art": "starmedal"}]}')
on conflict (key) do nothing;

create table if not exists public.gala_prizes (
  starts_at timestamptz not null,
  board text not null check (board in ('gifters', 'hosts')),
  rank int not null check (rank between 1 and 3),
  user_id uuid not null references public.profiles(id) on delete cascade,
  score bigint not null,
  coins bigint not null default 0,
  item text,
  created_at timestamptz not null default now(),
  primary key (starts_at, board, rank)
);
create index if not exists gala_prizes_user_idx on public.gala_prizes(user_id);
alter table public.gala_prizes enable row level security;

-- the gala that is live now, or the last one that ended
create or replace function public._gala_window(p_at timestamptz default now(), out starts_at timestamptz, out ends_at timestamptz)
language plpgsql stable set search_path = public as $$
declare d date := (p_at at time zone 'Asia/Dhaka')::date; dow int := extract(isodow from d)::int; fri date;
begin
  fri := case when dow >= 5 then d - (dow - 5) else d - (dow + 2) end;
  starts_at := fri::timestamp at time zone 'Asia/Dhaka';
  ends_at := (fri + 1)::timestamp at time zone 'Asia/Dhaka' + interval '22 hours';
end $$;

create or replace function public._gala_ranks(p_from timestamptz, p_to timestamptz, p_board text, p_limit int)
returns table (rank int, user_id uuid, username text, avatar_url text, avatar_preset int, user_level int, score bigint)
language sql stable security definer set search_path = public as $$
  with s as (
    select case when p_board = 'hosts' then g.receiver_id else g.sender_id end as uid, sum(g.total)::bigint as score
      from gift_events g
     where g.created_at >= p_from and g.created_at < p_to
     group by 1)
  select (row_number() over (order by s.score desc, p.id))::int, p.id, p.username, p.avatar_url, p.avatar_preset, coalesce(p.user_level, 1), s.score
    from s join profiles p on p.id = s.uid
   where p.deleted_at is null and s.uid is not null
   order by s.score desc, p.id
   limit p_limit
$$;
revoke all on function public._gala_ranks(timestamptz, timestamptz, text, int) from public, anon, authenticated;

create or replace function public.gala_state(p_board text default 'gifters')
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  me uuid := auth.uid(); cfg jsonb := setting_json('gala', '{}'); top int := coalesce((cfg->>'top')::int, 20);
  w record; live boolean; mine record; cut bigint; nxt timestamptz;
begin
  if me is null then raise exception 'Sign in first'; end if;
  if p_board not in ('gifters', 'hosts') then raise exception 'unknown list'; end if;
  select * into w from _gala_window(now());
  live := now() >= w.starts_at and now() < w.ends_at;
  nxt := case when now() < w.starts_at then w.starts_at else w.starts_at + interval '7 days' end;
  select r.rank, r.score into mine from _gala_ranks(w.starts_at, w.ends_at, p_board, 100000) r where r.user_id = me;
  select r.score into cut from _gala_ranks(w.starts_at, w.ends_at, p_board, top) r order by r.rank desc limit 1;
  return jsonb_build_object(
    'on', feature_on('gala'),
    'live', live,
    'ends_in', case when live then extract(epoch from w.ends_at - now())::int else 0 end,
    'starts_in', case when live then 0 else extract(epoch from nxt - now())::int end,
    'prizes', coalesce(cfg->'prizes', '[]'),
    'top', top,
    'ranks', (select coalesce(jsonb_agg(to_jsonb(r) order by r.rank), '[]') from _gala_ranks(w.starts_at, w.ends_at, p_board, top) r),
    'me', jsonb_build_object('rank', mine.rank, 'score', coalesce(mine.score, 0),
      'to_top', case when mine.rank is not null and mine.rank <= top then 0 else greatest(coalesce(cut, 0) - coalesce(mine.score, 0) + 1, 1) end),
    'won', (select coalesce(jsonb_agg(jsonb_build_object('board', board, 'rank', rank, 'coins', coins, 'item', item) order by starts_at desc), '[]')
              from gala_prizes where user_id = me and starts_at = (select max(starts_at) from gala_prizes)));
end $$;
revoke all on function public.gala_state(text) from public, anon;
grant execute on function public.gala_state(text) to authenticated;

-- pays the gala that just ended; safe to run again (each prize is paid once)
create or replace function public._gala_settle()
returns int language plpgsql security definer set search_path = public as $$
declare
  cfg jsonb := setting_json('gala', '{}'); w record; b text; r record; p jsonb; n int := 0;
begin
  if not feature_on('gala') then return 0; end if;
  select * into w from _gala_window(now());
  if now() < w.ends_at then
    select * into w from _gala_window(now() - interval '7 days');
  end if;
  if now() - w.ends_at > interval '3 days' then return 0; end if;  -- never pay an old gala late
  perform pg_advisory_xact_lock(hashtext('gala:' || w.starts_at::text));
  foreach b in array array['gifters', 'hosts'] loop
    for r in select * from _gala_ranks(w.starts_at, w.ends_at, b, 3) loop
      p := cfg->'prizes'->(r.rank - 1);
      insert into gala_prizes(starts_at, board, rank, user_id, score, coins, item)
        values (w.starts_at, b, r.rank, r.user_id, r.score, coalesce((p->>'coins')::bigint, 0), p->>'item')
        on conflict do nothing;
      if not found then continue; end if;
      if coalesce((p->>'coins')::bigint, 0) > 0 then
        perform _wallet_add(r.user_id, (p->>'coins')::bigint, 0, 'gala_prize', w.starts_at::date::text, jsonb_build_object('board', b, 'rank', r.rank));
      end if;
      if p->>'item' is not null then perform _give_item(r.user_id, p->>'item', greatest(coalesce((p->>'days')::int, 7), 1)); end if;
      insert into notifications(user_id, title, body, data) values (r.user_id, 'You won the Weekend Gala',
        format('#%s in %s. Your prize: %s and %s coins.', r.rank, case b when 'hosts' then 'Top hosts' else 'Top gifters' end,
               coalesce(p->>'title', 'a prize'), to_char(coalesce((p->>'coins')::bigint, 0), 'FM999,999,999,999')),
        jsonb_build_object('kind', 'gala', 'rank', r.rank, 'board', b));
      n := n + 1;
    end loop;
  end loop;
  return n;
end $$;
revoke all on function public._gala_settle() from public, anon, authenticated;

do $$ begin
  create extension if not exists pg_cron;
  if not exists (select 1 from cron.job where jobname = 'gala-settle') then
    perform cron.schedule('gala-settle', '*/10 * * * *', 'select public._gala_settle()');
  end if;
exception when others then
  raise notice 'gala not scheduled: %', sqlerrm;
end $$;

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
  -- the Gala medal shows only once it is won
  if exists (select 1 from gala_prizes where user_id = p_user) then
    out := out || jsonb_build_object('id', 'gala', 'name', 'Gala medal', 'how', 'Finish top 3 in a Weekend Gala', 'stars', 1);
  end if;
  return jsonb_build_object('medals', out, 'level', lv,
    'worn', coalesce((select to_jsonb(array(select w from unnest(medals_worn) w where w in (select e->>'id' from jsonb_array_elements(out) e))) from profiles where id = p_user), '[]'));
end $$;
