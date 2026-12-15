-- Welcome frame (Rezvi's gold ring with the blue gem): every new account gets it the moment it is made,
-- worn at once, for 7 days. When the 7 days pass it disappears by itself (from the photo and from the backpack).
-- Days can be changed with the setting welcome_frame_days (0 = off).
insert into public.store_items(id, kind, name, price_7, price_30, min_vip, sort, active, currency) values
  ('frame_newbie', 'frame', 'Welcome', 0, 0, 0, 103, false, 'coins')
on conflict (id) do update set name = excluded.name, active = false;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare
  uname text := left(coalesce(nullif(trim(new.raw_user_meta_data->>'username'), ''), 'user' || substr(replace(new.id::text, '-', ''), 1, 8)), 20);
  bonus bigint := setting_num('welcome_bonus', 0)::bigint;
  tv int := case when coalesce(new.raw_user_meta_data->>'terms_v', '') ~ '^[0-9]{1,4}$' then (new.raw_user_meta_data->>'terms_v')::int end;
  adult boolean := coalesce(new.raw_user_meta_data->>'adult', '') = 'true';
begin
  if char_length(uname) < 3 then uname := uname || '_' || substr(replace(new.id::text, '-', ''), 1, 4); end if;
  insert into profiles(id, username, country) values (new.id, uname, new.raw_user_meta_data->>'country');
  insert into profile_private(user_id, email, phone) values (new.id, new.email, coalesce(nullif(new.phone, ''), new.raw_user_meta_data->>'phone'));
  insert into wallets(user_id, coins) values (new.id, 0);
  update profiles set welcome_pending = bonus > 0,
         terms_version = case when tv is not null and adult then tv end,
         terms_accepted_at = case when tv is not null and adult then now() end,
         adult_confirmed_at = case when adult then now() end
   where id = new.id;
  -- welcome gift: the Welcome frame, worn at once, for 7 days; then it is gone by itself (frame_until / expires_at pass)
  if setting_num('welcome_frame_days', 7) > 0 then
    insert into user_items(user_id, item_id, expires_at)
    values (new.id, 'frame_newbie', now() + make_interval(days => setting_num('welcome_frame_days', 7)::int))
    on conflict (user_id, item_id) do nothing;
    perform _store_wear(new.id, 'frame', 'frame_newbie', now() + make_interval(days => setting_num('welcome_frame_days', 7)::int));
  end if;
  perform _apply_referral(new.id, new.raw_user_meta_data->>'ref');
  return new;
end $function$;

