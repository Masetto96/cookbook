-- Moderation, before the cookbook opens to everyone.
--
--  * Recipes, comments and profiles can be reported (public.reports). Old apps
--    still insert into recipe_reports; each such row becomes a report too.
--  * Every report is emailed to the maker with two links to the web app,
--    <app_url>/#/moderate?t=<token>&a=hide|keep (the web app routes after the
--    #: GitHub Pages only serves real files). The token is random, one per
--    report, and valid for 30 days. The page calls moderation_report(token)
--    to show the report (reading only: email scanners open links) and
--    moderate(token, action, reason) when the maker confirms. No sign-in: the
--    token is the key, and it only ever acts on its own report's post.
--    app_url lives in Vault (`select vault.create_secret('<url>', 'app_url');`);
--    without it the email prints the token instead of the links.
--  * A hidden recipe or comment is seen only by its author (with the reason),
--    and is left out of every list, search and count for everyone else: RLS
--    does this, the views and functions follow. A hidden profile has its name
--    and bio replaced in the table (old apps read profiles directly), the
--    originals kept in private.hidden_profiles until "Show it again"; saving a
--    new name or bio clears the hide.
--  * Members can't set the moderation columns: a trigger keeps them whenever
--    the request comes from the API (current_user = 'authenticated').
--  * Daily limits: 20 recipes, 50 comments, 20 reports, 10 feedback messages
--    in a rolling 24 hours per member, counted from the rows' own created_at
--    (nothing is tracked). Members can't set created_at on recipes and
--    comments (the same trigger dates them now), nor on reports and feedback
--    (no insert grant on the column), so they can't back-date posts to dodge
--    the limit. Each report and feedback message is an email to the maker,
--    so these limits also keep one account from using up the email quota.
--    Over the limit: error 'daily_limit', detail
--    recipes|comments|reports|feedback.

-- ---------------------------------------------------------------------------
-- Columns
-- ---------------------------------------------------------------------------

alter table public.recipes
  add column hidden_at     timestamptz,
  add column hidden_reason text check (hidden_reason in ('offensive','spam','illegal','other'));

alter table public.comments
  add column hidden_at     timestamptz,
  add column hidden_reason text check (hidden_reason in ('offensive','spam','illegal','other'));

alter table public.profiles
  add column hidden_reason text check (hidden_reason in ('offensive','spam','illegal','other'));

-- A hidden profile's own name and bio, until it is shown again or its owner
-- saves new ones. Nobody reads it through the API.
create table private.hidden_profiles (
  id           uuid primary key references public.profiles (id) on delete cascade,
  display_name text,
  bio          text
);

revoke all on private.hidden_profiles from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Members can't set the moderation columns, nor when a post was made (the
-- daily limits count created_at, so back-dating would dodge them)
-- ---------------------------------------------------------------------------

create function private.keep_moderation_columns()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user = 'authenticated' then
    if tg_op = 'INSERT' then
      new.hidden_at := null;
      new.hidden_reason := null;
      new.created_at := now();
    else
      new.hidden_at := old.hidden_at;
      new.hidden_reason := old.hidden_reason;
      new.created_at := old.created_at;
    end if;
  end if;
  return new;
end;
$$;

revoke all on function private.keep_moderation_columns() from public, anon, authenticated;

create trigger recipes_keep_moderation_columns
  before insert or update on public.recipes
  for each row execute function private.keep_moderation_columns();

create trigger comments_keep_moderation_columns
  before insert or update on public.comments
  for each row execute function private.keep_moderation_columns();

-- As in 20261220000001 (email_confirmed kept, name_chosen only false → true
-- or set by a changed name), plus hidden_reason: members can't set or clear
-- it, except that saving a new name or bio clears a hide (the copy kept in
-- private.hidden_profiles goes with it, in profiles_forget_hidden below).
create or replace function public.profiles_guard()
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
    new.hidden_reason := old.hidden_reason;
    if old.hidden_reason is not null
       and (new.display_name is distinct from old.display_name
            or new.bio is distinct from old.bio) then
      new.hidden_reason := null;
    end if;
  end if;
  return new;
end;
$$;

-- When a hide ends (a new name or bio, or "Show it again"), forget the
-- originals. A separate trigger because profiles_guard runs as the member,
-- who can't touch the private table.
create function private.forget_hidden_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from private.hidden_profiles where id = new.id;
  return null;
end;
$$;

revoke all on function private.forget_hidden_profile() from public, anon, authenticated;

