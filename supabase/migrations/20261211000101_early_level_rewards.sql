-- Small, frequent rewards for new users: a welcome gift at Lv 1 (on sign-up), then Lv 2, 3, 5, 10, 15, 20, 25
alter table public.level_rewards add column if not exists theme text;

insert into public.level_rewards(kind, level, coins, vip, vip_days, items, theme) values
  ('level', 1,  10000,   0, 0, '[["frame_laurel", 3]]', null),
  ('level', 2,  30000,   0, 0, '[["ent_city_car", 3]]', null),
  ('level', 3,  50000,   0, 0, '[["frame_ice", 3]]', null),
  ('level', 5,  150000,  0, 0, '[["frame_rose", 5], ["ent_super_bike", 3]]', 'galaxy'),
  ('level', 10, 300000,  0, 0, '[["frame_royal", 7], ["ent_yellow_ferrari", 3]]', 'aurora'),
  ('level', 15, 500000,  0, 0, '[["ent_silver", 7]]', null),
  ('level', 20, 1000000, 1, 3, '[["pframe_celestial", 7]]', null),
  ('level', 25, 2000000, 2, 3, '[["frame_galaxy", 7]]', null)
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
  if r.theme is not null then
    insert into user_themes(user_id, theme_id) values (p_user, r.theme) on conflict do nothing;
  end if;
  for it in select * from jsonb_array_elements(r.items) loop
    perform _give_item(p_user, it->>0, (it->>1)::int);
  end loop;
  perform _notify(p_user,
    case p_kind when 'level' then 'Lv ' || p_level || ' reward unlocked 🎁' else 'Wealth Lv ' || p_level || ' reward unlocked 💎' end,
    'Your reward is in your account and backpack now.', jsonb_build_object('type', 'level_reward', 'kind', p_kind, 'level', p_level));
end $$;

create or replace function public.level_rewards_info()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('level', (select user_level from profiles where id = auth.uid()),
    'rewards', coalesce(jsonb_agg(jsonb_build_object('level', r.level, 'coins', r.coins, 'vip', r.vip, 'vip_days', r.vip_days, 'items', r.items, 'theme', r.theme,
      'claimed', exists (select 1 from reward_claims c where c.user_id = auth.uid() and c.kind = 'level' and c.level = r.level)) order by r.level), '[]'))
  from level_rewards r where r.kind = 'level'
$$;

-- the welcome gift: Lv 1 reward the moment the account (and its wallet) is made
create or replace function public._welcome_reward() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  begin
    perform _grant_level_reward(new.user_id, 'level', 1);
  exception when others then null;  -- never block a sign-up
  end;
  return null;
end $$;
do $$ begin
  if not exists (select 1 from pg_trigger where tgname = 'wallets_welcome_reward') then
    create trigger wallets_welcome_reward after insert on public.wallets for each row execute function public._welcome_reward();
  end if;
end $$;
