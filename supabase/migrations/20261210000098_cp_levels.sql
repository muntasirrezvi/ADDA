-- CP levels 1-5: the couple grows by the gifts they send each other after becoming CP
insert into public.app_settings(key, value) values ('cp_levels', '[0, 1000000, 10000000, 50000000, 200000000]')
on conflict (key) do nothing;

create or replace function public.cp_info(p_user uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare u uuid := coalesce(p_user, auth.uid()); r relationships; other uuid; pts bigint := 0; lv int := 1; steps jsonb := setting_json('cp_levels', '[0]'); i int;
begin
  select * into r from relationships where kind = 'cp' and status = 'accepted' and u in (from_id, to_id) order by accepted_at desc limit 1;
  if not found then
    return jsonb_build_object('has', false, 'levels', steps);
  end if;
  other := case when r.from_id = u then r.to_id else r.from_id end;
  select coalesce(sum(-t.coins / greatest(jsonb_array_length(t.meta->'receivers'), 1)), 0) into pts
    from transactions t
   where t.kind = 'gift_sent' and t.created_at >= coalesce(r.accepted_at, r.created_at)
     and ((t.user_id = u and t.meta->'receivers' ? other::text) or (t.user_id = other and t.meta->'receivers' ? u::text));
  for i in 0 .. jsonb_array_length(steps) - 1 loop
    if pts >= (steps->>i)::bigint then lv := i + 1; end if;
  end loop;
  return jsonb_build_object('has', true, 'partner', other, 'since', coalesce(r.accepted_at, r.created_at), 'points', pts, 'level', lv,
    'next_at', case when lv < jsonb_array_length(steps) then (steps->>lv)::bigint end, 'levels', steps,
    'days', (now()::date - coalesce(r.accepted_at, r.created_at)::date) + 1);
end $$;
grant execute on function public.cp_info(uuid) to authenticated;
