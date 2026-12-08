-- Welcome message every newcomer sees from the host when they join a room (only on their own screen)
alter table public.rooms add column if not exists welcome text;
grant select (welcome) on public.rooms to authenticated;

create or replace function public.room_set_welcome(p_room bigint, p_text text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if not _room_host_or_admin(p_room) then raise exception 'Only the host and room admins can change this'; end if;
  update rooms set welcome = nullif(left(trim(coalesce(p_text, '')), 150), '') where id = p_room;
end $$;
revoke all on function public.room_set_welcome(bigint, text) from public, anon;
grant execute on function public.room_set_welcome(bigint, text) to authenticated;
