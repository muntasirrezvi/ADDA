-- Admin users page: every user, A–Z or newest, page by page, plus an archive for test-drive accounts.
alter table public.profiles add column if not exists archived_at timestamptz;

-- test-drive accounts (made by the automatic tests) go straight into the archive
create or replace function public._auto_archive_test() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from auth.users u where u.id = new.id and u.email ilike '%@adda-test.dev') then
    new.archived_at := now();
  end if;
  return new;
end $$;
do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'profiles_auto_archive') then
    create trigger profiles_auto_archive before insert on public.profiles for each row execute function public._auto_archive_test();
  end if;
end $$;

create or replace function public.admin_list_users(p_q text default '', p_archived boolean default false, p_sort text default 'name', p_offset int default 0, p_limit int default 50)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare tot bigint; rows jsonb;
begin
  if not is_admin() then raise exception 'admins only'; end if;
  with f as (
    select p.*, pp.email, pp.phone, w.coins, w.diamonds
      from profiles p left join profile_private pp on pp.user_id = p.id left join wallets w on w.user_id = p.id
     where (p.archived_at is not null) = p_archived
       and (coalesce(p_q, '') = '' or p.username ilike '%' || p_q || '%' or (is_owner() and pp.email ilike '%' || p_q || '%')
            or pp.phone ilike '%' || p_q || '%' or p.public_id::text = p_q)
  )
  select (select count(*) from f),
         coalesce((select jsonb_agg(jsonb_build_object(
            'id', id, 'public_id', public_id, 'username', username,
            'email', case when is_owner() then email else _mask_email(email) end, 'phone', phone, 'role', role,
            'coins', coins, 'diamonds', diamonds, 'lifetime_usd', lifetime_usd, 'wealth_level', wealth_level, 'verified', verified,
            'banned_until', banned_until, 'deleted_at', deleted_at, 'created_at', created_at, 'archived_at', archived_at) order by rn)
           from (select f.*, row_number() over (order by case when p_sort = 'new' then null else lower(f.username) end, f.created_at desc) rn
                   from f order by rn offset greatest(p_offset, 0) limit least(greatest(p_limit, 1), 200)) t), '[]'::jsonb)
    into tot, rows;
  return jsonb_build_object('total', tot, 'rows', rows,
    'active', (select count(*) from profiles where archived_at is null),
    'archived', (select count(*) from profiles where archived_at is not null));
end $$;
revoke all on function public.admin_list_users(text, boolean, text, int, int) from public, anon;
grant execute on function public.admin_list_users(text, boolean, text, int, int) to authenticated;

-- move users into / out of the archive; p_tests = every test-drive account at once
create or replace function public.admin_archive_users(p_ids uuid[] default null, p_on boolean default true, p_tests boolean default false)
returns int language plpgsql security definer set search_path = public as $$
declare n int;
begin
  if not is_admin() then raise exception 'admins only'; end if;
  update profiles p set archived_at = case when p_on then coalesce(p.archived_at, now()) end
   where (p_ids is not null and p.id = any(p_ids))
      or (p_tests and exists (select 1 from auth.users u where u.id = p.id and u.email ilike '%@adda-test.dev'));
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.admin_archive_users(uuid[], boolean, boolean) from public, anon;
grant execute on function public.admin_archive_users(uuid[], boolean, boolean) to authenticated;

-- the test accounts made so far go to the archive now
update public.profiles p set archived_at = now()
 where archived_at is null and exists (select 1 from auth.users u where u.id = p.id and u.email ilike '%@adda-test.dev');
