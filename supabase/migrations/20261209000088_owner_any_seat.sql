-- the room owner can step off the host chair (it stays empty, only they can sit there)
-- and sit with members; their owner powers do not depend on the chair
create or replace function public.leave_seat(p_room bigint)
returns void language plpgsql security definer set search_path = public as $$
begin
  update room_seats s set user_id = null
   where s.room_id = p_room and s.user_id = auth.uid()
     and (s.seat <> 0 or exists (select 1 from rooms r where r.id = p_room and r.owner_id = auth.uid()));
  perform _super_mic_clear(p_room, auth.uid());
end $$;
