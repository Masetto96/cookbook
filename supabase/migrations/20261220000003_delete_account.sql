-- Members can delete their own account.
--
-- Deleting the auth user takes everything of theirs with it, through the
-- foreign keys: profile, recipes (and their translations), comments,
-- favorites, follows, notebook rows, reports they made, feedback, and the
-- private copy of a hidden name. Other people's variations of their recipes
-- stay: parent_recipe_id is set to null by the foreign key (on delete set
-- null). Reports about their posts stay too: a report's target is not a
-- foreign key.
--
-- Runs as the function's owner, so the members-only guard triggers (which
-- look at current_user = 'authenticated') don't get in the way.

create function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not signed in';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;

revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