create trigger profiles_forget_hidden
  after update on public.profiles
  for each row
  when (old.hidden_reason is not null and new.hidden_reason is null)
  execute function private.forget_hidden_profile();

-- ---------------------------------------------------------------------------
-- Who sees what: a hidden post only by its author
-- ---------------------------------------------------------------------------

-- Ingredients, steps, cooked_it, favorites and the counts already follow
-- recipes through exists (...).
drop policy "recipes: members can read" on public.recipes;
create policy "recipes: members can read"
  on public.recipes for select to authenticated
  using (hidden_at is null or author_id = (select auth.uid()));

drop policy "comments: read if recipe visible" on public.comments;
create policy "comments: read if recipe visible"
  on public.comments for select to authenticated
  using (exists (select 1 from public.recipes r where r.id = recipe_id)
         and (hidden_at is null or author_id = (select auth.uid())));

drop policy "recipe_translations: members can read" on public.recipe_translations;
create policy "recipe_translations: members can read"
  on public.recipe_translations for select to authenticated
  using (exists (select 1 from public.recipes r where r.id = recipe_id));

-- Same columns as 20261211000012 with hidden_reason appended, so dependants
-- stay valid. Only the author ever sees a non-null one.
create or replace view public.recipe_cards
with (security_invoker = true)
as
select
  r.id,
  r.author_id,
  p.username          as author_username,
  p.display_name      as author_display_name,
  p.avatar_key        as author_avatar_key,
  p.avatar_color      as author_avatar_color,
  r.parent_recipe_id,
  r.fork_note,
  r.title,
  r.description,
  r.kind,
  r.servings,
  r.utensils,
  r.icon,
  r.created_at,
  r.updated_at,
  (select count(*) from public.cooked_it ci where ci.recipe_id = r.id) as cooked_count,
  (select count(*) from public.comments c where c.recipe_id = r.id)    as comment_count,
  (select count(*) from public.recipes f where f.parent_recipe_id = r.id) as fork_count,
  r.source_url,
  r.icon_color,
  r.total_minutes,
  r.tags,
  r.hidden_reason
from public.recipes r
join public.profiles p on p.id = r.author_id;

-- ---------------------------------------------------------------------------
-- Reports
-- ---------------------------------------------------------------------------

create table public.reports (
  id           uuid primary key default gen_random_uuid(),
  kind         text not null check (kind in ('recipe','comment','profile')),
  target_id    uuid not null,
  reporter_id  uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  reason       text check (reason in ('offensive','spam','illegal','other')),
  note         text check (char_length(note) <= 500),
  token        uuid not null default gen_random_uuid() unique,
  created_at   timestamptz not null default now(),
  resolved_at  timestamptz,
  unique (kind, target_id, reporter_id)
);

create index reports_reporter_idx on public.reports (reporter_id, created_at);

alter table public.reports enable row level security;

revoke all on public.reports from public, anon, authenticated;
grant insert (kind, target_id, reason, note) on public.reports to authenticated;

-- Something someone else wrote, as myself. No select policy: nobody reads
-- reports (or their tokens) through the API, not even the reporter.
create policy "reports: members report others' posts"
  on public.reports for insert to authenticated
  with check (
    reporter_id = (select auth.uid())
    and case kind
      when 'recipe' then exists (select 1 from public.recipes r
                                  where r.id = target_id and r.author_id <> (select auth.uid()))
      when 'comment' then exists (select 1 from public.comments c
                                   where c.id = target_id and c.author_id <> (select auth.uid()))
      when 'profile' then target_id <> (select auth.uid())
                          and exists (select 1 from public.profiles p where p.id = target_id)
      else false
    end
  );

-- Old apps report recipes into recipe_reports, with free text and no reason.
create function private.recipe_report_to_reports()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.reports (kind, target_id, reporter_id, reason, note)
  values ('recipe', new.recipe_id, new.reporter_id, 'other', nullif(btrim(new.reason), ''))
  on conflict (kind, target_id, reporter_id) do nothing;
  return null;
end;
$$;

revoke all on function private.recipe_report_to_reports() from public, anon, authenticated;

drop trigger recipe_report_email on public.recipe_reports;
drop function private.recipe_report_email();

create trigger recipe_report_to_reports
  after insert on public.recipe_reports
  for each row execute function private.recipe_report_to_reports();

