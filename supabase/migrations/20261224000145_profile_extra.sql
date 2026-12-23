-- Gender and languages show on the profile; the birthday stays private to its owner.
alter table public.profiles add column if not exists gender text check (gender in ('male', 'female', 'other'));
alter table public.profiles add column if not exists languages text[] check (coalesce(array_length(languages, 1), 0) <= 6);
grant update (gender, languages) on public.profiles to authenticated;

-- profile_private already exists (email, phone, …). Its owner may write the birthday and nothing else:
-- the other columns (phone_verified above all) stay server-only.
alter table public.profile_private add column if not exists birthday date check (birthday > date '1900-01-01');
drop policy if exists profile_private_own_insert on public.profile_private;
create policy profile_private_own_insert on public.profile_private for insert to authenticated with check (user_id = auth.uid());
drop policy if exists profile_private_own_update on public.profile_private;
create policy profile_private_own_update on public.profile_private for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
grant insert (user_id, birthday), update (user_id, birthday) on public.profile_private to authenticated;
