-- Room Rocket: gift coins needed to launch each level (Rezvi, 31 Dec 2026).
update public.app_settings set value = '[2500000, 5000000, 10000000, 25000000, 50000000]'::jsonb
 where key = 'rocket_levels';
