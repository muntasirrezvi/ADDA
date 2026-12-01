-- Lucky gift jackpot: a small part of every lucky gift fills a worldwide pool; any lucky gift can hit it.
-- Seat coins: how many coins each person received in this room today (shown under their seat).

insert into public.app_settings(key, value) values
  ('lucky_jackpot_pct', '0.01'),
  ('lucky_jackpot_odds', '3000'),
  ('lucky_jackpot_min', '1000000')
on conflict (key) do nothing;

create table if not exists public.lucky_jackpot (
  id int primary key default 1 check (id = 1),
  pool bigint not null default 0,
  last_winner uuid references public.profiles(id) on delete set null,
  last_amount bigint,
  last_room bigint,
  last_at timestamptz
);
insert into public.lucky_jackpot(id) values (1) on conflict do nothing;
alter table public.lucky_jackpot enable row level security;
revoke all on public.lucky_jackpot from anon, authenticated;

create or replace function public._lucky_jackpot() returns trigger
language plpgsql security definer set search_path = public as $$
declare j lucky_jackpot; won bigint; uname text; rname text;
begin
  if new.sender_id is null or new.total <= 0 then return null; end if;
  if coalesce((select category from gifts where id = new.gift_id), '') <> 'lucky' then return null; end if;
  update lucky_jackpot set pool = pool + floor(new.total * setting_num('lucky_jackpot_pct', 0.01))::bigint where id = 1 returning * into j;
  if j.pool >= setting_num('lucky_jackpot_min', 1000000) and random() < 1.0 / greatest(setting_num('lucky_jackpot_odds', 3000), 1) then
    won := j.pool;
    update lucky_jackpot set pool = 0, last_winner = new.sender_id, last_amount = won, last_room = new.room_id, last_at = now() where id = 1;
    perform _wallet_add(new.sender_id, won, 0, 'lucky_jackpot', coalesce(new.room_id::text, ''), jsonb_build_object('gift', new.gift_id));
    select username into uname from profiles where id = new.sender_id;
    select name into rname from rooms where id = new.room_id;
    perform _notify(new.sender_id, 'JACKPOT! 🎰', 'You hit the lucky jackpot: ' || won || ' coins!', jsonb_build_object('room', new.room_id));
    if new.room_id is not null then
      insert into room_messages(room_id, user_id, kind, body) values (new.room_id, new.sender_id, 'system', 'hit the LUCKY JACKPOT 🎰 and won ' || won || ' coins!');
    end if;
    perform _banner('gift', new.room_id, new.sender_id, '🎰 ' || coalesce(uname, 'Someone') || ' hit the Lucky Jackpot!', won || ' coins won in ' || coalesce(rname, 'a room'));
  end if;
  return null;
exception when others then return null;  -- never block a gift
end $$;
create or replace trigger lucky_jackpot after insert on public.gift_events for each row execute function public._lucky_jackpot();

create or replace function public.lucky_jackpot_info()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('pool', j.pool, 'last_amount', j.last_amount, 'last_at', j.last_at,
                            'last_winner', (select username from profiles where id = j.last_winner))
    from lucky_jackpot j where id = 1
$$;

create index if not exists gift_events_room_time on public.gift_events(room_id, created_at);

create or replace function public.room_seat_coins(p_room bigint)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(receiver_id, coins), '{}'::jsonb)
    from (select receiver_id, sum(total)::bigint coins from gift_events
           where room_id = p_room and receiver_id is not null
             and created_at >= (_game_day()::timestamp at time zone 'Asia/Dhaka')
           group by receiver_id order by 2 desc limit 60) x
$$;

grant execute on function public.lucky_jackpot_info(), public.room_seat_coins(bigint) to authenticated;
revoke execute on function public.lucky_jackpot_info(), public.room_seat_coins(bigint) from public, anon;
