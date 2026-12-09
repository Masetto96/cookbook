-- Easier sign-in: a welcome email when someone is invited, clean-up of
-- accounts nobody used, and a way for the app to know if a member has a password.
--
-- Adding an address to private.allowed_emails now also asks Supabase Auth
-- (POST /auth/v1/otp with create_user) to email that person, so they get the
-- welcome email with its one-tap button without having to find the login page.
-- It is fire-and-forget through pg_net: if it fails, the row is still added
-- and anyone who didn't get an email uses the login page. It needs two Vault
-- secrets, made once in the SQL editor (like the ones in 20261208000010):
--   select vault.create_secret('https://<project-ref>.supabase.co', 'project_url');
--   select vault.create_secret('<publishable or anon key>', 'anon_key');
-- If either is missing, nothing is sent. Add people a few at a time: Auth's
-- email limits can drop some emails from a big batch.
--
-- Deleting a row (or correcting its address) also removes the account made for
-- the old address, if that person never signed in (never confirmed their email).
-- Their profile goes with it. Someone who has signed in keeps their account.

create function private.send_welcome_email()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  project_url text;
  anon_key    text;
begin
  select decrypted_secret into project_url from vault.decrypted_secrets where name = 'project_url';
  select decrypted_secret into anon_key    from vault.decrypted_secrets where name = 'anon_key';
  if coalesce(project_url, '') = '' or coalesce(anon_key, '') = '' then
    return null;
  end if;

  -- No Authorization header: a publishable key (sb_publishable_...) is not a
  -- JWT and Auth refuses it as a Bearer token; the apikey header is enough.
  perform net.http_post(
    url     := project_url || '/auth/v1/otp',
    headers := jsonb_build_object(
                 'apikey', anon_key,
                 'Content-Type', 'application/json'),
    body    := jsonb_build_object(
                 'email', lower(btrim(new.email)),
                 'create_user', true));
  return null;
exception when others then
  raise warning 'send_welcome_email: not sent: %', sqlerrm;
  return null;
end;
$$;

revoke all on function private.send_welcome_email() from public, anon, authenticated;

create trigger allowed_emails_welcome
  after insert on private.allowed_emails
  for each row execute function private.send_welcome_email();

-- Correcting an address emails the corrected one too (a change of case or
-- stray spaces alone sends nothing).
create trigger allowed_emails_welcome_corrected
  after update of email on private.allowed_emails
  for each row
  when (lower(btrim(old.email)) <> lower(btrim(new.email)))
  execute function private.send_welcome_email();

create function private.drop_unused_account()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'DELETE'
     or lower(btrim(old.email)) <> lower(btrim(new.email)) then
    delete from auth.users
     where lower(email) = lower(btrim(old.email))
       and email_confirmed_at is null;
  end if;
  return null;
end;
$$;

revoke all on function private.drop_unused_account() from public, anon, authenticated;

create trigger allowed_emails_drop_unused
  after delete or update of email on private.allowed_emails
  for each row execute function private.drop_unused_account();

-- Does the signed-in member have a password they chose? (The app offers to set
-- one if not.) Not "is encrypted_password set": Auth gives every account it
-- makes through /otp a random password nobody knows. Since 20261208000011 that
-- one is forgotten when the account is confirmed, but members who joined
-- before still have it. So the passwords members choose are noted here: a
-- password set on a confirmed account. Passwords set before confirming are
-- forgotten at confirmation (and never noted), and the random one comes with
-- the insert, not an update, so it is never noted either. Nothing is wiped.

create table private.chosen_passwords (
  user_id uuid primary key references auth.users(id) on delete cascade,
  set_at  timestamptz not null default now()
);

alter table private.chosen_passwords enable row level security;
revoke all on table private.chosen_passwords from public, anon, authenticated;

create function private.note_chosen_password()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if coalesce(new.encrypted_password, '') = '' then
    delete from private.chosen_passwords where user_id = new.id;
  elsif new.email_confirmed_at is not null
        and new.encrypted_password is distinct from old.encrypted_password then
    insert into private.chosen_passwords (user_id) values (new.id)
      on conflict (user_id) do update set set_at = now();
  end if;
  return null;
end;
$$;

revoke all on function private.note_chosen_password() from public, anon, authenticated;
grant execute on function private.note_chosen_password() to supabase_auth_admin;

-- AFTER, so it sees what forget_unconfirmed_password (a BEFORE trigger) left.
create trigger note_chosen_password
  after update of encrypted_password on auth.users
  for each row execute function private.note_chosen_password();

create function public.has_password()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from private.chosen_passwords where user_id = auth.uid())
$$;

revoke execute on function public.has_password() from public, anon;
grant execute on function public.has_password() to authenticated;
