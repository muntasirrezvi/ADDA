-- Logged-out visitors (anon) can no longer call admin functions or internal trigger helpers.
-- (Each admin function already checks the caller's role inside; this closes the door before that.)
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.prosecdef
      and (p.proname like 'admin\_%' or p.prorettype = 'trigger'::regtype
           or p.proname in ('_auto_archive_test','_wallet_ping','_welcome_reward','_level_reward_hook'))
  loop
    execute format('revoke execute on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated, service_role', r.sig);
  end loop;
end $$;
alter default privileges in schema public revoke execute on functions from anon;
alter default privileges in schema public grant execute on functions to authenticated, service_role;
