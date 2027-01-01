-- The picture someone has before choosing one follows their gender: avatar_preset 90 is the male avatar, 91 the female one.
create or replace function public._gender_avatar()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.avatar_url is null and new.avatar_preset in (0, 90, 91) then
    new.avatar_preset := case new.gender when 'male' then 90 when 'female' then 91 else 0 end;
  end if;
  return new;
end $$;
revoke execute on function public._gender_avatar() from public, anon, authenticated;

drop trigger if exists gender_avatar on public.profiles;
create trigger gender_avatar before insert or update of gender, avatar_url, avatar_preset on public.profiles
  for each row execute function public._gender_avatar();

-- people who never chose a picture
update public.profiles set avatar_preset = case gender when 'male' then 90 else 91 end
 where avatar_url is null and avatar_preset = 0 and gender in ('male', 'female');
