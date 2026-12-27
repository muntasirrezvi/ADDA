-- Rich frame in the store (5,000,000 coins for 7 days, 30 days at the usual 3.5x), and the Top 1/2/3 frames
-- that are never sold: every member of last week's three best families gets one for 7 days.
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('frame_rich', 'frame', 'Rich', 5000000, 17500000, 0, -21, true, 'coins'),
  ('frame_top1', 'frame', 'Family Top 1', 0, 0, 0, 114, false, 'coins'),
  ('frame_top2', 'frame', 'Family Top 2', 0, 0, 0, 115, false, 'coins'),
  ('frame_top3', 'frame', 'Family Top 3', 0, 0, 0, 116, false, 'coins')
on conflict (id) do update set name = excluded.name, price_7 = excluded.price_7, price_30 = excluded.price_30,
  sort = excluded.sort, active = excluded.active;

create table if not exists public.family_top_weeks (week date primary key, winners jsonb not null, at timestamptz not null default now());
alter table public.family_top_weeks enable row level security;
revoke all on public.family_top_weeks from anon, authenticated;

-- last week (Monday to Sunday, Dhaka): coins gifted by each family's members
create or replace function public._family_top_settle()
returns void language plpgsql security definer set search_path = public as $$
declare w date := _fam_week() - 7; a timestamptz; r record; u record; n int := 0; won jsonb := '[]';
begin
  a := w::timestamp at time zone 'Asia/Dhaka';
  insert into family_top_weeks(week, winners) values (w, '[]') on conflict do nothing;
  if not found then return; end if;
  for r in
    select f.id, f.name, sum(g.total) pts from gift_events g
      join family_members m on m.user_id = g.sender_id and m.left_at is null and g.created_at >= m.joined_at
      join families f on f.id = m.family_id and f.status = 'active'
      where g.created_at >= a and g.created_at < a + interval '7 days'
      group by f.id, f.name having sum(g.total) > 0
      order by 3 desc, f.id limit 3
  loop
    n := n + 1;
    won := won || jsonb_build_object('rank', n, 'family', r.id, 'points', r.pts);
    for u in select user_id from family_members where family_id = r.id and left_at is null and joined_at < a + interval '7 days' loop
      perform _give_item(u.user_id, 'frame_top' || n, 7);
      insert into notifications(user_id, title, body, data) values (u.user_id,
        format('Your family is Top %s! 🏆', n), format('%s finished Top %s last week. A Top %s frame is in your backpack for 7 days.', r.name, n, n),
        jsonb_build_object('type', 'store_gift', 'item', 'frame_top' || n));
    end loop;
  end loop;
  update family_top_weeks set winners = won where week = w;
end $$;
revoke all on function public._family_top_settle() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('family-top', '7 * * * *', 'select public._family_top_settle()');
  end if;
end $$;
