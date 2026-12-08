-- art queue: jobs can jump the line (priority), e.g. the new Cheers gift art and the premium items
alter table public.art_jobs add column if not exists priority int not null default 0;

create or replace function public.art_claim()
returns public.art_jobs language plpgsql security definer set search_path = public as $$
declare j art_jobs;
begin
  if (select count(*) from art_jobs where done_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc')
     >= setting_num('art_daily_cap', 20) then
    return null;
  end if;
  update art_jobs set status = 'queued' where status = 'working' and created_at < now() - interval '1 day' and tries < 3;
  select * into j from art_jobs where status = 'queued' and tries < 3 order by priority desc, id limit 1 for update skip locked;
  if not found then return null; end if;
  update art_jobs set status = 'working', tries = tries + 1 where id = j.id returning * into j;
  return j;
end $$;


-- Cheers gift without alcohol (juice glasses), first in line
insert into public.art_jobs(name, prompt, model, width, height, seed, status, tries, priority)
values ('friend_cheers',
  'Two tall glasses of fresh orange and mango juice clinking together in a toast, fruit slices on the rims, splashes and droplets, '
  || 'ultra detailed glossy premium 3D digital painting, luxury mobile game gift item, rich materials, soft magical glow and sparkles, '
  || 'centered, full object visible, isolated on solid pure black background, no alcohol, no beer, no text, no people, no logo',
  'flux-2-klein', 768, 768, 52, 'queued', 0, 10);
update public.art_jobs set priority = 5
 where status = 'queued' and name in ('frame_rose', 'frame_seraph', 'frame_peacock', 'frame_sakura', 'frame_serpent', 'frame_rosequeen',
                                      'gift_angel_wings', 'gift_pegasus', 'gift_diamond_swan', 'gift_peacock_throne', 'gift_sakura_palace');
