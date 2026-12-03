-- Gift wall: every gift someone has received, open to everyone from their profile.
create index if not exists gift_events_receiver on public.gift_events(receiver_id, gift_id);

create or replace function public.gift_wall(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'gifts', coalesce((
      select jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name, 'price', g.price, 'icon_url', g.icon_url, 'count', t.cnt, 'total', t.tot)
                       order by g.price desc, t.cnt desc)
        from (select gift_id, sum(qty)::bigint cnt, sum(total)::bigint tot from gift_events where receiver_id = p_user group by gift_id) t
        join gifts g on g.id = t.gift_id), '[]'::jsonb),
    'count', (select coalesce(sum(qty), 0)::bigint from gift_events where receiver_id = p_user),
    'kinds', (select count(distinct gift_id)::int from gift_events where receiver_id = p_user),
    'value', (select coalesce(sum(total), 0)::bigint from gift_events where receiver_id = p_user),
    'senders', coalesce((
      select jsonb_agg(jsonb_build_object('id', p.id, 'username', p.username, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset, 'total', s.tot) order by s.tot desc)
        from (select sender_id, sum(total)::bigint tot from gift_events where receiver_id = p_user and sender_id is not null
               group by sender_id order by sum(total) desc limit 3) s
        join profiles p on p.id = s.sender_id), '[]'::jsonb))
$$;
revoke all on function public.gift_wall(uuid) from public, anon;
grant execute on function public.gift_wall(uuid) to authenticated;
