-- Carrom looks like the new design: bigger coins and striker (the physics in the app and in the
-- carrom-shot function use .027 and .036). The opening layout is the same hexagon as the design,
-- and coins put back on the board are spaced for the bigger size.
create or replace function public._carrom_rack() returns jsonb
language plpgsql immutable set search_path = public as $$
declare r numeric := 0.027; c jsonb := jsonb_build_array(jsonb_build_object('i', 0, 'c', 'q', 'x', 0.5, 'y', 0.5)); n int := 1; a numeric; d numeric;
begin
  for k in 0 .. 5 loop
    a := radians(16 + k * 60);
    c := c || jsonb_build_object('i', n, 'c', case when k % 2 = 0 then 'b' else 'w' end,
                                 'x', round((0.5 + 2.04 * r * cos(a))::numeric, 5), 'y', round((0.5 + 2.04 * r * sin(a))::numeric, 5));
    n := n + 1;
  end loop;
  for k in 0 .. 11 loop
    a := radians(16 + k * 30);
    d := case when k % 2 = 0 then 4.08 else 3.56 end;
    c := c || jsonb_build_object('i', n, 'c', case when k % 2 = 0 then 'w' else 'b' end,
                                 'x', round((0.5 + d * r * cos(a))::numeric, 5), 'y', round((0.5 + d * r * sin(a))::numeric, 5));
    n := n + 1;
  end loop;
  return c;
end $$;
revoke all on function public._carrom_rack() from public, anon, authenticated;

do $$
declare d text; n text;
begin
  select pg_get_functiondef(oid) into d from pg_proc where pronamespace = 'public'::regnamespace and proname = '_carrom_shot';
  n := replace(replace(replace(d, '0.548', '0.556'), '0.452', '0.444'), '.548', '.556');
  if n = d then raise exception '_carrom_shot: nothing to change'; end if;
  execute n;
end $$;
