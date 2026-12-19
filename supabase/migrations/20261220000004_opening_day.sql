-- Opening day: anyone can sign up, so no name may look like an e-mail.
-- The "Before User Created" hook is turned off in the dashboard after this
-- has run (see the README). The invite list (private.allowed_emails) stays:
-- it no longer decides who may join, it only supplies names to
-- handle_new_user for people who were invited.
--
-- Any display name nobody chose becomes the placeholder "Cook", confirmed
-- profiles or not, so a stranger never sees an e-mail prefix. Chosen names
-- are left alone; name_chosen stays false, so the app still asks once.
-- Runs as the migration owner, so the profiles guard (members only) does
-- not apply.

create function private.replace_unchosen_names()
returns void
language sql
set search_path = ''
as $$
  update public.profiles
     set display_name = 'Cook'
   where not name_chosen and display_name <> 'Cook';
$$;

revoke all on function private.replace_unchosen_names() from public, anon, authenticated;

select private.replace_unchosen_names();
