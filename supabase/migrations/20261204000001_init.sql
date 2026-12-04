-- Cookbook MVP schema
-- Everything is visible only to signed-in users (invite-only phase).
-- Recipes are either 'draft' (author only) or 'published' (whole community).

create extension if not exists pg_trgm with schema extensions;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Profiles
-- ---------------------------------------------------------------------------

create table public.profiles (
  id               uuid primary key references auth.users (id) on delete cascade,
  username         text not null unique
                   check (username ~ '^[a-z0-9_]{3,30}$'),
  display_name     text not null check (char_length(display_name) between 1 and 60),
  bio              text check (char_length(bio) <= 500),
  avatar_path      text,
  preferred_locale text not null default 'it'
                   check (preferred_locale in ('it','en','es','de','fr','el')),
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create trigger profiles_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

-- Create a profile automatically when a user accepts an invite / signs up.
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  base_name text;
  candidate text;
begin
  base_name := lower(regexp_replace(
    coalesce(new.raw_user_meta_data ->> 'username', split_part(new.email, '@', 1), 'cook'),
    '[^a-zA-Z0-9_]', '', 'g'));
  if char_length(base_name) < 3 then
    base_name := base_name || 'cook';
  end if;
  base_name := left(base_name, 24);

  candidate := base_name;
  while exists (select 1 from public.profiles where username = candidate) loop
    candidate := base_name || '_' || substr(md5(random()::text), 1, 4);
  end loop;

  insert into public.profiles (id, username, display_name)
  values (
    new.id,
    candidate,
    left(coalesce(new.raw_user_meta_data ->> 'display_name', split_part(new.email, '@', 1), candidate), 60)
  );
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Recipes
-- ---------------------------------------------------------------------------

create table public.recipes (
  id                uuid primary key default gen_random_uuid(),
  author_id         uuid not null default auth.uid()
                    references public.profiles (id) on delete cascade,
  -- Forks: points at the recipe this one was derived from.
  parent_recipe_id  uuid references public.recipes (id) on delete set null,
  fork_note         text check (char_length(fork_note) <= 500), -- "what I changed"
  title             text not null check (char_length(title) between 1 and 120),
  description       text check (char_length(description) <= 2000),
  language          text not null default 'it'
                    check (language in ('it','en','es','de','fr','el')),
  servings          integer not null default 4 check (servings between 1 and 100),
  prep_minutes      integer check (prep_minutes >= 0),
  cook_minutes      integer check (cook_minutes >= 0),
  tags              text[] not null default '{}',
  cover_photo_path  text,
  status            text not null default 'draft' check (status in ('draft','published')),
  published_at      timestamptz,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);

create index recipes_author_idx on public.recipes (author_id);
create index recipes_parent_idx on public.recipes (parent_recipe_id);
create index recipes_published_idx on public.recipes (published_at desc) where status = 'published';
create index recipes_tags_idx on public.recipes using gin (tags);
create index recipes_title_trgm_idx on public.recipes using gin (title extensions.gin_trgm_ops);

create trigger recipes_updated_at
  before update on public.recipes
  for each row execute function public.set_updated_at();

-- Normalise tags and keep published_at in sync with status.
create or replace function public.recipes_before_write()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.tags := coalesce(
    (select array_agg(distinct t order by t)
       from (select lower(btrim(x)) as t from unnest(new.tags) as x) s
      where t <> ''),
    '{}');

  if new.status = 'published' and (tg_op = 'INSERT' or old.status <> 'published') then
    new.published_at := now();
  elsif new.status = 'draft' then
    new.published_at := null;
  end if;
  return new;
end;
$$;

create trigger recipes_before_write
  before insert or update on public.recipes
  for each row execute function public.recipes_before_write();

create table public.recipe_ingredients (
  id         uuid primary key default gen_random_uuid(),
  recipe_id  uuid not null references public.recipes (id) on delete cascade,
  position   integer not null,
  section    text check (char_length(section) <= 80),  -- e.g. "For the sauce"
  quantity   numeric check (quantity > 0),             -- null = to taste / q.b.
  unit       text check (unit in ('g','kg','ml','l','tsp','tbsp','cup','piece','pinch','clove','slice','bunch','can')),
  name       text not null check (char_length(name) between 1 and 120),
  note       text check (char_length(note) <= 200),    -- e.g. "finely chopped"
  unique (recipe_id, position)
);

create index recipe_ingredients_name_trgm_idx
  on public.recipe_ingredients using gin (name extensions.gin_trgm_ops);

create table public.recipe_steps (
  id         uuid primary key default gen_random_uuid(),
  recipe_id  uuid not null references public.recipes (id) on delete cascade,
  position   integer not null,
  section    text check (char_length(section) <= 80),
  body       text not null check (char_length(body) between 1 and 4000),
  unique (recipe_id, position)
);

-- ---------------------------------------------------------------------------
-- Community: comments and "I made this"
-- ---------------------------------------------------------------------------

create table public.comments (
  id          uuid primary key default gen_random_uuid(),
  recipe_id   uuid not null references public.recipes (id) on delete cascade,
  author_id   uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  body        text not null check (char_length(body) between 1 and 2000),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index comments_recipe_idx on public.comments (recipe_id, created_at);

create trigger comments_updated_at
  before update on public.comments
  for each row execute function public.set_updated_at();

create table public.cooked_it (
  user_id     uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  recipe_id   uuid not null references public.recipes (id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (user_id, recipe_id)
);

create index cooked_it_recipe_idx on public.cooked_it (recipe_id);

-- ---------------------------------------------------------------------------
-- Personal: favorites and collections (owner only)
-- ---------------------------------------------------------------------------

create table public.favorites (
  user_id     uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  recipe_id   uuid not null references public.recipes (id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (user_id, recipe_id)
);

create table public.collections (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  name        text not null check (char_length(name) between 1 and 80),
  created_at  timestamptz not null default now()
);

create index collections_owner_idx on public.collections (owner_id);

create table public.collection_items (
  collection_id uuid not null references public.collections (id) on delete cascade,
  recipe_id     uuid not null references public.recipes (id) on delete cascade,
  added_at      timestamptz not null default now(),
  primary key (collection_id, recipe_id)
);

-- ---------------------------------------------------------------------------
-- Row Level Security
-- ---------------------------------------------------------------------------

-- Visibility check usable from policies on the recipes table itself
-- (a policy on recipes can't query recipes directly: infinite recursion).
create or replace function public.can_see_recipe(rid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.recipes r
     where r.id = rid
       and (r.status = 'published' or r.author_id = auth.uid())
  );
$$;

revoke execute on function public.can_see_recipe(uuid) from public, anon;
grant execute on function public.can_see_recipe(uuid) to authenticated;

alter table public.profiles            enable row level security;
alter table public.recipes             enable row level security;
alter table public.recipe_ingredients  enable row level security;
alter table public.recipe_steps        enable row level security;
alter table public.comments            enable row level security;
alter table public.cooked_it           enable row level security;
alter table public.favorites           enable row level security;
alter table public.collections         enable row level security;
alter table public.collection_items    enable row level security;

-- Invite-only phase: nothing for anonymous users.
revoke all on all tables in schema public from anon;

-- Profiles ------------------------------------------------------------------
create policy "profiles: members can read"
  on public.profiles for select to authenticated
  using (true);

create policy "profiles: update own"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- Recipes -------------------------------------------------------------------
create policy "recipes: read published or own"
  on public.recipes for select to authenticated
  using (status = 'published' or author_id = (select auth.uid()));

create policy "recipes: insert own"
  on public.recipes for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and (
      parent_recipe_id is null
      or public.can_see_recipe(parent_recipe_id)  -- can only fork what you can see
    )
  );

create policy "recipes: update own"
  on public.recipes for update to authenticated
  using (author_id = (select auth.uid()))
  with check (
    author_id = (select auth.uid())
    and (
      parent_recipe_id is null
      or public.can_see_recipe(parent_recipe_id)
    )
  );

create policy "recipes: delete own"
  on public.recipes for delete to authenticated
  using (author_id = (select auth.uid()));

-- Ingredients and steps follow their recipe -----------------------------------
create policy "ingredients: read if recipe visible"
  on public.recipe_ingredients for select to authenticated
  using (exists (select 1 from public.recipes r where r.id = recipe_id));

create policy "ingredients: write own recipe"
  on public.recipe_ingredients for all to authenticated
  using (exists (select 1 from public.recipes r
                  where r.id = recipe_id and r.author_id = (select auth.uid())))
  with check (exists (select 1 from public.recipes r
                       where r.id = recipe_id and r.author_id = (select auth.uid())));

create policy "steps: read if recipe visible"
  on public.recipe_steps for select to authenticated
  using (exists (select 1 from public.recipes r where r.id = recipe_id));

create policy "steps: write own recipe"
  on public.recipe_steps for all to authenticated
  using (exists (select 1 from public.recipes r
                  where r.id = recipe_id and r.author_id = (select auth.uid())))
  with check (exists (select 1 from public.recipes r
                       where r.id = recipe_id and r.author_id = (select auth.uid())));

-- Comments ------------------------------------------------------------------
create policy "comments: read if recipe visible"
  on public.comments for select to authenticated
  using (exists (select 1 from public.recipes r where r.id = recipe_id));

create policy "comments: insert own on published"
  on public.comments for insert to authenticated
  with check (
    author_id = (select auth.uid())
    and exists (select 1 from public.recipes r where r.id = recipe_id and r.status = 'published')
  );

create policy "comments: edit own"
  on public.comments for update to authenticated
  using (author_id = (select auth.uid()))
  with check (author_id = (select auth.uid()));

-- Authors can remove comments on their own recipes.
create policy "comments: delete own or on own recipe"
  on public.comments for delete to authenticated
  using (
    author_id = (select auth.uid())
    or exists (select 1 from public.recipes r
                where r.id = recipe_id and r.author_id = (select auth.uid()))
  );

-- I made this ----------------------------------------------------------------
create policy "cooked_it: read if recipe visible"
  on public.cooked_it for select to authenticated
  using (exists (select 1 from public.recipes r where r.id = recipe_id));

create policy "cooked_it: insert own on published"
  on public.cooked_it for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.recipes r where r.id = recipe_id and r.status = 'published')
  );

create policy "cooked_it: delete own"
  on public.cooked_it for delete to authenticated
  using (user_id = (select auth.uid()));

-- Favorites -----------------------------------------------------------------
create policy "favorites: own only"
  on public.favorites for all to authenticated
  using (user_id = (select auth.uid()))
  with check (
    user_id = (select auth.uid())
    and exists (select 1 from public.recipes r where r.id = recipe_id)
  );

-- Collections ---------------------------------------------------------------
create policy "collections: own only"
  on public.collections for all to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

create policy "collection_items: own collections only"
  on public.collection_items for all to authenticated
  using (exists (select 1 from public.collections c
                  where c.id = collection_id and c.owner_id = (select auth.uid())))
  with check (
    exists (select 1 from public.collections c
             where c.id = collection_id and c.owner_id = (select auth.uid()))
    and exists (select 1 from public.recipes r where r.id = recipe_id)
  );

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
  r.language,
  r.servings,
  r.prep_minutes,
  r.cook_minutes,
  coalesce(r.prep_minutes, 0) + coalesce(r.cook_minutes, 0) as total_minutes,
  r.tags,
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
-- RPC: search (title, description, ingredients, tags)
-- ---------------------------------------------------------------------------

create or replace function public.search_recipes(
  q          text default null,
  tag        text default null,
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
     and (tag is null or rc.tags @> array[lower(btrim(tag))])
     and (
       q is null or btrim(q) = ''
       or rc.title ilike '%' || btrim(q) || '%'
       or rc.description ilike '%' || btrim(q) || '%'
       or exists (select 1 from public.recipe_ingredients i
                   where i.recipe_id = rc.id and i.name ilike '%' || btrim(q) || '%')
     )
   order by rc.published_at desc
   limit least(greatest(page_size, 1), 50)
  offset greatest(page, 0) * least(greatest(page_size, 1), 50);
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
    author_id, parent_recipe_id, title, description, language, servings,
    prep_minutes, cook_minutes, tags, cover_photo_path, status
  ) values (
    auth.uid(), src.id, src.title, src.description, src.language, src.servings,
    src.prep_minutes, src.cook_minutes, src.tags, null, 'draft'
  )
  returning id into new_id;

  insert into public.recipe_ingredients (recipe_id, position, section, quantity, unit, name, note)
  select new_id, position, section, quantity, unit, name, note
    from public.recipe_ingredients where recipe_id = src.id;

  insert into public.recipe_steps (recipe_id, position, section, body)
  select new_id, position, section, body
    from public.recipe_steps where recipe_id = src.id;

  return new_id;
end;
$$;

-- ---------------------------------------------------------------------------
-- RPC: replace a recipe's ingredients and steps in one transaction
-- (used by the editor so a save is all-or-nothing)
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

  insert into public.recipe_ingredients (recipe_id, position, section, quantity, unit, name, note)
  select target_id,
         (ord - 1)::int,
         nullif(btrim(e ->> 'section'), ''),
         (e ->> 'quantity')::numeric,
         nullif(e ->> 'unit', ''),
         btrim(e ->> 'name'),
         nullif(btrim(e ->> 'note'), '')
    from jsonb_array_elements(coalesce(ingredients, '[]'::jsonb)) with ordinality as t(e, ord);

  insert into public.recipe_steps (recipe_id, position, section, body)
  select target_id,
         (ord - 1)::int,
         nullif(btrim(e ->> 'section'), ''),
         btrim(e ->> 'body')
    from jsonb_array_elements(coalesce(steps, '[]'::jsonb)) with ordinality as t(e, ord);
end;
$$;

revoke execute on function public.search_recipes(text, text, integer, integer) from public, anon;
revoke execute on function public.fork_recipe(uuid) from public, anon;
revoke execute on function public.save_recipe_content(uuid, jsonb, jsonb) from public, anon;
grant execute on function public.search_recipes(text, text, integer, integer) to authenticated;
grant execute on function public.fork_recipe(uuid) to authenticated;
grant execute on function public.save_recipe_content(uuid, jsonb, jsonb) to authenticated;

revoke execute on function public.handle_new_user() from public, anon, authenticated;
