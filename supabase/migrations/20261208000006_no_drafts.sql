-- No more drafts: a recipe is visible to every member as soon as it is saved.
--  * existing drafts are deleted, with their ingredients, steps, comments and
--    favorites (forks of a draft keep their content and lose the link)
--  * recipes: status and published_at go; lists are sorted by created_at
--  * fork_recipe goes: "Make it my way" fills the editor from the original
--    and saves a new recipe with parent_recipe_id
--
-- Tables are altered in place, so their grants, triggers and the policies not
-- named here stay.

delete from public.recipes where status = 'draft';

-- ---------------------------------------------------------------------------
-- Drop everything that reads status (recreated below without it)
-- ---------------------------------------------------------------------------

-- These return setof recipe_cards, so they must go before the view.
drop function if exists public.search_recipes(text, text, integer, integer);
drop function if exists public.following_recipes(text, integer, integer);
drop view if exists public.recipe_cards;

drop policy if exists "recipes: read published or own" on public.recipes;
drop policy if exists "recipes: insert own" on public.recipes;
drop policy if exists "recipes: update own" on public.recipes;
drop policy if exists "comments: insert own on published" on public.comments;
drop policy if exists "cooked_it: insert own on published" on public.cooked_it;

-- Only checked that a fork's parent was visible: every recipe is now, and the
-- foreign key already checks that it exists.
drop function if exists public.can_see_recipe(uuid);
drop function if exists public.fork_recipe(uuid);

-- ---------------------------------------------------------------------------
-- Recipes
-- ---------------------------------------------------------------------------

-- Dedupe utensils (unknown or null entries are kept so the check constraint
-- rejects them). No more published_at to keep in sync.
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
  return new;
end;
$$;

-- recipes_published_idx goes with the status column.
alter table public.recipes
  drop column status,
  drop column published_at;

create index recipes_created_idx on public.recipes (created_at desc);

create policy "recipes: members can read"
  on public.recipes for select to authenticated
  using (true);

create policy "recipes: insert own"
  on public.recipes for insert to authenticated
  with check (author_id = (select auth.uid()));

create policy "recipes: update own"
  on public.recipes for update to authenticated
  using (author_id = (select auth.uid()))
  with check (author_id = (select auth.uid()));

create policy "comments: insert own"
  on public.comments for insert to authenticated
  with check (author_id = (select auth.uid()));

create policy "cooked_it: insert own"
  on public.cooked_it for insert to authenticated
  with check (user_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- Read model: recipe cards with counts (as in 004, without status and
-- published_at)
-- ---------------------------------------------------------------------------

create view public.recipe_cards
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
  (select count(*) from public.recipes f where f.parent_recipe_id = r.id) as fork_count
from public.recipes r
join public.profiles p on p.id = r.author_id;

revoke all on public.recipe_cards from public, anon, authenticated;
grant select on public.recipe_cards to authenticated;

-- ---------------------------------------------------------------------------
-- RPCs: as in 004/005, newest first by created_at, no status filter
-- ---------------------------------------------------------------------------

create function public.search_recipes(
  q          text default null,
  kind       text default null,
  page_size  integer default 20,
  page       integer default 0
)
returns setof public.recipe_cards
language sql
stable
security invoker
set search_path = ''
as $$
  select rc.*
    from public.recipe_cards rc
   where (search_recipes.kind is null or rc.kind = search_recipes.kind)
     and (
       q is null or btrim(q) = ''
       or rc.title ilike '%' || btrim(q) || '%'
       or rc.description ilike '%' || btrim(q) || '%'
       or exists (select 1 from public.recipe_ingredients i
                   where i.recipe_id = rc.id and i.line ilike '%' || btrim(q) || '%')
     )
   order by rc.created_at desc
   limit least(greatest(page_size, 1), 50)
  offset greatest(page, 0) * least(greatest(page_size, 1), 50);
$$;

create function public.following_recipes(
  kind       text default null,
  page_size  integer default 20,
  page       integer default 0
)
returns setof public.recipe_cards
language sql
stable
security invoker
set search_path = ''
as $$
  select rc.*
    from public.recipe_cards rc
   where (following_recipes.kind is null or rc.kind = following_recipes.kind)
     and exists (select 1 from public.follows f
                  where f.follower_id = (select auth.uid())
                    and f.followee_id = rc.author_id)
   order by rc.created_at desc
   limit least(greatest(page_size, 1), 50)
  offset greatest(page, 0) * least(greatest(page_size, 1), 50);
$$;

revoke execute on function public.search_recipes(text, text, integer, integer) from public, anon;
revoke execute on function public.following_recipes(text, integer, integer) from public, anon;
grant execute on function public.search_recipes(text, text, integer, integer) to authenticated;
grant execute on function public.following_recipes(text, integer, integer) to authenticated;

-- Same signatures, so their grants are kept.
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
     and (strpos(lower(p.display_name), lower(btrim(q))) > 0
          or strpos(p.username, lower(btrim(q))) > 0)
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
   order by lower(p.display_name), p.username
   limit 500;
$$;
