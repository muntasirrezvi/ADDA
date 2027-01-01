-- A room Lucky Bag is paid for with bought coins only, so what nobody grabbed goes back as bought coins.
-- Event bags (event_bag_create) may use free coins: they carry no mark and return as before.
do $$
declare d text; o text;
begin
  o := pg_get_functiondef('public.party_create(bigint,text,jsonb)'::regprocedure);
  d := replace(o, $a$'left_count', cnt,$a$, $b$'left_count', cnt, 'bought', true,$b$);
  if d = o then raise exception 'party_create: text to change not found'; end if;
  execute d;

  o := pg_get_functiondef('public.party_tidy(bigint)'::regprocedure);
  d := replace(o, $a$'luckybag_return', g.id::text, '{}');$a$, $b$'luckybag_return', g.id::text, '{}');
      if coalesce((g.state->>'bought')::boolean, false) then perform _mark_paid(g.host_id, (g.state->>'left')::bigint); end if;$b$);
  if d = o then raise exception 'party_tidy: text to change not found'; end if;
  execute d;
end $$;
