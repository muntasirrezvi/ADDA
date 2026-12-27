-- 1) A new theme was hidden under the room's own photo when a room admin (not the owner) picked it:
--    changing the theme now takes the photo off, whoever changes it.
do $mig$
declare d text; old text := 'if r.theme = p_theme then return';
begin
  d := pg_get_functiondef('public.room_set_theme(bigint,text)'::regprocedure);
  if position('set bg_url = null' in d) > 0 then return; end if;
  if position(old in d) = 0 then raise exception 'room_set_theme: place not found'; end if;
  execute replace(d, old, 'update rooms set bg_url = null where id = p_room and bg_url is not null;' || chr(10) || '  ' || old);
end $mig$;

-- 2) The rows behind each card on the console overview
create or replace function public.admin_overview_detail(p_kind text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  today timestamptz := date_trunc('day', now() at time zone 'Asia/Dhaka') at time zone 'Asia/Dhaka';
  money boolean := exists (select 1 from profiles where id = auth.uid() and role in ('admin', 'superintendent'));
begin
  if not is_admin() then raise exception 'staff only'; end if;
  if p_kind = 'revenue' then
    if not money then raise exception 'not allowed'; end if;
    return (select coalesce(jsonb_agg(x order by x.at desc), '[]') from (
      select p.id user_id, p.username "user", 'Agent stock' as "from", s.bdt, s.created_at at
        from agent_stock_purchases s left join profiles p on p.id = s.agent_id where s.created_at >= today
      union all select p.id, p.username, 'Online payment', c.usd * 122, y.paid_at
        from payments y join coin_packs c on c.id = y.pack_id left join profiles p on p.id = y.user_id where y.status = 'paid' and y.paid_at >= today
      union all select p.id, p.username, 'Top-up order', case when t.currency = 'BDT' then t.amount else t.amount * 122 end, t.handled_at
        from topup_orders t join profiles a on a.id = t.agent_id and a.is_owner left join profiles p on p.id = t.user_id
        where t.status = 'approved' and t.handled_at >= today) x);
  elsif p_kind = 'topups' then
    return (select coalesce(jsonb_agg(x order by x.at desc), '[]') from (
      select p.id user_id, p.username "user", t.coins, t.amount, t.currency, t.method, g.username agent, t.handled_at at
        from topup_orders t left join profiles p on p.id = t.user_id left join profiles g on g.id = t.agent_id
        where t.status = 'approved' and t.handled_at >= today limit 200) x);
  elsif p_kind = 'online' then
    return (select coalesce(jsonb_agg(x order by x.room, x."user"), '[]') from (
      select distinct p.id user_id, p.username "user", p.public_id, r.name room, r.id room_id
        from room_presence v join profiles p on p.id = v.user_id join rooms r on r.id = v.room_id
        where v.left_at is null and v.last_ping > now() - interval '90 seconds') x);
  elsif p_kind = 'new_users' then
    return (select coalesce(jsonb_agg(x order by x.at desc), '[]') from (
      select id user_id, username "user", public_id, country, created_at at from profiles where created_at >= today order by created_at desc limit 300) x);
  elsif p_kind = 'reports' then
    return (select coalesce(jsonb_agg(x order by x.at desc), '[]') from (
      select t.id user_id, coalesce(t.username, 'room ' || r.target_room, 'reel') "user", r.reason, r.details, p.username reported_by, r.created_at at
        from reports r left join profiles t on t.id = r.target_user left join profiles p on p.id = r.reporter_id where r.status = 'new' order by r.created_at desc limit 200) x);
  end if;
  raise exception 'unknown card';
end $$;
revoke all on function public.admin_overview_detail(text) from public, anon;
grant execute on function public.admin_overview_detail(text) to authenticated;
