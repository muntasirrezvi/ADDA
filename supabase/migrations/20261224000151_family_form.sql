-- Create family as in the approved prototype: a badge, a slogan, a minimum level and who can join.
alter table public.families add column if not exists emblem text not null default 'shieldfam';
alter table public.families add column if not exists min_level int not null default 0;
alter table public.families drop constraint if exists families_join_mode_check;
alter table public.families add constraint families_join_mode_check check (join_mode in ('apply', 'open', 'invite'));

drop function if exists public.family_create(text, text, text);

CREATE OR REPLACE FUNCTION public.family_create(p_name text, p_tag text, p_notice text DEFAULT ''::text, p_emblem text DEFAULT 'shieldfam'::text, p_min_level integer DEFAULT 0, p_join_mode text DEFAULT 'apply'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me uuid := auth.uid(); cost bigint := setting_num('family_create_cost', 1000000); w wallets; f families;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if (_fam_mine(me)).id is not null then raise exception 'Leave your current family first'; end if;
  p_name := trim(p_name); p_tag := upper(trim(p_tag));
  if char_length(p_name) < 2 or char_length(p_name) > 20 then raise exception 'Family name must be 2 to 20 letters'; end if;
  if char_length(p_tag) < 1 or char_length(p_tag) > 5 then raise exception 'Tag must be 1 to 5 letters'; end if;
  if exists (select 1 from families where lower(name) = lower(p_name) and status = 'active') then raise exception 'That family name is taken'; end if;
  if p_emblem not in ('shieldfam', 'trophycup', 'starmedal', 'swords', 'crystal', 'heroglobe') then p_emblem := 'shieldfam'; end if;
  if p_min_level not in (0, 5, 10, 20) then p_min_level := 0; end if;
  if p_join_mode not in ('apply', 'open', 'invite') then p_join_mode := 'apply'; end if;
  select * into w from wallets where user_id = me for update;
  if w.coins < cost then raise exception 'Creating a family costs % coins but you have %', cost, w.coins; end if;
  perform _wallet_add(me, -cost, 0, 'family_create', null, jsonb_build_object('name', p_name));
  insert into families(name, tag, notice, owner_id, emblem, min_level, join_mode) values (p_name, p_tag, left(coalesce(p_notice, ''), 200), me, p_emblem, p_min_level, p_join_mode) returning * into f;
  perform _fam_add(f.id, me, 'owner');
  return _fam_json(f);
end $function$;

CREATE OR REPLACE FUNCTION public.family_apply(p_family bigint)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare me uuid := auth.uid(); f families;
begin
  if me is null or not active_user(me) then raise exception 'account restricted'; end if;
  if (_fam_mine(me)).id is not null then raise exception 'Leave your current family first'; end if;
  select * into f from families where id = p_family and status = 'active';
  if not found then raise exception 'Family not found'; end if;
  if f.join_mode = 'invite' then raise exception 'This family is invite only'; end if;
  if coalesce((select user_level from profiles where id = me), 1) < f.min_level then raise exception 'You need level % to join this family', f.min_level; end if;
  if f.join_mode = 'open' then
    perform _fam_add(f.id, me, 'member');
    return 'joined';
  end if;
  insert into family_requests(family_id, user_id) values (f.id, me) on conflict do nothing;
  perform _notify(m.user_id, 'Family request', coalesce((select username from profiles where id = me), 'Someone') || ' wants to join ' || f.name, jsonb_build_object('action', 'family'))
     from family_members m where m.family_id = f.id and m.left_at is null and m.role in ('owner', 'elder');
  return 'applied';
end $function$;

CREATE OR REPLACE FUNCTION public.family_update(p_notice text DEFAULT NULL::text, p_join_mode text DEFAULT NULL::text, p_tag text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare mine family_members := _fam_mine(auth.uid());
begin
  if mine.id is null or mine.role not in ('owner', 'elder') then raise exception 'Only the owner and elders can edit the family'; end if;
  if p_join_mode is not null and p_join_mode not in ('apply', 'open', 'invite') then raise exception 'bad join mode'; end if;
  if p_tag is not null and (char_length(trim(p_tag)) < 1 or char_length(trim(p_tag)) > 5 or mine.role <> 'owner') then raise exception 'Only the owner can change the tag (1 to 5 letters)'; end if;
  update families set notice = coalesce(left(p_notice, 200), notice), join_mode = coalesce(p_join_mode, join_mode),
         tag = coalesce(upper(trim(p_tag)), tag) where id = mine.family_id;
  if p_tag is not null then
    update profiles set family_tag = upper(trim(p_tag)) where family_id = mine.family_id;
  end if;
end $function$;

CREATE OR REPLACE FUNCTION public._fam_json(f families)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', f.id, 'name', f.name, 'tag', f.tag, 'notice', f.notice, 'avatar_preset', f.avatar_preset,
    'owner_id', f.owner_id, 'owner', (select username from profiles where id = f.owner_id),
    'level', _fam_level(f.points_total), 'seats', _fam_seats(f.points_total),
    'points_total', f.points_total, 'points_week', case when f.week = _fam_week() then f.points_week else 0 end,
    'members', (select count(*) from family_members where family_id = f.id and left_at is null),
    'join_mode', f.join_mode, 'emblem', f.emblem, 'min_level', f.min_level)
$function$;

revoke all on function public.family_create(text, text, text, text, int, text) from public, anon;
grant execute on function public.family_create(text, text, text, text, int, text) to authenticated;
