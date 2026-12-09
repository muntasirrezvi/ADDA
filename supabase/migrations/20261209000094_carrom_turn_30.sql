-- Carrom: 30 seconds a turn (20 was too short for new players)
update public.app_settings set value = '30'::jsonb where key = 'carrom_turn_seconds';
