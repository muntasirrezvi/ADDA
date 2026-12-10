-- Level rewards (ID level) and Wealth rewards (coins spent), given automatically the moment you reach the level.
create table if not exists public.level_rewards (
  kind text not null check (kind in ('level', 'wealth')),
  level int not null,
  coins bigint not null default 0,
  vip int not null default 0,          -- VIP level given for vip_days
  vip_days int not null default 0,
  items jsonb not null default '[]',   -- [[item_id, days], ...]
  primary key (kind, level)
);
alter table public.level_rewards enable row level security;
do $$ begin
  if not exists (select 1 from pg_policies where tablename = 'level_rewards' and policyname = 'level_rewards_read') then
    create policy level_rewards_read on public.level_rewards for select using (true);
  end if;
end $$;
grant select on public.level_rewards to authenticated;

create table if not exists public.reward_claims (
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null,
  level int not null,
  at timestamptz not null default now(),
  primary key (user_id, kind, level)
);
alter table public.reward_claims enable row level security;

insert into public.level_rewards(kind, level, coins, vip, vip_days, items) values
  ('level', 30, 10000000, 3, 7,  '[["frame_galaxy", 7]]'),
  ('level', 40, 50000000, 4, 14, '[["frame_seraph", 15]]'),
  ('level', 50, 70000000, 5, 14, '[["frame_angel", 30]]'),
  ('level', 60, 90000000, 5, 14, '[["pframe_imperial", 30]]'),
  ('level', 70, 110000000, 5, 14, '[]'),
  ('wealth', 3,  0, 0, 0, '[["frame_laurel", 7]]'),
  ('wealth', 5,  0, 0, 0, '[["frame_ice", 15], ["ent_silver", 7]]'),
  ('wealth', 10, 0, 0, 0, '[["frame_royal", 30], ["ent_ruby", 15]]'),
  ('wealth', 15, 0, 0, 0, '[["frame_diamond", 30], ["ent_black", 30]]'),
  ('wealth', 20, 0, 0, 0, '[["pframe_gold_flame", 30], ["ent_gold", 30]]'),
  ('wealth', 30, 0, 0, 0, '[["pframe_dragon", 30], ["ent_royal", 30]]'),
  ('wealth', 40, 0, 0, 0, '[["pframe_celestial", 30], ["ent_tiger", 30]]'),
  ('wealth', 50, 0, 0, 0, '[["pframe_inferno", 60], ["ent_rocket", 60]]')
on conflict (kind, level) do nothing;

create or replace function public._grant_level_reward(p_user uuid, p_kind text, p_level int)
returns void language plpgsql security definer set search_path = public as $$
declare r level_rewards; it jsonb; cur int;
begin
  select * into r from level_rewards where kind = p_kind and level = p_level;
  if not found then return; end if;
  insert into reward_claims(user_id, kind, level) values (p_user, p_kind, p_level) on conflict do nothing;
  if not found then return; end if;  -- already given
  if r.coins > 0 then
    perform _wallet_add(p_user, r.coins, 0, 'reward', 'level_reward', jsonb_build_object('kind', p_kind, 'level', p_level));
  end if;
  if r.vip > 0 and r.vip_days > 0 then
    select case when vip_until > now() then vip_level else 0 end into cur from profiles where id = p_user;
    update profiles set vip_level = greatest(coalesce(cur, 0), r.vip),
                        vip_until = greatest(coalesce(vip_until, now()), now()) + make_interval(days => r.vip_days)
     where id = p_user;
  end if;
  for it in select * from jsonb_array_elements(r.items) loop
    perform _give_item(p_user, it->>0, (it->>1)::int);
  end loop;
  perform _notify(p_user,
    case p_kind when 'level' then 'Lv ' || p_level || ' reward unlocked 🎁' else 'Wealth Lv ' || p_level || ' reward unlocked 💎' end,
    'Your reward is in your account and backpack now.', jsonb_build_object('type', 'level_reward', 'kind', p_kind, 'level', p_level));
end $$;
revoke all on function public._grant_level_reward(uuid, text, int) from public, anon, authenticated;

create or replace function public._level_reward_hook() returns trigger
language plpgsql security definer set search_path = public as $$
declare l int;
begin
  if coalesce(new.user_level, 1) > coalesce(old.user_level, 1) then
    for l in select level from level_rewards where kind = 'level' and level > coalesce(old.user_level, 1) and level <= new.user_level order by level loop
      perform _grant_level_reward(new.id, 'level', l);
    end loop;
  end if;
  if coalesce(new.wealth_level, 1) > coalesce(old.wealth_level, 1) then
    for l in select level from level_rewards where kind = 'wealth' and level > coalesce(old.wealth_level, 1) and level <= new.wealth_level order by level loop
      perform _grant_level_reward(new.id, 'wealth', l);
    end loop;
  end if;
  return null;
end $$;
do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'profiles_level_rewards') then
    create trigger profiles_level_rewards after update of user_level, wealth_level on public.profiles
      for each row execute function public._level_reward_hook();
  end if;
end $$;

-- coins needed in total for a wealth level (inverse of level_for)
create or replace function public.wealth_needed(p_level int) returns bigint
language sql immutable as $$ select ((greatest(p_level, 1)::bigint * greatest(p_level, 1) - greatest(p_level, 1)) * 1000000)::bigint $$;

-- everything the Wealth page shows
create or replace function public.wealth_info()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); p profiles;
begin
  select * into p from profiles where id = me;
  return jsonb_build_object(
    'level', coalesce(p.wealth_level, 1),
    'spent', coalesce(p.wealth_xp, 0),
    'this_level_at', wealth_needed(coalesce(p.wealth_level, 1)),
    'next_level', coalesce(p.wealth_level, 1) + 1,
    'next_level_at', wealth_needed(coalesce(p.wealth_level, 1) + 1),
    'rewards', coalesce((select jsonb_agg(jsonb_build_object('level', r.level, 'items', r.items, 'coins', r.coins,
                 'claimed', exists (select 1 from reward_claims c where c.user_id = me and c.kind = 'wealth' and c.level = r.level),
                 'at', wealth_needed(r.level)) order by r.level) from level_rewards r where r.kind = 'wealth'), '[]'),
    'history', coalesce((select jsonb_agg(h order by h.created_at desc) from (
                 select t.created_at, -t.coins as coins, t.kind, t.ref from transactions t
                  where t.user_id = me and t.coins < 0 and t.kind in ('gift_sent', 'store', 'theme', 'luckybag_send')
                  order by t.created_at desc limit 40) h), '[]'));
end $$;
grant execute on function public.wealth_info() to authenticated;

-- the Level page's "Rewards ahead"
create or replace function public.level_rewards_info()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('level', (select user_level from profiles where id = auth.uid()),
    'rewards', coalesce(jsonb_agg(jsonb_build_object('level', r.level, 'coins', r.coins, 'vip', r.vip, 'vip_days', r.vip_days, 'items', r.items,
      'claimed', exists (select 1 from reward_claims c where c.user_id = auth.uid() and c.kind = 'level' and c.level = r.level)) order by r.level), '[]'))
  from level_rewards r where r.kind = 'level'
$$;
grant execute on function public.level_rewards_info() to authenticated;
