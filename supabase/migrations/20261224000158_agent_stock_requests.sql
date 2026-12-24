-- Agents ask for coin stock from the console; the Super Admin approves after seeing the payment.
create table if not exists agent_stock_requests (
  id bigint generated always as identity primary key,
  agent_id uuid not null references profiles(id) on delete cascade,
  coins bigint not null check (coins > 0),
  bdt numeric not null check (bdt > 0),
  method text not null,
  trx_id text not null,
  status text not null default 'pending',
  handled_by uuid references profiles(id),
  created_at timestamptz not null default now(),
  handled_at timestamptz
);
create unique index if not exists agent_stock_requests_trx on agent_stock_requests(method, lower(trx_id)) where status <> 'rejected';
alter table agent_stock_requests enable row level security;
drop policy if exists stock_requests_read on agent_stock_requests;
create policy stock_requests_read on agent_stock_requests for select to authenticated using (agent_id = (select auth.uid()) or (select is_admin()));

create or replace function public.request_agent_stock(p_coins bigint, p_bdt numeric, p_method text, p_trx text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from profiles where id = auth.uid() and role = 'agent' and active_user(id)) then raise exception 'only agents can ask for coin stock'; end if;
  if coalesce(p_coins, 0) <= 0 or coalesce(p_bdt, 0) <= 0 then raise exception 'enter coins and taka'; end if;
  if length(trim(coalesce(p_trx, ''))) < 4 then raise exception 'write the transaction ID of your payment'; end if;
  if (select count(*) from agent_stock_requests where agent_id = auth.uid() and status = 'pending') >= 3 then raise exception 'you already have 3 requests waiting'; end if;
  insert into agent_stock_requests(agent_id, coins, bdt, method, trx_id) values (auth.uid(), p_coins, p_bdt, left(p_method, 20), left(trim(p_trx), 60));
end $$;

create or replace function public.admin_decide_stock_request(p_id bigint, p_ok boolean)
returns void language plpgsql security definer set search_path = public as $$
declare r agent_stock_requests;
begin
  if not is_owner() then raise exception 'only the Super Admin can release coin stock'; end if;
  select * into r from agent_stock_requests where id = p_id and status = 'pending' for update;
  if not found then raise exception 'this request is already handled'; end if;
  if p_ok then perform admin_stock_sale(r.agent_id, r.coins, r.bdt, r.method, r.trx_id, 'stock request ' || r.id); end if;
  update agent_stock_requests set status = case when p_ok then 'approved' else 'rejected' end, handled_by = auth.uid(), handled_at = now() where id = p_id;
  perform _notify(r.agent_id, 'Coin stock', case when p_ok then r.coins || ' coins added to your store.' else 'Your stock request was rejected. Check the payment and send it again.' end, '{"type":"wallet"}');
  if not p_ok then perform _audit('stock_request_rejected', r.agent_id::text, jsonb_build_object('coins', r.coins)); end if;
end $$;

revoke execute on function public.request_agent_stock(bigint, numeric, text, text), public.admin_decide_stock_request(bigint, boolean) from public, anon;
grant execute on function public.request_agent_stock(bigint, numeric, text, text), public.admin_decide_stock_request(bigint, boolean) to authenticated;

-- look inside a room from the console: who is there now and the latest chat
create or replace function public.admin_room_peek(p_room bigint)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not is_admin() then raise exception 'staff only'; end if;
  return jsonb_build_object(
    'people', (select coalesce(jsonb_agg(jsonb_build_object('username', p.username, 'public_id', p.public_id, 'avatar_url', p.avatar_url, 'avatar_preset', p.avatar_preset)), '[]')
               from room_presence r join profiles p on p.id = r.user_id where r.room_id = p_room and r.left_at is null and r.last_ping > now() - interval '90 seconds'),
    'chat', (select coalesce(jsonb_agg(x order by x.id), '[]') from (
               select m.id, p.username, m.body from room_messages m join profiles p on p.id = m.user_id where m.room_id = p_room and m.kind = 'text' order by m.id desc limit 20) x));
end $$;
revoke execute on function public.admin_room_peek(bigint) from public, anon;
grant execute on function public.admin_room_peek(bigint) to authenticated;

-- "online now" counts only people whose room ping is fresh
do $$ declare d text; begin
  select pg_get_functiondef(oid) into d from pg_proc where pronamespace = 'public'::regnamespace and proname = 'admin_overview';
  d := replace(d, 'count(distinct user_id) from room_presence', 'count(distinct user_id) from room_presence where left_at is null and last_ping > now() - interval ''90 seconds''');
  d := replace(d, 'count(distinct room_id) from room_presence', 'count(distinct room_id) from room_presence where left_at is null and last_ping > now() - interval ''90 seconds''');
  execute d;
end $$;
