-- Two animated frames from Rezvi's videos (used exactly as given, background taken out, nothing cut):
-- Diamond Wings (silver wings, blue diamonds, rising hearts) and Golden Stardust (gold sparkle ring).
-- They sit in the store's Premium collection but are bought with coins (new flag store_items.premium).
alter table public.store_items add column if not exists premium boolean not null default false;

insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency, premium) values
  ('frame_diamond_wings', 'frame', 'Diamond Wings', 2500000, 8000000, 0, 0, true, 'coins', true),
  ('frame_stardust', 'frame', 'Golden Stardust', 2000000, 6500000, 0, 0, true, 'coins', true)
on conflict (id) do nothing;

create or replace function public.store_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'items', coalesce((select jsonb_agg(x order by x->>'kind', (x->>'sort')::int) from (
        select jsonb_build_object('id', i.id, 'kind', i.kind, 'name', i.name, 'price_7', i.price_7, 'price_30', i.price_30,
                 'min_vip', i.min_vip, 'currency', i.currency, 'sort', i.sort, 'premium', i.premium,
                 -- the VIP frame of your level is yours to wear while VIP is on
                 'expires_at', coalesce(u.expires_at, case when i.id = _vip_frame(auth.uid()) then (select vip_until from profiles where id = auth.uid()) end)) x
          from store_items i left join user_items u on u.item_id = i.id and u.user_id = auth.uid()
         where i.active or u.expires_at > now()
        union all
        select jsonb_build_object('id', i.id, 'kind', i.kind, 'name', i.name, 'price_7', i.price_7, 'price_30', i.price_30,
                 'min_vip', i.min_vip, 'currency', i.currency, 'expires_at', u.expires_at, 'sort', i.sort, 'premium', false)
          from style_items i left join user_style_items u on u.item_id = i.id and u.user_id = auth.uid() where i.active) s), '[]'::jsonb),
    'frame', (select case when frame_until > now() then frame_id end from profiles where id = auth.uid()),
    'crown', (select case when crown_until > now() then crown_id end from profiles where id = auth.uid()),
    'entrance', (select case when entrance_until > now() then entrance_id end from profiles where id = auth.uid()),
    'mic', (select case when mic_until > now() then mic_id end from profiles where id = auth.uid()),
    'bubble', (select case when bubble_until > now() then bubble_id end from profiles where id = auth.uid()),
    'float', (select case when float_until > now() then float_id end from profiles where id = auth.uid()),
    'vip', (select case when vip_until > now() then coalesce(vip_level, 0) else 0 end from profiles where id = auth.uid()),
    'diamonds', (select diamonds from wallets where user_id = auth.uid()))
$$;
