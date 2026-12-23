-- The design's 8-car wheel as its own game (older app versions keep using luxcar / carwheel).
-- The design shows x5 on three cars, but then covering all 8 cars would win 14% on average, so those pay x4.
-- The existing functions are patched in place: only the new game is added to their lists.
do $mig$
declare
  p record; d text; o text;
begin
  for p in select * from (values
    ('_wheel_base', 'when ''luxcar'' then 5000000000000', 'when ''luxcar'' then 5000000000000 when ''car8'' then 6000000000000'),
    ('_wheel_items', '(values', '(values (''car8'',''blue'',4::numeric,''x'',0),(''car8'',''white'',4,''x'',1),(''car8'',''green'',4,''x'',2),(''car8'',''red'',10,''x'',3),(''car8'',''black'',15,''x'',4),(''car8'',''orange'',20,''x'',5),(''car8'',''purple'',30,''x'',6),(''car8'',''yellow'',40,''x'',7),'),
    ('wheel_state', '''luxcar'')', '''luxcar'', ''car8'')'),
    ('wheel_bet', '''luxcar'')', '''luxcar'', ''car8'')'),
    ('wheel_bet', 'if p_game = ''luxcar'' then', 'if p_game = ''car8'' and coalesce(setting(''luxcar_enabled''), ''true''::jsonb) <> ''true''::jsonb then raise exception ''Luxury Car is closed right now''; end if; if p_game = ''luxcar'' then'),
    ('game_chest_claim', '''luxcar'')', '''luxcar'', ''car8'')'),
    ('ops_watch', '''luxcar'']', '''luxcar'', ''car8'']'),
    ('ops_watch', 'g.id < 6000000000000', 'g.id < 7000000000000')
  ) v(fn, old, new)
  loop
    select pg_get_functiondef(oid) into strict d from pg_proc where proname = p.fn and pronamespace = 'public'::regnamespace;
    if position(p.new in d) > 0 then continue; end if;
    if position(p.old in d) = 0 then raise exception 'cannot add car8 to %', p.fn; end if;
    execute replace(d, p.old, p.new);
  end loop;
end $mig$;
insert into public.app_settings(key, value) values ('car8_min_bet', '1000') on conflict (key) do nothing;
