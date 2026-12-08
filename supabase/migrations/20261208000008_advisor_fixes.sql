-- Fixes for the Supabase database advisors:
--  * find_banned_word can no longer be called through the API. Only the word
--    filter trigger and handle_new_user use it; the trigger now runs as its
--    owner, so members never need to call it themselves (before, any member
--    could test words one at a time to read the private list).
--  * rls_auto_enable (created by the platform's "auto-enable RLS" setting, not
--    by a migration) is an event-trigger function that anon and authenticated
--    could reach at /rest/v1/rpc/rls_auto_enable. The event trigger keeps
--    working: Postgres does not check EXECUTE when an event trigger fires.
--  * recipe_ingredients and recipe_steps had two permissive SELECT policies
--    each, because the "write own recipe" policy was FOR ALL. It is split into
--    insert / update / delete, so reads are checked by one policy only. Who can
--    read or write what is unchanged.

-- ---------------------------------------------------------------------------
-- Word filter
-- ---------------------------------------------------------------------------

-- Safe as security definer: search_path is already '' and the function only
-- reads NEW / OLD and its trigger arguments. Still not callable directly
-- (trigger functions never are, and EXECUTE stays revoked).
alter function public.reject_banned_words() security definer;

revoke execute on function public.find_banned_word(text) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Platform function: only present on hosted projects
-- ---------------------------------------------------------------------------

do $$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated;
  end if;
end
$$;

-- ---------------------------------------------------------------------------
-- Ingredients and steps: one SELECT policy each
-- ---------------------------------------------------------------------------

drop policy "ingredients: write own recipe" on public.recipe_ingredients;

create policy "ingredients: add to own recipe"
  on public.recipe_ingredients for insert to authenticated
  with check (exists (select 1 from public.recipes r
                       where r.id = recipe_id and r.author_id = (select auth.uid())));

create policy "ingredients: edit own recipe"
  on public.recipe_ingredients for update to authenticated
  using (exists (select 1 from public.recipes r
                  where r.id = recipe_id and r.author_id = (select auth.uid())))
  with check (exists (select 1 from public.recipes r
                       where r.id = recipe_id and r.author_id = (select auth.uid())));

create policy "ingredients: remove from own recipe"
  on public.recipe_ingredients for delete to authenticated
  using (exists (select 1 from public.recipes r
                  where r.id = recipe_id and r.author_id = (select auth.uid())));

drop policy "steps: write own recipe" on public.recipe_steps;

create policy "steps: add to own recipe"
  on public.recipe_steps for insert to authenticated
  with check (exists (select 1 from public.recipes r
                       where r.id = recipe_id and r.author_id = (select auth.uid())));

create policy "steps: edit own recipe"
  on public.recipe_steps for update to authenticated
  using (exists (select 1 from public.recipes r
                  where r.id = recipe_id and r.author_id = (select auth.uid())))
  with check (exists (select 1 from public.recipes r
                       where r.id = recipe_id and r.author_id = (select auth.uid())));

create policy "steps: remove from own recipe"
  on public.recipe_steps for delete to authenticated
  using (exists (select 1 from public.recipes r
                  where r.id = recipe_id and r.author_id = (select auth.uid())));
