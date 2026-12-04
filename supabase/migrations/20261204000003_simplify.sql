-- Simpler recipes (spec: docs/superpowers/specs/2026-12-04-simple-cookbook-design.md)
--  * recipes: drop tags, prep/cook minutes, language; add kind (savoury/sweet)
--  * ingredients: one free-text line each; steps: no sections
--  * collections removed
--  * search_recipes: no tag, optional kind filter; new search_people
--
-- Tables are altered in place (not recreated), so their RLS policies, grants,
-- unique constraints and triggers stay exactly as they were.

-- ---------------------------------------------------------------------------
-- Drop dependants of the columns that go away
-- ---------------------------------------------------------------------------

-- search_recipes returns setof recipe_cards, so it must go before the view.
drop function if exists public.search_recipes(text, text, integer, integer);
drop view if exists public.recipe_cards;

-- ---------------------------------------------------------------------------
-- Recipes
-- ---------------------------------------------------------------------------

drop index if exists public.recipes_tags_idx;

alter table public.recipes
  drop column tags,
  drop column prep_minutes,
  drop column cook_minutes,
  drop column language,
  add column kind text not null default 'savoury'
    check (kind in ('savoury','sweet'));

-- Keep published_at in sync with status (tag normalisation removed).
create or replace function public.recipes_before_write()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.status = 'published' and (tg_op = 'INSERT' or old.status <> 'published') then
    new.published_at := now();
  elsif new.status = 'draft' then
    new.published_at := null;
  end if;
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Ingredients: one free-text line each ("200 g farina", "sale q.b.")
-- ---------------------------------------------------------------------------

alter table public.recipe_ingredients add column line text;

-- Production is empty; this only keeps the migration from failing on stray rows.
update public.recipe_ingredients
   set line = left(concat_ws(' ', trim_scale(quantity)::text, unit, name, note), 200);

drop index if exists public.recipe_ingredients_name_trgm_idx;

alter table public.recipe_ingredients
  drop column section,
  drop column quantity,
  drop column unit,
  drop column name,
  drop column note,
  alter column line set not null,
  add constraint recipe_ingredients_line_check
    check (char_length(line) between 1 and 200);

create index recipe_ingredients_line_trgm_idx
  on public.recipe_ingredients using gin (line extensions.gin_trgm_ops);

-- ---------------------------------------------------------------------------
-- Steps: no sections
-- ---------------------------------------------------------------------------

alter table public.recipe_steps drop column section;

-- ---------------------------------------------------------------------------
-- Collections removed (policies go with the tables)
-- ---------------------------------------------------------------------------

drop table if exists public.collection_items;
drop table if exists public.collections;

-- ---------------------------------------------------------------------------
-- Read model: recipe cards with counts (RLS of the caller applies)
-- ---------------------------------------------------------------------------

create view public.recipe_cards
with (security_invoker = true)
as
select
  r.id,
  r.author_id,
  p.username          as author_username,
  p.display_name      as author_display_name,
  p.avatar_path       as author_avatar_path,
  r.parent_recipe_id,
  r.fork_note,
  r.title,
  r.description,
  r.kind,
  r.servings,
  r.cover_photo_path,
  r.status,
  r.published_at,
  r.created_at,
  r.updated_at,
  (select count(*) from public.cooked_it ci where ci.recipe_id = r.id) as cooked_count,
  (select count(*) from public.comments c where c.recipe_id = r.id)    as comment_count,
  (select count(*) from public.recipes f where f.parent_recipe_id = r.id) as fork_count
from public.recipes r
join public.profiles p on p.id = r.author_id;

revoke all on public.recipe_cards from anon;
grant select on public.recipe_cards to authenticated;

