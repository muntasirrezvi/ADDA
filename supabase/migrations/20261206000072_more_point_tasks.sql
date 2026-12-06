-- More ways to earn Lucky Wheel points every day: go on the mic, post a moment, like and comment, play games.
create or replace function public._task_seat() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.user_id is not null and new.user_id is distinct from old.user_id then perform _task_bump(new.user_id, 'mic', 1); end if;
  return null;
exception when others then return null;
end $$;
create or replace trigger task_seat after update of user_id on public.room_seats for each row execute function public._task_seat();

create or replace function public._task_post() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform _task_bump(new.user_id, 'post', 1);
  return null;
exception when others then return null;
end $$;
create or replace trigger task_post after insert on public.reels for each row execute function public._task_post();

create or replace function public._task_like() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform _task_bump(new.user_id, 'like', 1);
  return null;
exception when others then return null;
end $$;
create or replace trigger task_like after insert on public.reel_likes for each row execute function public._task_like();

create or replace function public._task_comment() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform _task_bump(new.user_id, 'comment', 1);
  return null;
exception when others then return null;
end $$;
create or replace trigger task_comment after insert on public.reel_comments for each row execute function public._task_comment();

create or replace function public._task_games() returns trigger
language plpgsql security definer set search_path = public as $$
declare add bigint := new.bet - case when tg_op = 'UPDATE' then old.bet else 0 end;
begin
  if add > 0 then perform _task_bump(new.user_id, 'games', add); end if;
  return null;
exception when others then return null;
end $$;
create or replace trigger task_games after insert or update of bet on public.game_daily for each row execute function public._task_games();

-- add the new tasks to the list (keeps any changes the admin made to the old ones)
update public.app_settings
   set value = app_settings.value || (select coalesce(jsonb_agg(t.v), '[]'::jsonb) from jsonb_array_elements('[
     {"key": "mic", "need": 1, "title": "Go on the mic in a room", "points": 20},
     {"key": "post", "need": 1, "title": "Share a post or reel", "points": 30},
     {"key": "like", "need": 5, "title": "Like 5 posts", "points": 15},
     {"key": "comment", "need": 2, "title": "Comment on 2 posts", "points": 15},
     {"key": "games", "need": 50000, "title": "Play games with 50K coins", "points": 40}
   ]'::jsonb) t(v) where not exists (select 1 from jsonb_array_elements(app_settings.value) o(v) where o.v->>'key' = t.v->>'key'))
 where key = 'daily_tasks' and jsonb_typeof(app_settings.value) = 'array';
