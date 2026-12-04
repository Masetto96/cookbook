-- RLS behaviour tests. Run after local_stub.sql + migrations (see run_local_tests.sh).
\set ON_ERROR_STOP on

create schema t;
grant usage on schema t to anon, authenticated;

create function t.ok(cond boolean, msg text) returns void language plpgsql as $$
begin
  if cond is distinct from true then raise exception 'FAIL: %', msg; end if;
  raise notice 'ok - %', msg;
end $$;

-- Runs a statement that must fail (permission / RLS / check violation).
create function t.fails(stmt text, msg text) returns void language plpgsql as $$
begin
  begin
    execute stmt;
  exception when others then
    raise notice 'ok - % (%)', msg, sqlerrm;
    return;
  end;
  raise exception 'FAIL: expected error: %', msg;
end $$;

-- Runs a statement that must silently affect 0 rows (RLS-filtered update/delete).
create function t.affects_none(stmt text, msg text) returns void language plpgsql as $$
declare n int;
begin
  execute stmt;
  get diagnostics n = row_count;
  if n <> 0 then raise exception 'FAIL: % (affected % rows)', msg, n; end if;
  raise notice 'ok - %', msg;
end $$;

grant execute on all functions in schema t to anon, authenticated;

create function t.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, false);
$$;
grant execute on function t.login(uuid) to anon, authenticated;

-- Users (as admin, like accepting an invite) -----------------------------------
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'alice@example.com', '{"display_name":"Alice"}'),
  ('00000000-0000-0000-0000-00000000000b', 'bob@example.com', '{}'),
  ('00000000-0000-0000-0000-00000000000c', 'alice@other.org', '{}');

