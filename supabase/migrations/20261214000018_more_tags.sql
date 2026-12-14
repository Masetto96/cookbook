-- Seven more tags, for recipes and for profiles: pasta, soups, snacks,
-- comfort, one_pot, budget, leftovers. Each sits next to tags like it, as in
-- the app's RecipeTag.all; rows already saved keep their order until saved again.
-- Only keys are added, so no row needs rewriting. taste_tag_keys() builds on
-- this list and picks them up as it is.

create or replace function public.recipe_tag_keys()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select array['vegetarian','vegan','gluten_free','fish','meat',
               'pasta','soups','snacks','spicy','comfort',
               'quick','slow','one_pot','baking','budget','leftovers']
$$;
