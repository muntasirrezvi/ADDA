-- Art studio queue: store/gift art drawn by AI on the server (Cloudflare Workers AI, keys stay in Edge secrets).
-- Only the database owner (migrations / SQL editor) can queue jobs; the art-worker function just works the queue.
do $$ begin
  create extension if not exists pg_net;
exception when others then
  raise notice 'pg_net not available here (local test database)';
end $$;

create table if not exists public.art_jobs (
  id bigserial primary key,
  name text not null,
  prompt text not null,
  model text not null default 'flux-2-klein',
  width int not null default 1024,
  height int not null default 1024,
  seed int not null default 7,
  status text not null default 'queued' check (status in ('queued', 'working', 'done', 'failed')),
  url text,
  error text,
  tries int not null default 0,
  created_at timestamptz not null default now(),
  done_at timestamptz
);
create index if not exists art_jobs_queue on public.art_jobs(status, id);
alter table public.art_jobs enable row level security;
revoke all on public.art_jobs from anon, authenticated;

insert into storage.buckets(id, name, public) values ('art', 'art', true) on conflict (id) do nothing;

insert into public.app_settings(key, value) values ('art_daily_cap', '20') on conflict (key) do nothing;

-- the worker claims jobs one at a time, at most art_daily_cap a day (UTC day = Cloudflare's free allowance day),
-- so photo avatars keep part of the allowance
create or replace function public.art_claim()
returns public.art_jobs language plpgsql security definer set search_path = public as $$
declare j art_jobs;
begin
  if (select count(*) from art_jobs where done_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc')
     >= setting_num('art_daily_cap', 20) then
    return null;
  end if;
  update art_jobs set status = 'queued' where status = 'working' and created_at < now() - interval '1 day' and tries < 3;
  select * into j from art_jobs where status = 'queued' and tries < 3 order by id limit 1 for update skip locked;
  if not found then return null; end if;
  update art_jobs set status = 'working', tries = tries + 1 where id = j.id returning * into j;
  return j;
end $$;
revoke all on function public.art_claim() from public, anon, authenticated;

-- kick the worker from SQL: select art_kick();
create or replace function public.art_kick()
returns bigint language plpgsql security definer set search_path = public as $$
begin
  return net.http_post(url := 'https://ibdbpughjswrxwkqfufj.supabase.co/functions/v1/art-worker',
                       body := '{}'::jsonb, headers := '{"Content-Type": "application/json"}'::jsonb, timeout_milliseconds := 150000);
end $$;
revoke all on function public.art_kick() from public, anon, authenticated;

grant execute on function public.art_claim() to service_role;
grant all on public.art_jobs to service_role;
grant usage, select on sequence public.art_jobs_id_seq to service_role;
