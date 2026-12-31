-- Gender is chosen when the account is made and the person may change it one time after that.
alter table public.profiles add column if not exists gender_changes smallint not null default 0;

create or replace function public._gender_once()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  -- the first choice is free; only the person's own later changes are counted
  if old.gender is not null and new.gender is distinct from old.gender and auth.uid() = old.id then
    if new.gender is null or old.gender_changes >= 1 then
      raise exception 'Gender can be changed only once';
    end if;
    new.gender_changes := old.gender_changes + 1;
  end if;
  return new;
end $$;
revoke execute on function public._gender_once() from public, anon, authenticated;

drop trigger if exists gender_once on public.profiles;
create trigger gender_once before update of gender on public.profiles
  for each row execute function public._gender_once();

-- the gender chosen on the sign-up form
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare
  uname text := left(coalesce(nullif(trim(new.raw_user_meta_data->>'username'), ''), 'user' || substr(replace(new.id::text, '-', ''), 1, 8)), 20);
  bonus bigint := setting_num('welcome_bonus', 0)::bigint;
  tv int := case when coalesce(new.raw_user_meta_data->>'terms_v', '') ~ '^[0-9]{1,4}$' then (new.raw_user_meta_data->>'terms_v')::int end;
  adult boolean := coalesce(new.raw_user_meta_data->>'adult', '') = 'true';
  sex text := new.raw_user_meta_data->>'gender';
begin
  if char_length(uname) < 3 then uname := uname || '_' || substr(replace(new.id::text, '-', ''), 1, 4); end if;
  insert into profiles(id, username, country, gender) values (new.id, uname, new.raw_user_meta_data->>'country', case when sex in ('male', 'female') then sex end);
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
