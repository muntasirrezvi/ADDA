-- Moderators ban from the app now: they can't ban staff at or above their own level.
create or replace function public.admin_ban(p_user uuid, p_days int, p_reason text)
returns void language plpgsql security definer set search_path = public as $$
declare target text; me text;
begin
  if not is_admin() then raise exception 'admins only'; end if;
  select role::text into target from profiles where id = p_user;
  select role::text into me from profiles where id = auth.uid();
  if p_user = auth.uid() then raise exception 'you cannot ban yourself'; end if;
  if target in ('admin', 'superintendent') and me not in ('admin') then raise exception 'only the owner can ban this account'; end if;
  if target = 'moderator' and me = 'moderator' then raise exception 'a moderator cannot ban another moderator'; end if;
  update profiles set banned_until = case when p_days <= 0 then null else now() + make_interval(days => p_days) end where id = p_user;
  if p_days > 0 then
    update room_seats set user_id = null where user_id = p_user;
    perform _notify(p_user, 'Account restricted', 'Your account is restricted for ' || p_days || ' days. Reason: ' || coalesce(p_reason, 'community rules'), '{}');
  end if;
  perform _audit(case when p_days <= 0 then 'unban' else 'ban' end, p_user::text, jsonb_build_object('days', p_days, 'reason', p_reason));
end $$;
