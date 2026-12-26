-- The last pieces of the approved design that need the database:
-- who can watch a reel, screenshots on reports and appeals, gifts from a chat,
-- and two notification switches.

-- ---------- reels: who can watch ----------
alter table public.reels add column if not exists audience text not null default 'all';
alter table public.reels drop constraint if exists reels_audience_check;
alter table public.reels add constraint reels_audience_check check (audience in ('all', 'fans', 'me'));
grant update (audience) on public.reels to authenticated;
drop policy if exists reels_read on public.reels;
create policy reels_read on public.reels for select to authenticated using (
  user_id = (select auth.uid()) or (select public.is_admin()) or (status = 'active' and (
    audience = 'all'
    or (audience = 'fans' and exists (select 1 from public.user_follows f where f.follower_id = (select auth.uid()) and f.followee_id = reels.user_id)))));

-- ---------- private screenshots ----------
alter table public.reports add column if not exists shots text[];
alter table public.ban_appeals add column if not exists shots text[];
alter table public.reports drop constraint if exists reports_shots_check;
alter table public.reports add constraint reports_shots_check check (coalesce(array_length(shots, 1), 0) <= 3);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('evidence', 'evidence', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;
drop policy if exists evidence_add on storage.objects;
create policy evidence_add on storage.objects for insert to authenticated
  with check (bucket_id = 'evidence' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists evidence_read on storage.objects;
create policy evidence_read on storage.objects for select to authenticated
  using (bucket_id = 'evidence' and ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

-- ---------- ban appeal: screenshots, and adding more to a waiting appeal ----------
drop function if exists public.submit_appeal(text);
create or replace function public.submit_appeal(p_message text, p_shots text[] default null)
returns void language plpgsql security definer set search_path = public as $$
declare a ban_appeals; msg text := trim(coalesce(p_message, '')); pics text[];
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if length(msg) < 5 then raise exception 'write a few words about what happened'; end if;
  if not exists (select 1 from profiles where id = auth.uid() and (banned_until > now() or muted_until > now())) then
    raise exception 'your account is not restricted';
  end if;
  -- only my own uploads, at most three
  select array_agg(s) into pics from (select s from unnest(coalesce(p_shots, '{}')) s where s like auth.uid()::text || '/%' limit 3) x;
  select * into a from ban_appeals where user_id = auth.uid() and status = 'open' for update;
  if found then
    if length(a.message) >= 1500 then raise exception 'your appeal is already waiting'; end if;
    update ban_appeals set message = left(a.message || E'\n' || msg, 1500),
      shots = (coalesce(a.shots, '{}') || coalesce(pics, '{}'))[1:3] where id = a.id;
    return;
  end if;
  insert into ban_appeals(user_id, message, shots) values (auth.uid(), left(msg, 500), pics);
end $$;
revoke all on function public.submit_appeal(text, text[]) from public, anon;
grant execute on function public.submit_appeal(text, text[]) to authenticated;

-- ---------- gift from a chat ----------
-- Same money rules as every gift (send_gift); the chat message is written only between people who may chat.
-- a paid gift never counts as one of the free messages
create or replace function public.plus_status(p_user uuid default null) returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'on', setting_num('plus_limits_on', 0) = 1,
    'plus', _is_plus(auth.uid()),
    'left', greatest(0, setting_num('plus_free_messages', 20)::int
              - (select count(*)::int from direct_messages where sender_id = auth.uid() and receiver_id = p_user and kind not in ('call', 'gift'))))
$$;
create or replace function public._dm_limit() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if setting_num('plus_limits_on', 0) = 1 and new.kind not in ('call', 'gift') and new.sender_id = auth.uid() and not _is_plus(new.sender_id)
     and (select count(*) from direct_messages where sender_id = new.sender_id and receiver_id = new.receiver_id and kind not in ('call', 'gift'))
         >= setting_num('plus_free_messages', 20) then
    raise exception 'Free messages to this person are used up. Get Adda Plus to keep chatting.';
  end if;
  return new;
end $$;

create or replace function public.send_dm_gift(p_to uuid, p_gift text, p_qty int default 1)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r jsonb; g text;
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if not _can_dm(auth.uid(), p_to) then raise exception 'you cannot message this person yet'; end if;
  r := send_gift(null, array[p_to], p_gift, p_qty);
  select name into g from gifts where id = p_gift;
  insert into direct_messages(sender_id, receiver_id, kind, body, meta)
  values (auth.uid(), p_to, 'gift', g || ' x' || p_qty, jsonb_build_object('gift', p_gift));
  return r;
end $$;
revoke all on function public.send_dm_gift(uuid, text, int) from public, anon;
grant execute on function public.send_dm_gift(uuid, text, int) to authenticated;

-- ---------- notification switches ----------
alter table public.user_prefs add column if not exists ntf_gifts boolean not null default true;
alter table public.user_prefs add column if not exists ntf_invites boolean not null default true;

create or replace function public.set_notify_pref(p_key text, p_on boolean)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'sign in first'; end if;
  if p_key not in ('gifts', 'invites') or p_on is null then raise exception 'unknown setting'; end if;
  insert into user_prefs(user_id, ntf_gifts, ntf_invites)
  values (auth.uid(), p_key <> 'gifts' or p_on, p_key <> 'invites' or p_on)
  on conflict (user_id) do update set
    ntf_gifts = case when p_key = 'gifts' then p_on else user_prefs.ntf_gifts end,
    ntf_invites = case when p_key = 'invites' then p_on else user_prefs.ntf_invites end;
  return p_on;
end $$;
revoke all on function public.set_notify_pref(text, boolean) from public, anon;
grant execute on function public.set_notify_pref(text, boolean) to authenticated;

-- a switched-off kind of notice is simply not written
create or replace function public._notify_prefs() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from user_prefs where user_id = new.user_id and (
       (not ntf_gifts and new.data->>'type' = 'gift') or (not ntf_invites and new.data->>'type' = 'mic_invite'))) then
    return null;
  end if;
  return new;
end $$;
drop trigger if exists notifications_prefs on public.notifications;
create trigger notifications_prefs before insert on public.notifications for each row execute function public._notify_prefs();
