-- How long a recipe takes, all in: preparation and cooking together, in
-- minutes (spec: docs/superpowers/specs/2026-12-11-recipe-time-design.md).
-- null = not given. At most a week.

alter table public.recipes
  add column total_minutes integer
    constraint recipes_total_minutes_check
    check (total_minutes between 1 and 10080);

-- Same columns as 20261209000001 with total_minutes appended, so dependants
-- (search_recipes returns setof recipe_cards) stay valid.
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
  r.total_minutes
from public.recipes r
join public.profiles p on p.id = r.author_id;
