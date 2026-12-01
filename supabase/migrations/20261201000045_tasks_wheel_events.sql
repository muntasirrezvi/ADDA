-- Daily tasks give activity points; points spin the lucky wheel for coins.
-- Event center: the home screen carousel of current events (editable in admin settings).

insert into public.app_settings(key, value) values
  ('daily_tasks', '[{"key":"checkin","title":"Check in today","need":1,"points":20},
                    {"key":"join","title":"Visit 3 rooms","need":3,"points":20},
                    {"key":"chat","title":"Send 5 messages in rooms","need":5,"points":20},
                    {"key":"follow","title":"Follow someone","need":1,"points":20},
                    {"key":"gift","title":"Send a gift","need":1,"points":40},
                    {"key":"gift_big","title":"Send gifts worth 100K coins","need":100000,"points":80}]'),
  ('wheel_cost', '100'),
  ('wheel_prizes', '[{"coins":100,"w":30},{"coins":300,"w":25},{"coins":1000,"w":20},{"points":50,"w":4},{"coins":3000,"w":12},{"coins":10000,"w":8},{"coins":100000,"w":1}]'),
  ('event_banners', '[{"title":"Room Rocket 🚀","sub":"Fill the rocket with gifts — everyone who gave wins coins","action":"rooms","colors":["#FF5A1F","#7A1FFF"]},
                      {"title":"Lucky Jackpot 🎰","sub":"Every lucky gift can hit the worldwide jackpot","action":"rooms","colors":["#8A1238","#D8A21F"]},
                      {"title":"Lucky Wheel 🎡","sub":"Do daily tasks, earn points, spin for coins","action":"wheel","colors":["#1F8BFF","#00C2A8"]},
                      {"title":"Family Ranking 🛡","sub":"Team up and climb the weekly family ranking","action":"family","colors":["#243B8F","#5A1F8F"]},
                      {"title":"VIP & SVIP 👑","sub":"Buy coins to level up your VIP and unlock SVIP","action":"vip","colors":["#5A3A10","#C08A2E"]}]')
on conflict (key) do nothing;

create table if not exists public.user_points (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  points bigint not null default 0 check (points >= 0),
  updated_at timestamptz not null default now()
);
create table if not exists public.daily_task_progress (
  user_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  task text not null,
  progress bigint not null default 0,
  claimed boolean not null default false,
  primary key (user_id, day, task)
);
create table if not exists public.wheel_spins (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  cost int not null,
  prize jsonb not null,
  created_at timestamptz not null default now()
);
alter table public.user_points enable row level security;
alter table public.daily_task_progress enable row level security;
alter table public.wheel_spins enable row level security;
revoke all on public.user_points, public.daily_task_progress, public.wheel_spins from anon, authenticated;

create or replace function public._task_bump(p_user uuid, p_task text, p_amount bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_user is null or p_amount <= 0 then return; end if;
  insert into daily_task_progress(user_id, day, task, progress) values (p_user, _game_day(), p_task, p_amount)
    on conflict (user_id, day, task) do update set progress = daily_task_progress.progress + excluded.progress;
end $$;
revoke all on function public._task_bump(uuid, text, bigint) from public, anon, authenticated;

create or replace function public._task_gift() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform _task_bump(new.sender_id, 'gift', 1);
  perform _task_bump(new.sender_id, 'gift_big', new.total);
  return null;
exception when others then return null;
end $$;
create or replace trigger task_gift after insert on public.gift_events for each row execute function public._task_gift();

create or replace function public._task_msg() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.kind = 'text' then perform _task_bump(new.user_id, 'chat', 1);
  elsif new.kind = 'system' and new.body = 'joined the room' then perform _task_bump(new.user_id, 'join', 1);
  end if;
  return null;
exception when others then return null;
end $$;
create or replace trigger task_msg after insert on public.room_messages for each row execute function public._task_msg();

create or replace function public._task_follow() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform _task_bump(new.follower_id, 'follow', 1);
  return null;
exception when others then return null;
end $$;
create or replace trigger task_follow after insert on public.user_follows for each row execute function public._task_follow();

create or replace function public.daily_tasks()
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); d date := _game_day();
begin
  if me is null then raise exception 'sign in first'; end if;
  -- opening the task list is the check-in
  insert into daily_task_progress(user_id, day, task, progress) values (me, d, 'checkin', 1) on conflict do nothing;
  return jsonb_build_object(
    'points', coalesce((select points from user_points where user_id = me), 0),
    'wheel_cost', setting_num('wheel_cost', 100),
    'tasks', (select coalesce(jsonb_agg(t.v || jsonb_build_object(
                 'progress', least(coalesce(p.progress, 0), (t.v->>'need')::bigint),
                 'claimed', coalesce(p.claimed, false)) order by t.i), '[]'::jsonb)
                from jsonb_array_elements(setting_json('daily_tasks', '[]')) with ordinality t(v, i)
                left join daily_task_progress p on p.user_id = me and p.day = d and p.task = t.v->>'key'),
    'resets_at', (d + 1)::timestamp at time zone 'Asia/Dhaka');
