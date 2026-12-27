-- LiveKit keys may be kept in Supabase Vault (encrypted) under the names livekit_url, livekit_api_key and
-- livekit_api_secret. Only the server functions (service role) can read them. No key is written here.
create or replace function public.livekit_keys()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  return coalesce((select jsonb_object_agg(name, decrypted_secret) from vault.decrypted_secrets
    where name in ('livekit_url', 'livekit_api_key', 'livekit_api_secret')), '{}'::jsonb);
end $$;
revoke execute on function public.livekit_keys() from public, anon, authenticated;
grant execute on function public.livekit_keys() to service_role;
