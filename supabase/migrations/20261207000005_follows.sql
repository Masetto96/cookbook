-- Following: a member follows other members to see their recipes in the
-- "Recipes" section. One-way, no approval: every published recipe is visible
-- to all members anyway, so following only chooses whose recipes you see first.
-- Private: you see only whom you follow, never who follows you.

create table public.follows (
  follower_id uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  followee_id uuid not null references public.profiles (id) on delete cascade,
  created_at  timestamptz not null default now(),
  primary key (follower_id, followee_id),
  constraint follows_not_self check (follower_id <> followee_id)
);

create index follows_followee_idx on public.follows (followee_id);

alter table public.follows enable row level security;

revoke all on public.follows from public, anon, authenticated;
grant select, delete on public.follows to authenticated;
grant insert (follower_id, followee_id) on public.follows to authenticated;

create policy "follows: read own"
  on public.follows for select to authenticated
  using (follower_id = (select auth.uid()));

create policy "follows: follow as yourself"
  on public.follows for insert to authenticated
  with check (follower_id = (select auth.uid()));

create policy "follows: unfollow own"
  on public.follows for delete to authenticated
  using (follower_id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- RPC: the latest published recipes of the people I follow
-- ---------------------------------------------------------------------------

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
   where rc.status = 'published'
     and (following_recipes.kind is null or rc.kind = following_recipes.kind)
     and exists (select 1 from public.follows f
                  where f.follower_id = (select auth.uid())
                    and f.followee_id = rc.author_id)
   order by rc.published_at desc
   limit least(greatest(page_size, 1), 50)
  offset greatest(page, 0) * least(greatest(page_size, 1), 50);
$$;

-- ---------------------------------------------------------------------------
-- RPC: everyone in the cookbook but me, with their number of published
-- recipes and whether I follow them (the "Friends" section). The community is
-- small (invite-only); capped anyway.
-- ---------------------------------------------------------------------------

create function public.list_people()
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
         (select count(*) from public.recipes r
           where r.author_id = p.id and r.status = 'published') as recipe_count,
         exists (select 1 from public.follows f
                  where f.follower_id = (select auth.uid()) and f.followee_id = p.id) as following
    from public.profiles p
   where p.id <> (select auth.uid())
   order by lower(p.display_name), p.username
   limit 500;
$$;

revoke execute on function public.following_recipes(text, integer, integer) from public, anon;
revoke execute on function public.list_people() from public, anon;
grant execute on function public.following_recipes(text, integer, integer) to authenticated;
grant execute on function public.list_people() to authenticated;
