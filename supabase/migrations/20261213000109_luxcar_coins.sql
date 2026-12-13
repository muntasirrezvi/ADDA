-- Luxury Car coins: 1K, 10K, 100K, 1M, 5M, 10M, 50M (minimum bet 1K)
insert into public.app_settings(key, value) values ('luxcar_chips', '[1000, 10000, 100000, 1000000, 5000000, 10000000, 50000000]'), ('luxcar_min_bet', '1000')
on conflict (key) do update set value = excluded.value;