-- What was reported, as the maker sees it: a recipe's title and the start of
-- its description, a comment, or a profile's own name and bio (the originals
-- when it is hidden). Null when the post is gone.
create function private.report_excerpt(kind text, target uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select case kind
    when 'recipe' then
      (select r.title || coalesce(E'\n' || left(nullif(btrim(r.description), ''), 300), '')
         from public.recipes r where r.id = target)
    when 'comment' then
      (select c.body from public.comments c where c.id = target)
    when 'profile' then
      (select coalesce(h.display_name, p.display_name)
              || coalesce(E'\n' || nullif(btrim(case when h.id is null then p.bio else h.bio end), ''), '')
         from public.profiles p
         left join private.hidden_profiles h on h.id = p.id
        where p.id = target)
  end
$$;

revoke all on function private.report_excerpt(text, uuid) from public, anon, authenticated;

-- Who wrote it.
create function private.report_author(kind text, target uuid)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select case kind
    when 'recipe'  then (select r.author_id from public.recipes r where r.id = target)
    when 'comment' then (select c.author_id from public.comments c where c.id = target)
    when 'profile' then (select p.id from public.profiles p where p.id = target)
  end
$$;

revoke all on function private.report_author(text, uuid) from public, anon, authenticated;

create function private.report_email()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  excerpt  text := private.report_excerpt(new.kind, new.target_id);
  author   uuid := private.report_author(new.kind, new.target_id);
  app_url  text;
  links    text;
begin
  select rtrim(btrim(decrypted_secret), '/') into app_url
    from vault.decrypted_secrets where name = 'app_url';
  if coalesce(app_url, '') = '' then
    links := 'Moderation token (no app_url in Vault): ' || new.token;
  else
    links := 'Hide it: ' || app_url || '/#/moderate?t=' || new.token || E'&a=hide\n'
          || 'It''s fine: ' || app_url || '/#/moderate?t=' || new.token || '&a=keep';
  end if;

  perform private.email_admin(
    'Cookbook: ' || new.kind || ' reported: '
      || coalesce(left(split_part(excerpt, E'\n', 1), 60), new.target_id::text),
    coalesce(private.member_line(new.reporter_id), 'A member')
      || ' reported a ' || new.kind
      || ' by ' || coalesce(private.member_line(author), 'an unknown member') || E'.\n'
      || initcap(new.kind) || ' id: ' || new.target_id || E'\n\n'
      || coalesce(excerpt, '(gone)') || E'\n\n'
      || 'Reason: ' || coalesce(new.reason, 'other') || E'\n'
      || coalesce('Note: ' || nullif(btrim(new.note), '') || E'\n', '')
      || E'\n' || links,
    (select email from auth.users where id = new.reporter_id));
  return null;
end;
$$;

revoke all on function private.report_email() from public, anon, authenticated;

create trigger report_email
  after insert on public.reports
  for each row execute function private.report_email();

-- ---------------------------------------------------------------------------
-- The moderation page: by token, signed in or not
-- ---------------------------------------------------------------------------

-- The report a token belongs to, if the token is still valid; else bad_token.
-- The token arrives as text, straight from the link: one cut short or mangled
-- by a mail client is a bad token too, not a uuid syntax error.
create function private.report_by_token(t text)
returns public.reports
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  rep public.reports;
  tok uuid;
begin
  begin
    tok := t::uuid;
  exception when invalid_text_representation then
    tok := null;
  end;
  select * into rep from public.reports r
   where r.token = tok and r.created_at > now() - interval '30 days';
  if rep.id is null then
    raise exception using message = 'bad_token', errcode = 'P0001';
  end if;
  return rep;
end;
$$;

revoke all on function private.report_by_token(text) from public, anon, authenticated;

-- Read only: opening the page (or a mail scanner opening the link) changes
-- nothing.
create function public.moderation_report(t text)
returns table (
  kind        text,
  excerpt     text,
  author_name text,
  reason      text,
  note        text,
  hidden      boolean,
  resolved    boolean
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  rep    public.reports := private.report_by_token(t);
  author uuid := private.report_author(rep.kind, rep.target_id);
begin
  return query
  select rep.kind,
         private.report_excerpt(rep.kind, rep.target_id),
         (select coalesce(h.display_name, p.display_name)
            from public.profiles p
            left join private.hidden_profiles h on h.id = p.id
           where p.id = author),
         rep.reason,
         rep.note,
         coalesce(case rep.kind
           when 'recipe'  then (select r.hidden_at is not null from public.recipes r where r.id = rep.target_id)
           when 'comment' then (select c.hidden_at is not null from public.comments c where c.id = rep.target_id)
           when 'profile' then (select p.hidden_reason is not null from public.profiles p where p.id = rep.target_id)
         end, false),
         rep.resolved_at is not null;
end;
$$;

-- hide: hide the post with this reason and close the report.
-- keep: close the report, nothing else.
-- unhide: show the post again (and, for a profile, its own name and bio).
create function public.moderate(t text, action text, hide_reason text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  rep  public.reports := private.report_by_token(t);
  kept private.hidden_profiles;
begin
  if action = 'hide' then
    if hide_reason is null or hide_reason not in ('offensive','spam','illegal','other') then
      raise exception using message = 'bad_request', errcode = 'P0001';
    end if;
    if rep.kind = 'recipe' then
      update public.recipes set hidden_at = now(), hidden_reason = moderate.hide_reason
       where id = rep.target_id;
    elsif rep.kind = 'comment' then
      update public.comments set hidden_at = now(), hidden_reason = moderate.hide_reason
       where id = rep.target_id;
    else
      -- Hiding twice keeps the first originals, not the placeholder.
      insert into private.hidden_profiles (id, display_name, bio)
      select p.id, p.display_name, p.bio from public.profiles p where p.id = rep.target_id
      on conflict (id) do nothing;
      update public.profiles
         set display_name = 'Cook', bio = null, hidden_reason = moderate.hide_reason
       where id = rep.target_id;
    end if;
    update public.reports set resolved_at = now() where id = rep.id;

  elsif action = 'keep' then
    update public.reports set resolved_at = now() where id = rep.id;

  elsif action = 'unhide' then
    if rep.kind = 'recipe' then
      update public.recipes set hidden_at = null, hidden_reason = null
       where id = rep.target_id and hidden_at is not null;
    elsif rep.kind = 'comment' then
      update public.comments set hidden_at = null, hidden_reason = null
       where id = rep.target_id and hidden_at is not null;
    else
      select * into kept from private.hidden_profiles h where h.id = rep.target_id;
      if kept.id is not null then
        update public.profiles
           set display_name = kept.display_name, bio = kept.bio, hidden_reason = null
         where id = rep.target_id;
      else
        update public.profiles set hidden_reason = null
         where id = rep.target_id and hidden_reason is not null;
      end if;
    end if;

  else
    raise exception using message = 'bad_request', errcode = 'P0001';
  end if;
end;
$$;

revoke all on function public.moderation_report(text) from public;
revoke all on function public.moderate(text, text, text) from public;
grant execute on function public.moderation_report(text) to anon, authenticated;
grant execute on function public.moderate(text, text, text) to anon, authenticated;

-- ---------------------------------------------------------------------------
-- Daily limits
-- ---------------------------------------------------------------------------

-- Counts the new row's owner's rows from the last 24 hours. Only for requests
-- made by a member (directly, or through an old app's recipe_reports insert);
-- the maker's own work in the dashboard isn't limited. Security definer: a
-- member can't read their own reports or feedback.
create function private.daily_limit()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  n integer;
  lim integer;
begin
  if auth.uid() is null then
    return new;
  end if;

  if tg_table_name = 'recipes' then
    lim := 20;
    select count(*) into n from public.recipes
     where author_id = new.author_id and created_at > now() - interval '24 hours';
  elsif tg_table_name = 'comments' then
    lim := 50;
    select count(*) into n from public.comments
     where author_id = new.author_id and created_at > now() - interval '24 hours';
  elsif tg_table_name = 'feedback' then
    lim := 10;
    select count(*) into n from public.feedback
     where user_id = new.user_id and created_at > now() - interval '24 hours';
  else
    lim := 20;
    select count(*) into n from public.reports
     where reporter_id = new.reporter_id and created_at > now() - interval '24 hours';
  end if;

  if n >= lim then
    raise exception using message = 'daily_limit', errcode = 'P0001', detail = tg_table_name;
  end if;
  return new;
end;
$$;

revoke all on function private.daily_limit() from public, anon, authenticated;

create trigger recipes_daily_limit
  before insert on public.recipes
  for each row execute function private.daily_limit();

create trigger comments_daily_limit
  before insert on public.comments
  for each row execute function private.daily_limit();

create trigger reports_daily_limit
  before insert on public.reports
  for each row execute function private.daily_limit();

create trigger feedback_daily_limit
  before insert on public.feedback
  for each row execute function private.daily_limit();
