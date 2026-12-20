-- Opening the cookbook to everyone: usernames are private and random.
-- A username is "cook_" plus six random characters, never taken from the
-- e-mail. The display name is what people see and search for; where nobody
-- chose one it is the placeholder "Cook", and name_chosen says whether the
-- member picked their name (the app asks the others once).
-- email_confirmed mirrors auth.users.email_confirmed_at, so the people lists
-- (search_people, list_people, suggest_cooks) show only confirmed accounts
-- without reading auth.users. Both columns are added; nothing is renamed, so
-- apps from before this keep working.

alter table public.profiles
  add column name_chosen     boolean not null default false,
  add column email_confirmed boolean not null default false;

update public.profiles p
   set email_confirmed = true
  from auth.users u
 where u.id = p.id and u.email_confirmed_at is not null;

-- A random username that no profile has yet. It fits the profiles check
-- (^[a-z0-9_]{3,30}$).
create function private.random_username()
returns text
language plpgsql
set search_path = ''
as $$
declare
  candidate text;
begin
  loop
    candidate := 'cook_' || (
      select string_agg(substr('abcdefghijklmnopqrstuvwxyz0123456789',
                               1 + floor(random() * 36)::int, 1), '')
        from generate_series(1, 6));
    exit when not exists (select 1 from public.profiles where username = candidate);
  end loop;
  return candidate;
end;
$$;

revoke all on function private.random_username() from public, anon, authenticated;

-- A new profile: random username; the name is the one sent with the sign-up,
-- else the one on the invite list, else "Cook" (also where the word filter
-- objects). Only a name someone gave counts as chosen. Nothing is taken from
-- the e-mail.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  shown  text;
  chosen boolean := true;
begin
  shown := left(coalesce(
    nullif(btrim(new.raw_user_meta_data ->> 'display_name'), ''),
    (select nullif(btrim(a.name), '') from private.allowed_emails a
      where lower(btrim(a.email)) = lower(btrim(new.email)))), 60);
  if shown is null or public.find_banned_word(shown) is not null then
    shown := 'Cook';
    chosen := false;
  end if;

  insert into public.profiles (id, username, display_name, name_chosen, email_confirmed)
  values (new.id, private.random_username(), shown, chosen, new.email_confirmed_at is not null);
  return new;
end;
$$;

revoke execute on function public.handle_new_user() from public, anon, authenticated;

-- Confirming the e-mail address shows the member in the people lists.
create function private.sync_email_confirmed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.profiles
     set email_confirmed = (new.email_confirmed_at is not null)
   where id = new.id;
  return new;
end;
$$;

revoke all on function private.sync_email_confirmed() from public, anon, authenticated;

create trigger on_auth_user_confirmed
  after update of email_confirmed_at on auth.users
  for each row execute function private.sync_email_confirmed();

-- Members cannot touch the bookkeeping columns through the API: email_confirmed
-- is never theirs to set, and name_chosen only goes from false to true. A
-- changed display name counts as chosen, whatever a client sent (an app from
-- before this knows nothing of name_chosen). Fires after profiles_before_write.
create function public.profiles_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user = 'authenticated' then
    new.email_confirmed := old.email_confirmed;
    new.name_chosen := old.name_chosen
                    or new.name_chosen
                    or new.display_name is distinct from old.display_name;
  end if;
  return new;
end;
$$;

revoke execute on function public.profiles_guard() from public, anon, authenticated;

create trigger profiles_guard
  before update on public.profiles
  for each row execute function public.profiles_guard();

-- Existing members: a name that is only their e-mail prefix or old username
-- (ignoring case and punctuation) was never chosen; any other name was.
create function private.mark_unchosen_names()
returns void
language sql
set search_path = ''
as $$
  update public.profiles p
     set name_chosen = not (
           regexp_replace(lower(p.display_name), '[^a-z0-9]', '', 'g')
             in (regexp_replace(lower(split_part(coalesce(u.email, ''), '@', 1)), '[^a-z0-9]', '', 'g'),
                 regexp_replace(lower(p.username), '[^a-z0-9]', '', 'g')))
    from auth.users u
   where u.id = p.id;
$$;

revoke all on function private.mark_unchosen_names() from public, anon, authenticated;

select private.mark_unchosen_names();

update public.profiles set username = private.random_username();

-- Same signatures and columns, so their grants are kept.
create or replace function public.search_people(q text)
returns table (
  id            uuid,
  username      text,
  display_name  text,
  avatar_key    text,
  avatar_color  text,
  recipe_count  bigint
)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id,
         p.username,
         p.display_name,
         p.avatar_key,
         p.avatar_color,
         (select count(*) from public.recipes r where r.author_id = p.id) as recipe_count
    from public.profiles p
   where nullif(btrim(q), '') is not null
     and p.email_confirmed
     and strpos(lower(p.display_name), lower(btrim(q))) > 0
   order by recipe_count desc, p.display_name, p.username
   limit 10;
$$;

create or replace function public.list_people()
returns table (
  id            uuid,
  username      text,
  display_name  text,
  avatar_key    text,
  avatar_color  text,
  recipe_count  bigint,
  following     boolean
)
language sql
stable
security invoker
set search_path = ''
as $$
  select p.id,
         p.username,
         p.display_name,
         p.avatar_key,
         p.avatar_color,
         (select count(*) from public.recipes r where r.author_id = p.id) as recipe_count,
         exists (select 1 from public.follows f
                  where f.follower_id = (select auth.uid()) and f.followee_id = p.id) as following
    from public.profiles p
   where p.id <> (select auth.uid())
     and p.email_confirmed
   order by lower(p.display_name), p.username
   limit 500;
$$;

create or replace function public.suggest_cooks()
returns table (
  id            uuid,
  username      text,
  display_name  text,
  avatar_key    text,
  avatar_color  text,
  recipe_count  bigint,
  matches       jsonb,
  shared_tags   text[]
)
language sql
stable
security invoker
set search_path = ''
as $$
  with me as (
    select coalesce((select p.taste_tags from public.profiles p
                      where p.id = (select auth.uid())), '{}') as tags
  ),
  cooks as (
    select p.id, p.username, p.display_name, p.avatar_key, p.avatar_color, p.taste_tags,
           (select count(*) from public.recipes r where r.author_id = p.id) as recipe_count,
           (select count(*) from public.recipes r
             where r.author_id = p.id and r.created_at > now() - interval '90 days') as recent
      from public.profiles p
     where p.id <> (select auth.uid())
       and p.email_confirmed
       and not exists (select 1 from public.follows f
                        where f.follower_id = (select auth.uid()) and f.followee_id = p.id)
  )
  select c.id, c.username, c.display_name, c.avatar_key, c.avatar_color, c.recipe_count,
         m.matches,
         array(select t from unnest(c.taste_tags) as x(t) where t = any(me.tags)) as shared_tags
    from cooks c
   cross join me
   cross join lateral (
     select coalesce(jsonb_agg(jsonb_build_object('tag', s.tag, 'n', s.n)
                               order by s.n desc, array_position(me.tags, s.tag)), '[]'::jsonb) as matches,
            coalesce(sum(s.n), 0) as total
       from (select t as tag, count(*) as n
               from unnest(me.tags) as x(t)
               join public.recipes r on r.author_id = c.id and r.tags @> array[t]
              group by t) s
   ) m
   where c.recipe_count > 0
   order by m.total desc,
            cardinality(array(select t from unnest(c.taste_tags) as x(t) where t = any(me.tags))) desc,
            c.recent desc, c.recipe_count desc, lower(c.display_name), c.username
   limit 10;
$$;
