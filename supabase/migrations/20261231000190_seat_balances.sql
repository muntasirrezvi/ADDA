-- The number under a mic seat is the sitter's total coins (Rezvi's choice). Only someone who is in
-- the room can ask, and only for the people sitting on its mics.
create or replace function public.room_seat_balances(p_room bigint)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(w.user_id, w.coins), '{}'::jsonb)
    from wallets w
   where exists (select 1 from room_members m where m.room_id = p_room and m.user_id = auth.uid())
     and (w.user_id in (select s.user_id from room_seats s where s.room_id = p_room and s.user_id is not null)
          or w.user_id = (select r.super_mic_id from rooms r where r.id = p_room))
$$;
revoke execute on function public.room_seat_balances(bigint) from public, anon;
grant execute on function public.room_seat_balances(bigint) to authenticated, service_role;
