-- Profile showcase (like Yari): the entrances (vehicles), frames and crowns someone owns right now
create or replace function public.user_showcase(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(kind, items), '{}'::jsonb) from (
    select s.kind, jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'price', greatest(coalesce(s.price_30, 0), coalesce(s.price_7, 0)),
             'currency', s.currency, 'expires_at', u.expires_at) order by greatest(coalesce(s.price_30, 0), coalesce(s.price_7, 0)) desc) items
      from user_items u join store_items s on s.id = u.item_id
     where u.user_id = p_user and (u.expires_at is null or u.expires_at > now()) and s.kind in ('entrance', 'frame', 'crown')
     group by s.kind) z
$$;
revoke all on function public.user_showcase(uuid) from public, anon;
grant execute on function public.user_showcase(uuid) to authenticated;
