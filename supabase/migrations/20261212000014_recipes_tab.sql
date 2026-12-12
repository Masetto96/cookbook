-- The Recipes tab: friends' recipes, sorted For you or Newest.
--
-- following_recipes gains a fourth argument, sort. Installed old app versions
-- call it with kind, page_size and page only, so sort defaults to null and then
-- the function behaves exactly as before: only the recipes of the people I follow.
-- With a sort given, when nobody I follow has a recipe yet it falls back to
-- everyone's recipes (not mine), so the tab is never empty.
--   'for_you': recipes with the most tags among my taste_tags first, then newest.
--   anything else: newest first.

drop function if exists public.following_recipes(text, integer, integer);

create function public.friends_have_recipes()
returns boolean
language sql
stable
security invoker
set search_path = ''
as $$
  select exists (select 1
                   from public.follows f
                   join public.recipes r on r.author_id = f.followee_id
                  where f.follower_id = (select auth.uid()));
$$;

create function public.following_recipes(
  kind       text default null,
  page_size  integer default 20,
  page       integer default 0,
  sort       text default null
)
returns setof public.recipe_cards
language sql
stable
security invoker
set search_path = ''
as $$
  with me as (
    select coalesce((select p.taste_tags from public.profiles p
                      where p.id = (select auth.uid())), '{}') as tags,
           public.friends_have_recipes() as friends
  )
  select rc.*
    from public.recipe_cards rc
   cross join me
   where (following_recipes.kind is null or rc.kind = following_recipes.kind)
     and case
           when following_recipes.sort is null or me.friends then
             exists (select 1 from public.follows f
                      where f.follower_id = (select auth.uid())
                        and f.followee_id = rc.author_id)
           else rc.author_id <> (select auth.uid())
         end
   order by
     case when following_recipes.sort = 'for_you'
          then cardinality(array(select x from unnest(rc.tags) as u(x) where x = any(me.tags)))
     end desc nulls last,
     rc.created_at desc,
     rc.id
   limit least(greatest(page_size, 1), 50)
  offset greatest(page, 0) * least(greatest(page_size, 1), 50);
$$;

revoke execute on function public.friends_have_recipes() from public, anon;
revoke execute on function public.following_recipes(text, integer, integer, text) from public, anon;
grant execute on function public.friends_have_recipes() to authenticated;
grant execute on function public.following_recipes(text, integer, integer, text) to authenticated;
