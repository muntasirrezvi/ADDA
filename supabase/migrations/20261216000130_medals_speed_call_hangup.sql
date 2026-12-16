-- user_medals took ~1 s for active users and timed out (500) when the server was busy: index it (now ~35 ms).
create index if not exists transactions_user_kind_idx on public.transactions (user_id, kind) include (coins, diamonds, ref);
create index if not exists user_badges_user_idx on public.user_badges (user_id);

-- Both people hanging up at the same moment gave the second one an error: a call that is already over is just returned.
create or replace function public.update_call(p_call uuid, p_status text)
 returns calls language plpgsql security definer set search_path to 'public'
as $function$
declare me uuid := auth.uid(); c calls; secs int; label text;
begin
  select * into c from calls where id = p_call and me in (caller_id, callee_id) for update;
  if not found then raise exception 'call not found'; end if;
  if c.status in ('ended','missed','declined') then return c; end if;
  if p_status = 'active' and c.status = 'active' then return c; end if;
  if p_status = 'active' and c.status = 'ringing' and me = c.callee_id then
    update calls set status = 'active', started_at = now() where id = p_call returning * into c;
  elsif p_status = 'declined' and c.status = 'ringing' and me = c.callee_id then
    update calls set status = 'declined', ended_at = now() where id = p_call returning * into c;
  elsif p_status in ('ended','missed','declined') and c.status in ('ringing','active') then
    update calls set status = case when c.status = 'ringing' then 'missed' else 'ended' end, ended_at = now() where id = p_call returning * into c;
  else
    raise exception 'invalid call transition';
  end if;
  if c.status in ('ended','missed','declined') then
    label := case when c.type = 'video' then 'Video call' else 'Voice call' end;
    secs := coalesce(extract(epoch from (c.ended_at - c.started_at))::int, 0);
    insert into direct_messages(sender_id, receiver_id, kind, body, meta)
    values (c.caller_id, c.callee_id, 'call',
      case c.status when 'ended' then label || ' · ' || lpad((secs / 60)::text, 2, '0') || ':' || lpad((secs % 60)::text, 2, '0')
                    when 'declined' then label || ' declined' else 'Missed ' || lower(label) end,
      jsonb_build_object('call_id', c.id, 'seconds', secs));
  end if;
  return c;
end $function$;
