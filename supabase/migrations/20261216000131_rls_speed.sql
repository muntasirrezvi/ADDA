-- Row security policies called auth.uid() once per row; wrapped in (select ...) it runs once per query.
do $$
declare r record; q text; w text; stmt text;
begin
  for r in select schemaname, tablename, policyname, qual, with_check from pg_policies where schemaname = 'public' loop
    q := regexp_replace(coalesce(r.qual, ''), '(?<!SELECT )auth\.(uid|jwt|role)\(\)', '(select auth.\1())', 'g');
    w := regexp_replace(coalesce(r.with_check, ''), '(?<!SELECT )auth\.(uid|jwt|role)\(\)', '(select auth.\1())', 'g');
    if q is distinct from coalesce(r.qual, '') or w is distinct from coalesce(r.with_check, '') then
      stmt := format('alter policy %I on %I.%I', r.policyname, r.schemaname, r.tablename);
      if r.qual is not null then stmt := stmt || format(' using (%s)', q); end if;
      if r.with_check is not null then stmt := stmt || format(' with check (%s)', w); end if;
      execute stmt;
    end if;
  end loop;
end $$;
