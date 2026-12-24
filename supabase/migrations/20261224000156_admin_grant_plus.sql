-- The owner can give or end Adda Plus from the console.
create or replace function public.admin_grant_plus(p_user uuid, p_days int)
returns jsonb language plpgsql security definer set search_path = public as $$
declare until_ timestamptz;
begin
  if not is_super_admin() then raise exception 'super admins only'; end if;
  if p_days < 0 or p_days > 370 then raise exception 'choose 1 to 370 days, or 0 to end it'; end if;
  update profiles set plus_until = case when p_days = 0 then null else greatest(coalesce(plus_until, now()), now()) + make_interval(days => p_days) end
   where id = p_user returning plus_until into until_;
  if not found then raise exception 'user not found'; end if;
  perform _audit('grant_plus', p_user::text, jsonb_build_object('days', p_days));
  return jsonb_build_object('plus_until', until_);
end $$;
revoke all on function public.admin_grant_plus(uuid,int) from public, anon;
grant execute on function public.admin_grant_plus(uuid,int) to authenticated;
