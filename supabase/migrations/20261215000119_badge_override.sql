-- A badge can be given on its own, without changing the person's role.
-- The owner and admins choose it (admins only for people below them); "none" hides the badge.
alter table public.profiles add column if not exists badge text
  check (badge in ('official', 'manager', 'bd', 'moderator', 'agent', 'host', 'none'));

create or replace function public.admin_set_badge(p_user uuid, p_badge text)
returns void language plpgsql security definer set search_path = public as $$
declare b text := nullif(trim(coalesce(p_badge, '')), '');
begin
  if not is_super_admin() then raise exception 'only the owner or an admin can give badges'; end if;
  if b is not null and b not in ('official', 'manager', 'bd', 'moderator', 'agent', 'host', 'none') then raise exception 'unknown badge'; end if;
  if not exists (select 1 from profiles where id = p_user) then raise exception 'user not found'; end if;
  if not is_owner() and _rank(p_user) >= _rank(auth.uid()) then raise exception 'you can only give badges to people below your level'; end if;
  update profiles set badge = b where id = p_user;
  perform _audit('set_badge', p_user::text, jsonb_build_object('badge', b));
  if b is not null and b <> 'none' then
    perform _notify(p_user, 'New badge ✨', 'You got the ' || case b when 'official' then 'Official Admin' when 'manager' then 'Official Manager'
      when 'bd' then 'Official BD' when 'moderator' then 'Official Moderator' when 'agent' then 'Official Agent' else 'Verified Host' end
      || ' badge. It shows on your profile.', jsonb_build_object('type', 'profile'));
  end if;
end $$;
grant execute on function public.admin_set_badge(uuid, text) to authenticated;
