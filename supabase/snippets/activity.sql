-- Activity queries: who uses the cookbook, how, and on what.
--
-- Run them in the Supabase dashboard's SQL editor (production project).
-- The editor shows only the last result of a script, so select one query
-- and press Run (Cmd+Enter runs the selection).
--
-- "Last seen" comes from auth.sessions: a session is refreshed about once an
-- hour while the app is open, so it also catches people who only read. A
-- session disappears when its owner logs out, so this misses anyone who
-- logged out and hasn't been back. Everything else is counted from what
-- people added (recipes, comments, favorites, follows).


-- 1. Overview ---------------------------------------------------------------

select
  (select count(*) from private.allowed_emails)                         as invited,
  (select count(*) from public.profiles)                                as members,
  (select count(distinct user_id) from auth.sessions
     where coalesce(refreshed_at, updated_at) > now() - interval '1 day')  as seen_last_24h,
  (select count(distinct user_id) from auth.sessions
     where coalesce(refreshed_at, updated_at) > now() - interval '7 days') as seen_last_7_days,
  (select count(*) from public.recipes)                                 as recipes,
  (select count(*) from public.recipes
     where created_at > now() - interval '7 days')                      as recipes_last_7_days,
  (select count(*) from public.comments)                                as comments,
  (select count(*) from public.favorites)                               as favorites,
  (select count(*) from public.follows)                                 as follows,
  (select count(*) from public.feedback)                                as feedback,
  (select count(*) from public.recipe_reports)                          as reports;


-- 2. Per person, most recently seen first -----------------------------------

select
  p.display_name,
  p.created_at::date                                            as joined,
  greatest(u.last_sign_in_at, s.last_session, r.last_recipe,
           c.last_comment, f.last_favorite, fo.last_follow)     as last_seen,
  r.recipes,
  r.variations                                                  as made_my_way,
  r.with_source                                                 as adapted_from_source,
  c.comments,
  f.favorites,
  fo.following,
  s.devices
from public.profiles p
join auth.users u on u.id = p.id
left join lateral (
  select max(coalesce(refreshed_at, updated_at)) as last_session,
         string_agg(distinct case
           when user_agent ilike 'Dart/%'                     then 'app'
           when user_agent ~* 'iPad|Tablet'                   then 'tablet web'
           when user_agent ~* 'iPhone'                        then 'iPhone web'
           when user_agent ~* 'Android'                       then 'Android web'
           when user_agent is not null                        then 'desktop web'
         end, ', ') as devices
  from auth.sessions where user_id = p.id
) s on true
left join lateral (
  select count(*)                                              as recipes,
         count(*) filter (where parent_recipe_id is not null)  as variations,
         count(*) filter (where source_url is not null
                            and parent_recipe_id is null)      as with_source,
         max(created_at)                                       as last_recipe
  from public.recipes where author_id = p.id
) r on true
left join lateral (
  select count(*) as comments, max(created_at) as last_comment
  from public.comments where author_id = p.id
) c on true
left join lateral (
  select count(*) as favorites, max(created_at) as last_favorite
  from public.favorites where user_id = p.id
) f on true
left join lateral (
  select count(*) as following, max(created_at) as last_follow
  from public.follows where follower_id = p.id
) fo on true
order by last_seen desc nulls last;


-- 3. Week by week, newest first ---------------------------------------------
-- active_people = people who added something that week (not readers).

with events as (
  select author_id as user_id, created_at, 'recipe' as kind from public.recipes
  union all
  select author_id, created_at, 'comment' from public.comments
  union all
  select user_id, created_at, 'favorite' from public.favorites
  union all
  select follower_id, created_at, 'follow' from public.follows
)
select
  date_trunc('week', created_at)::date            as week_of,
  count(*) filter (where kind = 'recipe')         as recipes,
  count(*) filter (where kind = 'comment')        as comments,
  count(*) filter (where kind = 'favorite')       as favorites,
  count(*) filter (where kind = 'follow')         as follows,
  count(distinct user_id)                         as active_people
from events
group by 1
order by 1 desc;


-- 4. Which features get used ------------------------------------------------
-- Voice and PDF recipes carry no source, so they count as written by hand.

select
  count(*)                                                        as recipes,
  count(*) filter (where parent_recipe_id is not null)            as made_my_way,
  count(*) filter (where source_url is not null
                     and parent_recipe_id is null)                as adapted_from_source,
  count(*) filter (where source_url is null
                     and parent_recipe_id is null)                as own_or_voice_or_pdf,
  count(*) filter (where cardinality(tags) > 0)                   as with_tags,
  count(*) filter (where total_minutes is not null)               as with_time,
  count(*) filter (where cardinality(utensils) > 0)               as with_utensils,
  count(*) filter (where kind = 'sweet')                          as sweet,
  count(*) filter (where kind = 'savoury')                        as savoury,
  (select count(*) from public.profiles
     where cardinality(taste_tags) > 0)                           as profiles_with_tastes,
  (select count(*) from public.profiles
     where bio is not null and btrim(bio) <> '')                  as profiles_with_bio
from public.recipes;


-- 5. Most popular recipes ---------------------------------------------------

select title, author, added, favorites, comments, variations
from (
  select
    r.title,
    a.display_name                                                       as author,
    r.created_at                                                         as created,
    r.created_at::date                                                   as added,
    (select count(*) from public.favorites f where f.recipe_id = r.id)        as favorites,
    (select count(*) from public.comments c where c.recipe_id = r.id)         as comments,
    (select count(*) from public.recipes v where v.parent_recipe_id = r.id)   as variations
  from public.recipes r
  join public.profiles a on a.id = r.author_id
) x
order by favorites + comments + variations desc, created desc
limit 20;


-- 6. Tags: on recipes and as tastes on profiles ----------------------------

select tag, sum(on_recipes) as on_recipes, sum(on_profiles) as on_profiles
from (
  select unnest(tags) as tag, 1 as on_recipes, 0 as on_profiles from public.recipes
  union all
  select unnest(taste_tags), 0, 1 from public.profiles
) t
group by tag
order by sum(on_recipes) + sum(on_profiles) desc, tag;


-- 7. Invited but never signed up -------------------------------------------

select a.name, a.email, a.added_at::date as invited_on
from private.allowed_emails a
where not exists (
  select 1 from auth.users u where lower(btrim(u.email)) = lower(btrim(a.email))
)
order by a.added_at;


-- 8. Devices (one row per logged-in session) -------------------------------
-- The installed app shows as "Dart/…": it can't tell Android from iOS.

select
  p.display_name,
  case
    when s.user_agent ilike 'Dart/%'                      then 'App (Android or iOS)'
    when s.user_agent ~* 'iPad|Tablet'                    then 'Web, tablet'
    when s.user_agent ~* 'iPhone|Android.*Mobile|Mobile'  then 'Web, phone'
    else                                                    'Web, desktop'
  end as device,
  s.user_agent,
  coalesce(s.refreshed_at, s.updated_at) as last_active
from auth.sessions s
left join public.profiles p on p.id = s.user_id
order by last_active desc;
