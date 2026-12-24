-- The owner adds the company's bKash number and bank account from inside the app.
create or replace function public.owner_save_pay_number(p_method text, p_number text, p_name text default null, p_type text default 'personal')
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); num text := btrim(coalesce(p_number, ''));
begin
  if not is_super_admin() or not exists (select 1 from profiles where id = me and role = 'admin') then
    raise exception 'only the owner can set payment numbers';
  end if;
  if p_method not in ('bkash', 'bank') then raise exception 'choose bKash or bank'; end if;
  if p_type not in ('personal', 'agent', 'merchant') then raise exception 'choose an account type'; end if;
  if num <> '' and length(num) < 6 then raise exception 'that number is too short'; end if;
  update agent_pay_accounts set active = false where agent_id = me and method = p_method;
  if num = '' then return; end if;
  insert into agent_pay_accounts(agent_id, method, currency, account_number, account_name, account_type, instructions, active)
  values (me, p_method, 'BDT', num, nullif(btrim(p_name), ''), p_type,
          case when p_method = 'bkash' then 'Use Send Money. Do not Cash Out.' else 'Put your Adda ID in the reference.' end, true);
  insert into agent_stock(agent_id, accepts_topups) values (me, true) on conflict (agent_id) do update set accepts_topups = true;
  perform _audit('pay_number', p_method, '{}'::jsonb);
end $$;
revoke all on function public.owner_save_pay_number(text,text,text,text) from public, anon;
grant execute on function public.owner_save_pay_number(text,text,text,text) to authenticated;