end $$;

create or replace function public.task_claim(p_task text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); d date := _game_day(); t jsonb; p daily_task_progress; pts bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select v into t from jsonb_array_elements(setting_json('daily_tasks', '[]')) v where v->>'key' = p_task;
  if t is null then raise exception 'Unknown task'; end if;
  select * into p from daily_task_progress where user_id = me and day = d and task = p_task for update;
  if not found or p.progress < (t->>'need')::bigint then raise exception 'Finish the task first'; end if;
  if p.claimed then raise exception 'Already claimed'; end if;
  update daily_task_progress set claimed = true where user_id = me and day = d and task = p_task;
  pts := (t->>'points')::bigint;
  insert into user_points(user_id, points) values (me, pts)
    on conflict (user_id) do update set points = user_points.points + excluded.points, updated_at = now();
  return jsonb_build_object('points', (select points from user_points where user_id = me), 'got', pts);
end $$;

create or replace function public.wheel_info()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'points', coalesce((select points from user_points where user_id = auth.uid()), 0),
    'cost', setting_num('wheel_cost', 100),
    'prizes', (select coalesce(jsonb_agg(v - 'w' order by i), '[]'::jsonb) from jsonb_array_elements(setting_json('wheel_prizes', '[]')) with ordinality x(v, i)),
    'recent', coalesce((select jsonb_agg(jsonb_build_object('username', p.username, 'prize', s.prize) order by s.id desc)
                         from (select * from wheel_spins where (prize->>'coins')::bigint >= 10000 order by id desc limit 10) s
                         join profiles p on p.id = s.user_id), '[]'::jsonb))
$$;

create or replace function public.wheel_spin()
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); cost bigint := setting_num('wheel_cost', 100); prizes jsonb := setting_json('wheel_prizes', '[]');
        total numeric; r numeric; acc numeric := 0; pick jsonb; idx int := 0; x record; have bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  select points into have from user_points where user_id = me for update;
  if coalesce(have, 0) < cost then raise exception 'You need % points to spin. Do daily tasks to earn points.', cost; end if;
  update user_points set points = points - cost, updated_at = now() where user_id = me;
  select sum((v->>'w')::numeric) into total from jsonb_array_elements(prizes) v;
  r := random() * total;
  for x in select v, i from jsonb_array_elements(prizes) with ordinality t(v, i) order by i loop
    acc := acc + (x.v->>'w')::numeric;
    if r < acc then pick := x.v; idx := x.i - 1; exit; end if;
  end loop;
  if pick is null then pick := prizes -> 0; idx := 0; end if;
  pick := pick - 'w';
  insert into wheel_spins(user_id, cost, prize) values (me, cost, pick);
  if (pick->>'coins') is not null then
    perform _wallet_add(me, (pick->>'coins')::bigint, 0, 'wheel', null, jsonb_build_object('cost', cost));
  end if;
  if (pick->>'points') is not null then
    update user_points set points = points + (pick->>'points')::bigint where user_id = me;
  end if;
  if (pick->>'coins')::bigint >= 100000 then
    perform _banner('gift', null, me, '🎡 ' || coalesce((select username from profiles where id = me), 'Someone') || ' won ' || (pick->>'coins') || ' coins on the Lucky Wheel!', 'Do daily tasks and spin too');
  end if;
  return jsonb_build_object('index', idx, 'prize', pick, 'points', (select points from user_points where user_id = me));
end $$;

create or replace function public.event_banners()
returns jsonb language sql stable security definer set search_path = public as $$
  select setting_json('event_banners', '[]')
$$;

grant execute on function public.daily_tasks(), public.task_claim(text), public.wheel_info(), public.wheel_spin(), public.event_banners() to authenticated;
revoke execute on function public.daily_tasks(), public.task_claim(text), public.wheel_info(), public.wheel_spin(), public.event_banners() from public, anon;
