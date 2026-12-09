-- The ink a recipe's drawing is drawn in: one of the avatar inks
-- (profiles.avatar_color). null = the notebook's ink, as before.

alter table public.recipes
  add column icon_color text
    constraint recipes_icon_color_check
    check (icon_color in ('ink','tomato','basil','saffron','plum','olive'));

-- Same columns as 007 with icon_color appended, so dependants stay valid.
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
  r.icon_color
from public.recipes r
join public.profiles p on p.id = r.author_id;
