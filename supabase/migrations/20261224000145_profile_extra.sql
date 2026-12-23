-- Gender and languages show on the profile; the birthday stays private to its owner.
alter table public.profiles add column if not exists gender text check (gender in ('male', 'female', 'other'));
alter table public.profiles add column if not exists languages text[] check (coalesce(array_length(languages, 1), 0) <= 6);
grant update (gender, languages) on public.profiles to authenticated;

create table if not exists public.profile_private (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  birthday date check (birthday > date '1900-01-01')
);
alter table public.profile_private enable row level security;
create policy profile_private_own on public.profile_private for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update on public.profile_private to authenticated;
