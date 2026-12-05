-- Terms + 18+ consent: recorded at sign-up, and asked again from anyone who has not accepted the current version.
alter table public.profiles add column if not exists terms_version int;
alter table public.profiles add column if not exists terms_accepted_at timestamptz;
alter table public.profiles add column if not exists adult_confirmed_at timestamptz;

insert into public.app_settings(key, value) values ('terms_version', '2') on conflict (key) do nothing;

-- sign-up: the app sends terms_v and adult in the user metadata after both boxes are ticked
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
  perform _apply_referral(new.id, new.raw_user_meta_data->>'ref');
  return new;
end $function$;

-- existing users (and anyone after a terms update) accept from inside the app
create or replace function public.accept_terms(p_version int, p_adult boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); cur int := setting_num('terms_version', 1)::int;
begin
  if me is null then raise exception 'sign in first'; end if;
  if not coalesce(p_adult, false) then raise exception 'You must be 18 or older to use Adda'; end if;
  if p_version is distinct from cur then raise exception 'Please update the app to see the latest terms'; end if;
  update profiles set terms_version = cur, terms_accepted_at = now(), adult_confirmed_at = coalesce(adult_confirmed_at, now()) where id = me;
  perform _audit('accept_terms', me::text, jsonb_build_object('version', cur));
  return jsonb_build_object('ok', true, 'version', cur);
end $$;
revoke execute on function public.accept_terms(int, boolean) from public, anon;
grant execute on function public.accept_terms(int, boolean) to authenticated;