select t.ok((select count(*) = 3 from public.profiles), 'profiles created by trigger');
select t.ok((select username = 'alice' and display_name = 'Alice' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000a'), 'profile username/display name');
select t.ok((select username like 'alice\_%' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000c'), 'duplicate username gets suffix');

-- Alice creates a published recipe and a draft ----------------------------------
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');

insert into public.recipes (id, title, status, tags)
values ('10000000-0000-0000-0000-000000000001', 'Carbonara', 'published', array[' Pasta ', 'ROMA', 'pasta', '']);
insert into public.recipes (id, title)
values ('10000000-0000-0000-0000-000000000002', 'Secret ragù');

select public.save_recipe_content(
  '10000000-0000-0000-0000-000000000001',
  '[{"quantity":320,"unit":"g","name":"spaghetti"},
    {"quantity":150,"unit":"g","name":"guanciale"},
    {"quantity":null,"unit":null,"name":"pepe nero","note":"q.b."}]'::jsonb,
  '[{"body":"Boil the pasta"},{"body":"Crisp the guanciale"}]'::jsonb);

select t.ok((select tags = array['pasta','roma'] from public.recipes
              where id = '10000000-0000-0000-0000-000000000001'), 'tags normalised');
select t.ok((select published_at is not null from public.recipes
              where id = '10000000-0000-0000-0000-000000000001'), 'published_at set');
select t.ok((select count(*) = 3 from public.recipe_ingredients
              where recipe_id = '10000000-0000-0000-0000-000000000001'), 'ingredients saved');

select t.fails($$insert into public.recipes (title, author_id)
                 values ('spoof', '00000000-0000-0000-0000-00000000000b')$$,
               'cannot create recipe as someone else');

-- Bob ---------------------------------------------------------------------------
select t.login('00000000-0000-0000-0000-00000000000b');

select t.ok((select count(*) = 1 from public.recipes), 'bob sees only published recipe');
select t.ok((select count(*) = 0 from public.recipe_ingredients
              where recipe_id = '10000000-0000-0000-0000-000000000002'), 'draft ingredients hidden');
select t.ok((select count(*) = 3 from public.recipe_ingredients), 'published ingredients visible');

select t.affects_none($$update public.recipes set title = 'hacked'$$, 'bob cannot edit alice recipe');
select t.affects_none($$delete from public.recipes$$, 'bob cannot delete alice recipe');
select t.affects_none($$delete from public.recipe_ingredients$$, 'bob cannot delete alice ingredients');
select t.fails($$insert into public.recipe_ingredients (recipe_id, position, name)
                 values ('10000000-0000-0000-0000-000000000001', 9, 'cream')$$,
               'bob cannot add ingredients to alice recipe');
select t.fails($$select public.save_recipe_content('10000000-0000-0000-0000-000000000001', '[]', '[]')$$,
               'bob cannot use save_recipe_content on alice recipe');
select t.affects_none($$update public.profiles set display_name = 'x'
                        where id = '00000000-0000-0000-0000-00000000000a'$$,
               'bob cannot edit alice profile');

-- Search
select t.ok((select count(*) = 1 from public.search_recipes('guanc')), 'search by ingredient');
select t.ok((select count(*) = 1 from public.search_recipes('carbo')), 'search by title prefix');
select t.ok((select count(*) = 0 from public.search_recipes('ragù')), 'search ignores others drafts');
select t.ok((select count(*) = 1 from public.search_recipes(null, 'PASTA')), 'search by tag');

-- Comments / cooked it
insert into public.comments (recipe_id, body) values ('10000000-0000-0000-0000-000000000001', 'Buonissima!');
insert into public.cooked_it (recipe_id) values ('10000000-0000-0000-0000-000000000001');
select t.fails($$insert into public.comments (recipe_id, body)
                 values ('10000000-0000-0000-0000-000000000002', 'peek')$$,
               'cannot comment on a draft');
select t.fails($$insert into public.cooked_it (recipe_id, user_id)
                 values ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000c')$$,
               'cannot mark cooked for someone else');

-- Forks
select t.fails($$select public.fork_recipe('10000000-0000-0000-0000-000000000002')$$,
               'cannot fork a draft you cannot see');
select t.fails($$insert into public.recipes (title, parent_recipe_id)
                 values ('sneaky', '10000000-0000-0000-0000-000000000002')$$,
               'cannot set invisible draft as parent directly');

create temp table fork_id as select public.fork_recipe('10000000-0000-0000-0000-000000000001') as id;
select t.ok((select r.status = 'draft' and r.author_id = '00000000-0000-0000-0000-00000000000b'
                    and r.parent_recipe_id = '10000000-0000-0000-0000-000000000001'
               from public.recipes r join fork_id f on f.id = r.id), 'fork is bob draft linked to original');
select t.ok((select count(*) = 3 from public.recipe_ingredients i join fork_id f on f.id = i.recipe_id),
            'fork copied ingredients');
select t.ok((select count(*) = 2 from public.recipe_steps s join fork_id f on f.id = s.recipe_id),
            'fork copied steps');

-- Favorites and collections
insert into public.favorites (recipe_id) values ('10000000-0000-0000-0000-000000000001');
insert into public.collections (id, name) values ('20000000-0000-0000-0000-000000000001', 'Domenica');
insert into public.collection_items (collection_id, recipe_id)
values ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001');
select t.fails($$insert into public.favorites (recipe_id) values ('10000000-0000-0000-0000-000000000002')$$,
               'cannot favorite a hidden draft');

-- Storage
insert into storage.objects (bucket_id, name)
values ('photos', '00000000-0000-0000-0000-00000000000b/recipes/x.jpg');
select t.fails($$insert into storage.objects (bucket_id, name)
                 values ('photos', '00000000-0000-0000-0000-00000000000a/evil.jpg')$$,
               'cannot upload into another user folder');

-- Alice again: sees counts, moderates comment, private data of bob hidden ------
select t.login('00000000-0000-0000-0000-00000000000a');

select t.ok((select comment_count = 1 and cooked_count = 1 and fork_count = 0
               from public.recipe_cards where id = '10000000-0000-0000-0000-000000000001'),
            'counts: bob fork is a draft so not counted for alice');
select t.ok((select count(*) = 0 from public.favorites), 'favorites are private');
select t.ok((select count(*) = 0 from public.collections), 'collections are private');
select t.ok((select count(*) = 0 from public.collection_items), 'collection items are private');
select t.fails($$insert into public.collection_items (collection_id, recipe_id)
                 values ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001')$$,
               'cannot add to someone else collection');
select t.ok((select count(*) = 1 from storage.objects), 'members can read photos');
select t.affects_none($$delete from storage.objects$$, 'cannot delete others photos');

delete from public.comments where recipe_id = '10000000-0000-0000-0000-000000000001';
select t.ok((select count(*) = 0 from public.comments), 'author can remove comments on own recipe');

-- Anonymous ----------------------------------------------------------------------
reset role;
select set_config('request.jwt.claims', '', false);
set role anon;
select t.fails($$select * from public.recipes$$, 'anon cannot read recipes');
select t.fails($$select * from public.recipe_cards$$, 'anon cannot read recipe_cards');
select t.fails($$select * from public.profiles$$, 'anon cannot read profiles');
select t.fails($$select public.search_recipes('carbo')$$, 'anon cannot call search');

reset role;
\echo ALL RLS TESTS PASSED
