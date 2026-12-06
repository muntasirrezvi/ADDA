-- Store presents: pick from your people (friends, CP, following, followers) instead of typing an ID, and add a message.

-- people you can send presents to, closest first (CP / close friends, then mutual follows, then the rest)
create or replace function public.my_people(p_q text default null)
returns jsonb language sql stable security definer set search_path = public as $$
  with me as (select auth.uid() as id),
  rel as (
    select case when r.from_id = me.id then r.to_id else r.from_id end as uid, min(case r.kind when 'cp' then 0 else 1 end) as rank
      from relationships r, me where r.status = 'accepted' and me.id in (r.from_id, r.to_id) group by 1),
  fo as (select followee_id as uid from user_follows, me where follower_id = me.id),
  fi as (select follower_id as uid from user_follows, me where followee_id = me.id),
  ppl as (
    select uid, min(rank) as rank from (
      select uid, rank from rel
      union all select fo.uid, case when exists (select 1 from fi where fi.uid = fo.uid) then 2 else 3 end from fo
      union all select uid, 4 from fi) x
    group by uid)
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'username', p.username, 'avatar_url', p.avatar_url,
            'avatar_preset', p.avatar_preset, 'public_id', p.public_id, 'fancy_id', case when p.fancy_until > now() then p.fancy_id end,
            'frame_id', p.frame_id, 'frame_until', p.frame_until, 'wealth_level', p.wealth_level,
            'tag', case ppl.rank when 0 then 'CP' when 1 then 'Close friend' when 2 then 'Friend' when 3 then 'Following' else 'Follower' end)
          order by ppl.rank, p.username), '[]'::jsonb)
    from ppl join profiles p on p.id = ppl.uid, me
   where p.deleted_at is null and p.id <> me.id
     and not exists (select 1 from blocks b where (b.blocker_id = p.id and b.blocked_id = me.id) or (b.blocker_id = me.id and b.blocked_id = p.id))
     and (coalesce(p_q, '') = '' or p.username ilike '%' || p_q || '%' or p.public_id::text = p_q or p.fancy_id::text = p_q)
   limit 200
$$;
revoke all on function public.my_people(text) from public, anon;
grant execute on function public.my_people(text) to authenticated;

create or replace function public.store_purchase(p_item text, p_days int, p_to uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid(); target uuid := coalesce(p_to, auth.uid());
  kind text; name text; p7 bigint; p30 bigint; vip int; cur text; style boolean := false;
  price bigint; w wallets; until timestamptz; t profiles; wearing boolean; buyer text;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if p_days not in (3, 7, 14, 15, 30) then raise exception 'pick 7, 14 or 30 days'; end if;
  select i.kind, i.name, i.price_7, i.price_30, i.min_vip, i.currency into kind, name, p7, p30, vip, cur from store_items i where i.id = p_item and i.active;
  if not found then
    select i.kind, i.name, i.price_7, i.price_30, i.min_vip, i.currency into kind, name, p7, p30, vip, cur from style_items i where i.id = p_item and i.active;
    if not found then raise exception 'item not found'; end if;
    style := true;
  end if;
  if p_to is not null then
    if p_to = me then raise exception 'pick someone else to send it to'; end if;
    if not active_user(p_to) then raise exception 'this person can''t receive presents right now'; end if;
    if exists (select 1 from blocks where (blocker_id = p_to and blocked_id = me) or (blocker_id = me and blocked_id = p_to)) then
      raise exception 'you can''t send presents to this person';
    end if;
  end if;
  select * into t from profiles where id = target;
  if vip > 0 and (t.vip_until is null or t.vip_until < now() or coalesce(t.vip_level, 0) < vip) then
    raise exception '%', case when p_to is null then format('this item needs VIP %s', vip) else format('this item needs VIP %s — they don''t have it', vip) end;
  end if;
  price := _store_price(p7, p30, p_days);
  select * into w from wallets where user_id = me for update;
  if cur = 'diamonds' then
    if w.diamonds < price then raise exception 'not enough diamonds — this is a premium item'; end if;
    w := _wallet_add(me, 0, -price, 'store', p_item, jsonb_build_object('days', p_days, 'currency', 'diamonds', 'to', p_to));
  else
    if w.coins < price then raise exception 'insufficient coins'; end if;
    w := _wallet_add(me, -price, 0, 'store', p_item, jsonb_build_object('days', p_days, 'to', p_to));
  end if;
  if style then
    insert into user_style_items(user_id, item_id, expires_at) values (target, p_item, now() + make_interval(days => p_days))
    on conflict (user_id, item_id) do update set expires_at = greatest(user_style_items.expires_at, now()) + make_interval(days => p_days), bought_at = now()
    returning expires_at into until;
  else
    insert into user_items(user_id, item_id, expires_at) values (target, p_item, now() + make_interval(days => p_days))
    on conflict (user_id, item_id) do update set expires_at = greatest(user_items.expires_at, now()) + make_interval(days => p_days), bought_at = now()
    returning expires_at into until;
  end if;
  -- your own purchase goes on at once; a present goes on if they wear nothing of that kind
  wearing := case kind
    when 'frame' then t.frame_until > now() when 'crown' then t.crown_until > now() when 'entrance' then t.entrance_until > now()
    when 'mic' then t.mic_until > now() when 'bubble' then t.bubble_until > now() when 'float' then t.float_until > now() end;
  if p_to is null or not coalesce(wearing, false) then
    perform _store_wear(target, kind, p_item, until);
  end if;
  if p_to is not null then
    select username into buyer from profiles where id = me;
    perform _notify(p_to, 'You got a present 🎁', format('%s sent you %s for %s days. Find it in the Store.', buyer, name, p_days)
                      || coalesce(' 💬 "' || nullif(left(current_setting('adda.note', true), 120), '') || '"', ''),
                    jsonb_build_object('type', 'store_gift', 'item', p_item, 'kind', kind, 'from', me));
  end if;
  return jsonb_build_object('coins', w.coins, 'diamonds', w.diamonds, 'expires_at', until, 'to', p_to);
end $$;

-- send a present with an optional message (the message shows in their notification)
create or replace function public.store_send(p_item text, p_days int, p_to uuid, p_note text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if p_to is null then raise exception 'pick someone to send it to'; end if;
  perform set_config('adda.note', coalesce(left(trim(p_note), 120), ''), true);
  return store_purchase(p_item, p_days, p_to);
end $$;
revoke all on function public.store_send(text, int, uuid, text) from public, anon;
grant execute on function public.store_send(text, int, uuid, text) to authenticated;
