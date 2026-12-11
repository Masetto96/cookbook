-- Tags: one fixed list, used on recipes (what kind of dish it is), in the
-- search (a filter) and on profiles (how someone likes to cook), and to
-- suggest cooks to follow: someone who ticked "vegetarian" is shown the
-- people with the most vegetarian recipes.
--
-- The database stores keys; their names, in every language and worded for a
-- recipe ("Vegetarian") or for a person ("Veggie lover"), live in the app.
-- Most keys are for both; the last three are for profiles only.
-- To change the list, replace the two functions below (and the app's lists).
-- Taking a key away or renaming it must also rewrite the rows that carry it,
-- in the same migration: the checks run again whenever such a row is saved.

create function public.recipe_tag_keys()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select array['vegetarian','vegan','gluten_free','fish','meat',
               'spicy','quick','slow','baking']
$$;

create function public.taste_tag_keys()
returns text[]
language sql
immutable
set search_path = ''
as $$
  select public.recipe_tag_keys() || array['sweet_tooth','crowd','learning']
$$;

-- [tags] without duplicates, in the order of [keys] (unknown ones last, so
-- the check constraint still refuses them).
create function public.sorted_tags(tags text[], keys text[])
returns text[]
language sql
immutable
set search_path = ''
as $$
  select coalesce(
    (select array_agg(t order by array_position(keys, t), t)
       from (select distinct t from unnest(tags) as x(t)) s),
    '{}')
$$;

revoke execute on function public.recipe_tag_keys() from public, anon;
revoke execute on function public.taste_tag_keys() from public, anon;
revoke execute on function public.sorted_tags(text[], text[]) from public, anon;
grant execute on function public.recipe_tag_keys() to authenticated;
grant execute on function public.taste_tag_keys() to authenticated;
grant execute on function public.sorted_tags(text[], text[]) to authenticated;

-- ---------------------------------------------------------------------------
-- Recipes
-- ---------------------------------------------------------------------------

alter table public.recipes
  add column tags text[] not null default '{}'
    constraint recipes_tags_check check (tags <@ public.recipe_tag_keys());

create index recipes_tags_idx on public.recipes using gin (tags);

-- As in 007, plus the tags tidied like the utensils.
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
  new.tags := public.sorted_tags(new.tags, public.recipe_tag_keys());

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

-- Same columns as 20261211000001 with tags appended, so dependants stay valid.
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
  r.tags
from public.recipes r
join public.profiles p on p.id = r.author_id;

-- ---------------------------------------------------------------------------
-- Profiles
-- ---------------------------------------------------------------------------

alter table public.profiles
  add column taste_tags text[] not null default '{}'
    constraint profiles_taste_tags_check check (taste_tags <@ public.taste_tag_keys());

create function public.profiles_before_write()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.taste_tags := public.sorted_tags(new.taste_tags, public.taste_tag_keys());
  return new;
end;
$$;

revoke execute on function public.profiles_before_write() from public, anon, authenticated;

create trigger profiles_before_write
  before insert or update on public.profiles
  for each row execute function public.profiles_before_write();

-- ---------------------------------------------------------------------------
-- RPC: search recipes (title, description, ingredient lines), now also by tag
-- ---------------------------------------------------------------------------

drop function public.search_recipes(text, text, integer, integer);

create function public.search_recipes(
  q          text default null,
  kind       text default null,
  page_size  integer default 20,
  page       integer default 0,
  tag        text default null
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
     and (search_recipes.tag is null or rc.tags @> array[search_recipes.tag])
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

revoke execute on function public.search_recipes(text, text, integer, integer, text) from public, anon;
grant execute on function public.search_recipes(text, text, integer, integer, text) to authenticated;

-- ---------------------------------------------------------------------------
-- RPC: cooks I might like (at most 10): the people I don't follow yet who
-- have recipes, those with the most recipes carrying my tags first, then
-- those who share the most tastes with me, then the most active lately.
--   matches      [{"tag": "vegetarian", "n": 5}, ...] for my tags, most first
--   shared_tags  their tastes that are also mine
-- It reads only what every member can see (recipes, profiles) and my own
-- follows, so it runs as the caller.
-- ---------------------------------------------------------------------------

create function public.suggest_cooks()
returns table (
  id            uuid,
  username      text,
  display_name  text,
  avatar_key    text,
  avatar_color  text,
  recipe_count  bigint,
  matches       jsonb,
  shared_tags   text[]
)
language sql
stable
security invoker
set search_path = ''
as $$
  with me as (
    select coalesce((select p.taste_tags from public.profiles p
                      where p.id = (select auth.uid())), '{}') as tags
  ),
  cooks as (
    select p.id, p.username, p.display_name, p.avatar_key, p.avatar_color, p.taste_tags,
           (select count(*) from public.recipes r where r.author_id = p.id) as recipe_count,
           (select count(*) from public.recipes r
             where r.author_id = p.id and r.created_at > now() - interval '90 days') as recent
      from public.profiles p
     where p.id <> (select auth.uid())
       and not exists (select 1 from public.follows f
                        where f.follower_id = (select auth.uid()) and f.followee_id = p.id)
  )
  select c.id, c.username, c.display_name, c.avatar_key, c.avatar_color, c.recipe_count,
         m.matches,
         array(select t from unnest(c.taste_tags) as x(t) where t = any(me.tags)) as shared_tags
    from cooks c
   cross join me
   cross join lateral (
     select coalesce(jsonb_agg(jsonb_build_object('tag', s.tag, 'n', s.n)
                               order by s.n desc, array_position(me.tags, s.tag)), '[]'::jsonb) as matches,
            coalesce(sum(s.n), 0) as total
       from (select t as tag, count(*) as n
               from unnest(me.tags) as x(t)
               join public.recipes r on r.author_id = c.id and r.tags @> array[t]
              group by t) s
   ) m
   where c.recipe_count > 0
   order by m.total desc,
            cardinality(array(select t from unnest(c.taste_tags) as x(t) where t = any(me.tags))) desc,
            c.recent desc, c.recipe_count desc, lower(c.display_name), c.username
   limit 10;
$$;

revoke execute on function public.suggest_cooks() from public, anon;
grant execute on function public.suggest_cooks() to authenticated;
