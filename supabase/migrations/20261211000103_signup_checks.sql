-- Sign-up checks on the server too: a real mobile number for its country, and no throw-away email.
-- (phone_strict can be switched off for tests)
insert into public.app_settings(key, value) values ('phone_strict', 'true') on conflict (key) do nothing;

create or replace function public._phone_valid(p text) returns boolean
language plpgsql stable set search_path = public as $$
declare r record;
begin
  if p is null or p = '' then return true; end if;
  if not coalesce((setting('phone_strict'))::text = 'true', true) then return true; end if;
  if p !~ '^\+\d{8,15}$' then return false; end if;
  for r in select * from (values
  ('+880', '^1[3-9]\d{8}$'),
  ('+91', '^[6-9]\d{9}$'),
  ('+92', '^3\d{9}$'),
  ('+977', '^9[78]\d{8}$'),
  ('+94', '^7\d{8}$'),
  ('+966', '^5\d{8}$'),
  ('+971', '^5\d{8}$'),
  ('+974', '^[3567]\d{7}$'),
  ('+965', '^[569]\d{7}$'),
  ('+968', '^[79]\d{7}$'),
  ('+973', '^[36]\d{7}$'),
  ('+20', '^1[0125]\d{8}$'),
  ('+962', '^7[789]\d{7}$'),
  ('+964', '^7\d{9}$'),
  ('+90', '^5\d{9}$'),
  ('+60', '^1\d{8,9}$'),
  ('+65', '^[89]\d{7}$'),
  ('+62', '^8\d{8,11}$'),
  ('+63', '^9\d{9}$'),
  ('+66', '^[689]\d{8}$'),
  ('+84', '^[35789]\d{8}$'),
  ('+61', '^4\d{8}$'),
  ('+81', '^[789]0\d{8}$'),
  ('+82', '^1\d{8,9}$'),
  ('+44', '^7\d{9}$'),
  ('+1', '^[2-9]\d{2}[2-9]\d{6}$'),
  ('+39', '^3\d{8,9}$')) v(code, re) order by length(v.code) desc loop
    if p like r.code || '%' then
      return substr(p, length(r.code) + 1) ~ r.re;
    end if;
  end loop;
  return true;
end $$;

create or replace function public._email_ok(e text) returns boolean
language sql immutable as $$
  select e is null or lower(split_part(e, '@', 2)) not in ('mailinator.com', 'guerrillamail.com', 'guerrillamail.net', '10minutemail.com', 'temp-mail.org',
    'tempmail.com', 'yopmail.com', 'trashmail.com', 'sharklasers.com', 'getnada.com', 'dispostable.com', 'maildrop.cc', 'fakeinbox.com', 'throwawaymail.com',
    'tempmail.net', 'emailondeck.com', 'mohmal.com', 'mintemail.com', 'moakt.com', 'tempail.com', 'burnermail.io', 'mailnesia.com')
$$;

-- checked whenever a phone is saved (sign-up or changing it later)
create or replace function public._check_private() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.phone is distinct from (case when tg_op = 'UPDATE' then old.phone end) and not _phone_valid(new.phone) then
    raise exception 'Invalid phone number: enter a real mobile number for your country';
  end if;
  if new.email is distinct from (case when tg_op = 'UPDATE' then old.email end) and not _email_ok(new.email) then
    raise exception 'Throw-away emails are not allowed: use your real email';
  end if;
  return new;
end $$;
do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'profile_private_check') then
    create trigger profile_private_check before insert or update of phone, email on public.profile_private for each row execute function public._check_private();
  end if;
end $$;
