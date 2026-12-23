-- "Day": a photo, short video or text that friends or everyone can see for 24 hours.
-- And the paid parts of the meme maker (premium template, no watermark).

create table if not exists public.day_items (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('img', 'vid', 'txt')),
  url text not null default '',
  body text not null default '' check (char_length(body) <= 200),
  bg int not null default 0 check (bg between 0 and 5),
  caption text not null default '' check (char_length(caption) <= 80),
  audience text not null default 'all' check (audience in ('all', 'friends')),
  created_at timestamptz not null default now()
);
create index if not exists day_items_user_idx on public.day_items(user_id, created_at desc);
create index if not exists day_items_time_idx on public.day_items(created_at desc);

create table if not exists public.day_views (
  day_id bigint not null references public.day_items(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  liked boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (day_id, user_id)
);

create table if not exists public.day_mutes (
  user_id uuid not null references public.profiles(id) on delete cascade,
  muted_id uuid not null references public.profiles(id) on delete cascade,
  primary key (user_id, muted_id)
);

-- everything goes through the functions below
alter table public.day_items enable row level security;
alter table public.day_views enable row level security;
alter table public.day_mutes enable row level security;
revoke all on public.day_items, public.day_views, public.day_mutes from anon, authenticated;

create or replace function public._day_visible(d public.day_items, me uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select d.created_at > now() - interval '24 hours' and (d.user_id = me or (
    not exists (select 1 from blocks b where (b.blocker_id = d.user_id and b.blocked_id = me) or (b.blocker_id = me and b.blocked_id = d.user_id))
    and (d.audience = 'all' or (
      exists (select 1 from user_follows f where f.follower_id = me and f.followee_id = d.user_id)
      and exists (select 1 from user_follows f where f.follower_id = d.user_id and f.followee_id = me)))))
$$;

create or replace function public.day_add(p_kind text, p_url text default '', p_body text default '', p_bg int default 0,
                                          p_caption text default '', p_audience text default 'all')
returns bigint language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); new_id bigint;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if p_kind = 'txt' and length(btrim(coalesce(p_body, ''))) = 0 then raise exception 'write something first'; end if;
  -- a photo or video must be one this person uploaded
  if p_kind <> 'txt' and position('/' || me::text || '/' in coalesce(p_url, '')) = 0 then raise exception 'pick a photo or video'; end if;
  if (select count(*) from day_items where user_id = me and created_at > now() - interval '24 hours') >= 20 then
    raise exception 'your day is full — delete something first';
  end if;
  insert into day_items(user_id, kind, url, body, bg, caption, audience)
  values (me, p_kind, case when p_kind = 'txt' then '' else p_url end, left(btrim(coalesce(p_body, '')), 200),
          greatest(0, least(5, coalesce(p_bg, 0))), left(btrim(coalesce(p_caption, '')), 80), coalesce(p_audience, 'all'))
  returning id into new_id;
  return new_id;
end $$;

-- every day I may see, newest last inside each person; "views" only on my own
create or replace function public.day_feed()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x.created_at), '[]'::jsonb) from (
    select d.id, d.user_id, d.kind, d.url, d.body, d.bg, d.caption, d.audience, d.created_at,
           p.username, p.avatar_url,
           v.day_id is not null as seen, coalesce(v.liked, false) as liked,
           exists (select 1 from day_mutes m where m.user_id = auth.uid() and m.muted_id = d.user_id) as muted,
           case when d.user_id = auth.uid() then (select count(*) from day_views w where w.day_id = d.id and w.user_id <> auth.uid()) end as views
      from day_items d
      join profiles p on p.id = d.user_id
      left join day_views v on v.day_id = d.id and v.user_id = auth.uid()
     where auth.uid() is not null and d.created_at > now() - interval '24 hours' and _day_visible(d, auth.uid())
  ) x
$$;

create or replace function public.day_seen(p_id bigint, p_like boolean default null)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); d day_items;
begin
  if me is null then return; end if;
  select * into d from day_items where id = p_id;
  if not found or d.user_id = me or not _day_visible(d, me) then return; end if;
  insert into day_views(day_id, user_id, liked) values (p_id, me, coalesce(p_like, false))
  on conflict (day_id, user_id) do update set liked = coalesce(p_like, day_views.liked);
end $$;

create or replace function public.day_viewers(p_id bigint)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('user_id', v.user_id, 'username', p.username, 'avatar_url', p.avatar_url, 'liked', v.liked)
                            order by v.created_at desc), '[]'::jsonb)
    from day_views v join profiles p on p.id = v.user_id
   where v.day_id = p_id and exists (select 1 from day_items d where d.id = p_id and d.user_id = auth.uid())
$$;

create or replace function public.day_delete(p_id bigint)
returns void language sql security definer set search_path = public as $$
  delete from day_items where id = p_id and user_id = auth.uid()
$$;

create or replace function public.day_mute(p_user uuid, p_on boolean default true)
returns void language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or p_user = auth.uid() then return; end if;
  if p_on then insert into day_mutes(user_id, muted_id) values (auth.uid(), p_user) on conflict do nothing;
  else delete from day_mutes where user_id = auth.uid() and muted_id = p_user; end if;
end $$;

-- meme maker: a premium template costs 50,000 coins, removing the watermark (VIP only) 20,000
insert into public.app_settings(key, value) values ('meme_premium_price', '50000'), ('meme_nowm_price', '20000') on conflict (key) do nothing;

create or replace function public.meme_pay(p_premium boolean, p_nowm boolean)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); total bigint := 0; w wallets;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if p_premium then total := total + setting_num('meme_premium_price', 50000)::bigint; end if;
  if p_nowm then
    if not exists (select 1 from profiles where id = me and vip_until > now() and vip_level > 0) then
      raise exception 'removing the watermark needs an active VIP';
    end if;
    total := total + setting_num('meme_nowm_price', 20000)::bigint;
  end if;
  select * into w from wallets where user_id = me for update;
  if total > 0 then
    if w.coins < total then raise exception 'insufficient coins'; end if;
    w := _wallet_add(me, -total, 0, 'meme', 'meme', jsonb_build_object('premium', p_premium, 'no_watermark', p_nowm));
  end if;
  return jsonb_build_object('coins', w.coins, 'paid', total);
end $$;

revoke execute on function public._day_visible(public.day_items, uuid), public.day_add(text, text, text, int, text, text), public.day_feed(),
  public.day_seen(bigint, boolean), public.day_viewers(bigint), public.day_delete(bigint), public.day_mute(uuid, boolean),
  public.meme_pay(boolean, boolean) from public, anon;
grant execute on function public.day_add(text, text, text, int, text, text), public.day_feed(), public.day_seen(bigint, boolean),
  public.day_viewers(bigint), public.day_delete(bigint), public.day_mute(uuid, boolean), public.meme_pay(boolean, boolean) to authenticated;

-- memes are posted to Moments as PNG pictures
update storage.buckets set allowed_mime_types = array_append(allowed_mime_types, 'image/png')
 where id = 'reels' and allowed_mime_types is not null and not ('image/png' = any(allowed_mime_types));