-- ---------------------------------------------------------------------------
-- RPC: search recipes (title, description, ingredient lines).
-- kind null = both categories. The parameter is referenced as
-- search_recipes.kind because a bare "kind" would resolve to rc.kind.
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
   where rc.status = 'published'
     and (search_recipes.kind is null or rc.kind = search_recipes.kind)
     and (
       q is null or btrim(q) = ''
       or rc.title ilike '%' || btrim(q) || '%'
       or rc.description ilike '%' || btrim(q) || '%'
       or exists (select 1 from public.recipe_ingredients i
                   where i.recipe_id = rc.id and i.line ilike '%' || btrim(q) || '%')
     )
   order by rc.published_at desc
   limit least(greatest(page_size, 1), 50)
  offset greatest(page, 0) * least(greatest(page_size, 1), 50);
$$;

-- ---------------------------------------------------------------------------
-- RPC: search people by display name or username (contains, case-insensitive).
-- strpos() is used instead of LIKE so '%' and '_' in q are literal.
-- Empty or null q returns nothing.
-- ---------------------------------------------------------------------------

create function public.search_people(q text)
returns table (
  id            uuid,
  username      text,
  display_name  text,
  avatar_path   text,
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
         p.avatar_path,
         (select count(*) from public.recipes r
           where r.author_id = p.id and r.status = 'published') as recipe_count
    from public.profiles p
   where nullif(btrim(q), '') is not null
     and (strpos(lower(p.display_name), lower(btrim(q))) > 0
          or strpos(p.username, lower(btrim(q))) > 0)
   order by recipe_count desc, p.display_name, p.username
   limit 10;
$$;

-- ---------------------------------------------------------------------------
-- RPC: fork a recipe into a new draft owned by the caller
-- ---------------------------------------------------------------------------

create or replace function public.fork_recipe(source_id uuid)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $$
declare
  src public.recipes;
  new_id uuid;
begin
  -- RLS makes this return nothing if the caller can't see the source.
  select * into src from public.recipes where id = source_id;
  if not found then
    raise exception 'recipe not found' using errcode = 'P0002';
  end if;

  insert into public.recipes (
    author_id, parent_recipe_id, title, description, kind, servings,
    cover_photo_path, status
  ) values (
    auth.uid(), src.id, src.title, src.description, src.kind, src.servings,
    null, 'draft'
  )
  returning id into new_id;

  insert into public.recipe_ingredients (recipe_id, position, line)
  select new_id, position, line
    from public.recipe_ingredients where recipe_id = src.id;

  insert into public.recipe_steps (recipe_id, position, body)
  select new_id, position, body
    from public.recipe_steps where recipe_id = src.id;

  return new_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- RPC: replace a recipe's ingredients and steps in one transaction
--   ingredients = [{"line": "..."}], steps = [{"body": "..."}]
-- Values are trimmed; blank entries are skipped; positions are 0..n-1.
-- ---------------------------------------------------------------------------

create or replace function public.save_recipe_content(
  target_id    uuid,
  ingredients  jsonb,
  steps        jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if not exists (select 1 from public.recipes
                  where id = target_id and author_id = auth.uid()) then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  delete from public.recipe_ingredients where recipe_id = target_id;
  delete from public.recipe_steps where recipe_id = target_id;

  insert into public.recipe_ingredients (recipe_id, position, line)
  select target_id,
         (row_number() over (order by ord) - 1)::int,
         v
    from (select btrim(e ->> 'line', E' \t\r\n') as v, ord
            from jsonb_array_elements(coalesce(ingredients, '[]'::jsonb))
                 with ordinality as t(e, ord)) s
   where v <> '';

  insert into public.recipe_steps (recipe_id, position, body)
  select target_id,
         (row_number() over (order by ord) - 1)::int,
         v
    from (select btrim(e ->> 'body', E' \t\r\n') as v, ord
            from jsonb_array_elements(coalesce(steps, '[]'::jsonb))
                 with ordinality as t(e, ord)) s
   where v <> '';
end;
$$;

-- ---------------------------------------------------------------------------
-- Grants (fork_recipe / save_recipe_content keep theirs: same signatures)
-- ---------------------------------------------------------------------------

revoke execute on function public.search_recipes(text, text, integer, integer) from public, anon;
revoke execute on function public.search_people(text) from public, anon;
grant execute on function public.search_recipes(text, text, integer, integer) to authenticated;
grant execute on function public.search_people(text) to authenticated;
