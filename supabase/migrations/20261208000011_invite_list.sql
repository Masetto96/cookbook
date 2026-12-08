-- Invite list: only the email addresses on private.allowed_emails can join.
--
-- People sign in with a 6-digit code sent by email. The first time, signing in
-- creates their account, and Supabase Auth asks the "before user created" hook
-- below first: an address that is not on the list is refused with a 403, so
-- no account is made and no email is sent. Members who already have an
-- account are not affected by the list (taking someone off it does not lock
-- them out: delete the user in Authentication → Users for that).
--
-- Add people in the SQL editor:
--   insert into private.allowed_emails (email, name) values ('maria@example.com', 'Zia Maria');
-- `name` is what the cookbook calls them at first; they can change it.
--
-- Turning the hook on (once per project): Authentication → Hooks → "Before User
-- Created" → Postgres function private.before_user_created. Locally it is on
-- in supabase/config.jsonc.

create table private.allowed_emails (
  email    text not null check (email ~ '^\s*[^@\s]+@[^@\s]+\s*$'),
  name     text check (char_length(btrim(name)) between 1 and 60),
  added_at timestamptz not null default now()
);

-- One row per address, whatever its case or stray spaces.
create unique index allowed_emails_email_key on private.allowed_emails (lower(btrim(email)));

alter table private.allowed_emails enable row level security;
revoke all on table private.allowed_emails from public, anon, authenticated;

-- Supabase Auth calls the hook as supabase_auth_admin.
grant usage on schema private to supabase_auth_admin;
grant select on table private.allowed_emails to supabase_auth_admin;
create policy "auth reads the invite list" on private.allowed_emails
  for select to supabase_auth_admin using (true);

-- The hook: {} lets the account be made, an error refuses it. Its message is
-- what the app receives; the app only looks at the 403.
create function private.before_user_created(event jsonb)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select case
    when exists (
      select 1 from private.allowed_emails a
       where lower(btrim(a.email)) = lower(btrim(event -> 'user' ->> 'email')))
    then '{}'::jsonb
    else jsonb_build_object('error', jsonb_build_object(
           'http_code', 403,
           'message', 'This cookbook is invite-only: ask whoever runs it to add your email.'))
  end
$$;

revoke execute on function private.before_user_created(jsonb) from public, anon, authenticated;
grant execute on function private.before_user_created(jsonb) to supabase_auth_admin;

-- ---------------------------------------------------------------------------
-- No claiming an invite with a password. Sign-ups are on, so Auth's password
-- sign-up also accepts a listed address (the hook cannot tell it from a code
-- sign-in), and a stranger who knows the address could give the account a
-- password before its owner joins. Such an account stays unconfirmed, so the
-- password does not work yet; the owner confirms it with their first code,
-- and at that moment any password set before is forgotten. Accounts that are
-- already confirmed, and passwords their owners set later, are left alone.
-- This relies on "Confirm email" staying on (the default): without it, a
-- password sign-up is confirmed at once.
-- ---------------------------------------------------------------------------

create function private.forget_unconfirmed_password()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.encrypted_password := '';
  return new;
end;
$$;

revoke all on function private.forget_unconfirmed_password() from public, anon, authenticated;
grant execute on function private.forget_unconfirmed_password() to supabase_auth_admin;

create trigger forget_unconfirmed_password
  before update of email_confirmed_at on auth.users
  for each row
  when (old.email_confirmed_at is null and new.email_confirmed_at is not null)
  execute function private.forget_unconfirmed_password();

-- ---------------------------------------------------------------------------
-- New users: as in 004, but the display name comes from the invite list when
-- the sign-up carries none (a code sign-in never does), instead of the part of
-- the email before the @.
-- ---------------------------------------------------------------------------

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
    new.raw_user_meta_data ->> 'display_name',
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
