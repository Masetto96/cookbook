-- Admin emails: new feedback and recipe reports are emailed to the app's
-- maker through Resend (https://resend.com), so nobody has to watch the
-- dashboard. The database posts to Resend's API with pg_net, which sends it
-- in the background after the insert commits.
--
-- Settings live in Supabase Vault (Dashboard → Project Settings → Vault, or
-- `select vault.create_secret('<value>', '<name>');` in the SQL editor):
--   resend_api_key  the Resend API key (re_...)
--   notify_email    where to send them
--   notify_from     optional sender, default 'Cookbook <onboarding@resend.dev>'
--                   (Resend's test sender: it only delivers to the address the
--                   Resend account was made with; verify a domain to change it)
-- Without resend_api_key or notify_email nothing is sent: local databases
-- and tests never email anyone.
--
-- Members' text goes out as plain text, so it can't inject markup. A failed
-- send never refuses the feedback or the report: they are still stored.

-- pg_net lives in its own schema, net. If that schema is already there, pg_net
-- is installed (or the plain-Postgres test stub stands in for it).
do $$
begin
  if not exists (select 1 from pg_namespace where nspname = 'net') then
    create extension if not exists pg_net with schema extensions;
  end if;
end $$;

create function private.email_admin(subject text, body text, reply_to text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  api_key   text;
  recipient text;
  sender    text;
begin
  select decrypted_secret into api_key   from vault.decrypted_secrets where name = 'resend_api_key';
  select decrypted_secret into recipient from vault.decrypted_secrets where name = 'notify_email';
  select decrypted_secret into sender    from vault.decrypted_secrets where name = 'notify_from';
  if coalesce(api_key, '') = '' or coalesce(recipient, '') = '' then
    return;
  end if;

  perform net.http_post(
    url     := 'https://api.resend.com/emails',
    headers := jsonb_build_object(
                 'Authorization', 'Bearer ' || api_key,
                 'Content-Type', 'application/json'),
    body    := jsonb_strip_nulls(jsonb_build_object(
                 'from', coalesce(nullif(sender, ''), 'Cookbook <onboarding@resend.dev>'),
                 'to', jsonb_build_array(recipient),
                 'reply_to', reply_to,
                 'subject', subject,
                 'text', body)));
exception when others then
  raise warning 'email_admin: not sent: %', sqlerrm;
end;
$$;

revoke all on function private.email_admin(text, text, text) from public, anon, authenticated;

-- "Alice (@alice, alice@example.com)"
create function private.member_line(member uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select p.display_name || ' (@' || p.username
         || coalesce(', ' || u.email, '') || ')'
    from public.profiles p
    left join auth.users u on u.id = p.id
   where p.id = member
$$;

revoke all on function private.member_line(uuid) from public, anon, authenticated;

-- Feedback -------------------------------------------------------------------

create function private.feedback_email()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  who text := coalesce(private.member_line(new.user_id), 'Unknown member');
begin
  perform private.email_admin(
    'Cookbook feedback from '
      || coalesce((select display_name from public.profiles where id = new.user_id), 'a member'),
    'Feedback from ' || who || E':\n\n' || new.body,
    (select email from auth.users where id = new.user_id));
  return null;
end;
$$;

revoke all on function private.feedback_email() from public, anon, authenticated;

create trigger feedback_email
  after insert on public.feedback
  for each row execute function private.feedback_email();

-- Recipe reports -------------------------------------------------------------

create function private.recipe_report_email()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  recipe_title text;
  author       uuid;
begin
  select r.title, r.author_id into recipe_title, author
    from public.recipes r where r.id = new.recipe_id;

  perform private.email_admin(
    'Cookbook: recipe reported: ' || coalesce(recipe_title, new.recipe_id::text),
    coalesce(private.member_line(new.reporter_id), 'A member')
      || ' reported "' || coalesce(recipe_title, '?') || '"'
      || ' by ' || coalesce(private.member_line(author), 'an unknown member') || E'.\n'
      || 'Recipe id: ' || new.recipe_id || E'\n\n'
      || E'Reason:\n' || coalesce(nullif(btrim(new.reason), ''), '(none given)'),
    (select email from auth.users where id = new.reporter_id));
  return null;
end;
$$;

revoke all on function private.recipe_report_email() from public, anon, authenticated;

create trigger recipe_report_email
  after insert on public.recipe_reports
  for each row execute function private.recipe_report_email();
