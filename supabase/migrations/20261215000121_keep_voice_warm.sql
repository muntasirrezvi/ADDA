-- Keep the voice token function warm: a cold start adds ~1.5 s before a call or room has sound.
-- A tiny request every minute (with the public anon key it is answered "not signed in" in ~70 ms).
do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') and exists (select 1 from pg_extension where extname = 'pg_net') then
    if not exists (select 1 from cron.job where jobname = 'voice-warm') then
      perform cron.schedule('voice-warm', '* * * * *', $job$
        select net.http_post(
          url := 'https://ibdbpughjswrxwkqfufj.supabase.co/functions/v1/agora-token',
          headers := '{"Content-Type":"application/json","Authorization":"Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImliZGJwdWdoanN3cnh3a3FmdWZqIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTU2MjA2ODcsImV4cCI6MjExMTE5NjY4N30.iPLYBtI_vOh_ZgnNc9d6zFIXxNHNSrwsG0LrIx-6HHU"}'::jsonb,
          body := '{"kind":"warm"}'::jsonb)
      $job$);
    end if;
  end if;
end $$;
