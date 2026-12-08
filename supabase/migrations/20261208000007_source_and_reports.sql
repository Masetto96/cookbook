-- Source links and reports.
--  * recipes.source_url: where an imported recipe came from, shown as
--    "Adapted from …". A variation ("Make it my way") always carries its
--    original's source: set by the database, it can't be dropped or changed.
--  * recipe_reports: members flag a recipe (copied text, offensive content).
--    Insert only; read in the Supabase dashboard, like feedback.

-- ---------------------------------------------------------------------------
-- Source link
-- ---------------------------------------------------------------------------

alter table public.recipes
  add column source_url text
    check (source_url ~ '^https?://' and char_length(source_url) <= 2000);

-- As in 006 (utensils deduped), plus the locked credit on variations. The
-- parent is readable by every member, so this works as the caller.
-- A variation stays linked to its original: members can't change
-- parent_recipe_id (which would also free the credit). Only the foreign key
-- clears it when the original is deleted; that update runs from the
-- foreign key's own trigger, so pg_trigger_depth() is above 1 then.
create or replace function public.recipes_before_write()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.utensils := coalesce(
    (select array_agg(u order by array_position(
              array['oven','stove','pot','pan','baking_tin',
                    'mixer','blender','whisk','rolling_pin','scale']::text[], u), u)
       from (select distinct u from unnest(new.utensils) as x(u)) s),
    '{}');

  if tg_op = 'INSERT' and new.parent_recipe_id is not null then
    new.source_url := (select r.source_url from public.recipes r where r.id = new.parent_recipe_id);
  elsif tg_op = 'UPDATE' then
    if pg_trigger_depth() = 1 then
      new.parent_recipe_id := old.parent_recipe_id;
    end if;
    if old.parent_recipe_id is not null then
      new.source_url := old.source_url;
    end if;
  end if;
  return new;
end;
$$;

-- Same columns as 006 with source_url appended, so dependants stay valid.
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
  r.source_url
from public.recipes r
join public.profiles p on p.id = r.author_id;

-- ---------------------------------------------------------------------------
-- Reports
-- ---------------------------------------------------------------------------

create table public.recipe_reports (
  id           uuid primary key default gen_random_uuid(),
  recipe_id    uuid not null references public.recipes (id) on delete cascade,
  reporter_id  uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  reason       text check (char_length(reason) <= 500),
  created_at   timestamptz not null default now(),
  unique (recipe_id, reporter_id)
);

alter table public.recipe_reports enable row level security;

revoke all on public.recipe_reports from public, anon, authenticated;
grant insert (recipe_id, reason) on public.recipe_reports to authenticated;

-- Someone else's recipe, as myself. No select policy: nobody reads reports
-- through the API (not even the reporter), so no word filter either.
create policy "recipe_reports: members report others' recipes"
  on public.recipe_reports for insert to authenticated
  with check (
    reporter_id = (select auth.uid())
    and exists (select 1 from public.recipes r
                 where r.id = recipe_id
                   and r.author_id <> (select auth.uid()))
  );
