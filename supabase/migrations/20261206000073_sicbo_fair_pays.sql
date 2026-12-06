-- Sic Bo: fairer payouts (about 95% back on every box, like the other live games):
-- totals x7.6–x68, any triple x34, single number x2 / x3 / x12.
create or replace function public._sicbo_mult(k text, res text) returns numeric language plpgsql immutable as $$
declare d1 int := substr(res, 1, 1)::int; d2 int := substr(res, 2, 1)::int; d3 int := substr(res, 3, 1)::int;
        s int := d1 + d2 + d3; tr boolean := d1 = d2 and d2 = d3; n int;
        tot numeric[] := array[0,0,0,68,34,20,13.5,9.8,8.2,7.6,7.6,8.2,9.8,13.5,20,34,68];
begin
  if k = 'big' then return case when not tr and s >= 11 then 2 else 0 end; end if;
  if k = 'small' then return case when not tr and s <= 10 then 2 else 0 end; end if;
  if k = 'odd' then return case when not tr and s % 2 = 1 then 2 else 0 end; end if;
  if k = 'even' then return case when not tr and s % 2 = 0 then 2 else 0 end; end if;
  if k = 'any_triple' then return case when tr then 34 else 0 end; end if;
  if k like 'total_%' then return case when substr(k, 7)::int = s then tot[s] else 0 end; end if;
  if k like 'single_%' then
    n := (d1 = substr(k, 8)::int)::int + (d2 = substr(k, 8)::int)::int + (d3 = substr(k, 8)::int)::int;
    return case n when 1 then 2 when 2 then 3 when 3 then 12 else 0 end;
  end if;
  return 0;
end $$;
