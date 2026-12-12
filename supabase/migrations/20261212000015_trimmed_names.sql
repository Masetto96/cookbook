-- A name of only spaces is no name. The profiles check counts the name with
-- its spaces trimmed (as private.allowed_emails.name already does), and a
-- sign-up name of only spaces falls through to the next source: the invite
-- list, then the part of the e-mail before the @.
-- The app's profile editor already trims and refuses an empty name, so apps
-- from before this are not affected.

-- A blank name becomes the username, or "Cook" where the username trips the
-- word filter (as in handle_new_user; the filter would refuse the update).
update public.profiles
   set display_name = case when public.find_banned_word(username) is null then username else 'Cook' end
 where char_length(btrim(display_name)) = 0;

-- Still at most 60 characters, spaces included.
alter table public.profiles
  drop constraint profiles_display_name_check,
  add constraint profiles_display_name_check
    check (char_length(display_name) <= 60 and char_length(btrim(display_name)) >= 1);

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  base_name text;
  candidate text;
  shown     text;
begin
  base_name := lower(regexp_replace(
    coalesce(new.raw_user_meta_data ->> 'username', split_part(new.email, '@', 1), 'cook'),
    '[^a-zA-Z0-9_]', '', 'g'));
  if char_length(base_name) < 3 then
    base_name := base_name || 'cook';
  end if;
  base_name := left(base_name, 24);

  candidate := base_name;
  while exists (select 1 from public.profiles where username = candidate) loop
    candidate := base_name || '_' || substr(md5(random()::text), 1, 4);
  end loop;

  shown := left(coalesce(
    nullif(btrim(new.raw_user_meta_data ->> 'display_name'), ''),
    (select btrim(a.name) from private.allowed_emails a
      where lower(btrim(a.email)) = lower(btrim(new.email))),
    split_part(new.email, '@', 1),
    candidate), 60);
  if public.find_banned_word(shown) is not null then
    shown := candidate;
  end if;
  if public.find_banned_word(shown) is not null then
    shown := 'Cook';
  end if;

  insert into public.profiles (id, username, display_name)
  values (new.id, candidate, shown);
  return new;
end;
$$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;
