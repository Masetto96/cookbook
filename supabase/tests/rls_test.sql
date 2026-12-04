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
  ('00000000-0000-0000-0000-00000000000b', 'bob@example.com', '{"display_name":"Roberto 100%"}'),
  ('00000000-0000-0000-0000-00000000000c', 'alice@other.org', '{}');

select t.ok((select count(*) = 3 from public.profiles), 'profiles created by trigger');
select t.ok((select username = 'alice' and display_name = 'Alice' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000a'), 'profile username/display name');
select t.ok((select username like 'alice\_%' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000c'), 'duplicate username gets suffix');

-- Alice creates a published recipe and a draft ----------------------------------
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');

insert into public.recipes (id, title, status)
values ('10000000-0000-0000-0000-000000000001', 'Carbonara', 'published');
insert into public.recipes (id, title)
values ('10000000-0000-0000-0000-000000000002', 'Secret ragù');

select public.save_recipe_content(
  '10000000-0000-0000-0000-000000000001',
  '[{"line":"  320 g spaghetti "},
    {"line":"   "},
    {"line":"150 g guanciale"},
    {"line":""},
    {"line":"pepe nero q.b.\r"}]'::jsonb,
  '[{"body":"Boil the pasta"},{"body":"\n"},{"body":"  Crisp the guanciale\nthen mix  "}]'::jsonb);

select t.ok((select array_agg(line order by position) = array['320 g spaghetti','150 g guanciale','pepe nero q.b.']
               and array_agg(position order by position) = array[0,1,2]
               from public.recipe_ingredients
              where recipe_id = '10000000-0000-0000-0000-000000000001'),
            'save_recipe_content: lines trimmed, blanks skipped, positions contiguous');
select t.ok((select array_agg(body order by position) = array['Boil the pasta', E'Crisp the guanciale\nthen mix']
               and array_agg(position order by position) = array[0,1]
               from public.recipe_steps
              where recipe_id = '10000000-0000-0000-0000-000000000001'),
            'save_recipe_content: steps trimmed, blanks skipped, inner newlines kept');
select t.fails($$select public.save_recipe_content('10000000-0000-0000-0000-000000000001',
                   jsonb_build_array(jsonb_build_object('line', repeat('x', 201))), '[]')$$,
               'ingredient line longer than 200 chars rejected');
select t.ok((select count(*) = 3 from public.recipe_ingredients
              where recipe_id = '10000000-0000-0000-0000-000000000001'),
            'failed save leaves previous content intact');
select public.save_recipe_content('10000000-0000-0000-0000-000000000002',
  '[{"line":"500 g macinato"}]'::jsonb, '[{"body":"Cook slowly"}]'::jsonb);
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
select t.fails($$insert into public.recipe_ingredients (recipe_id, position, line)
                 values ('10000000-0000-0000-0000-000000000001', 9, 'cream')$$,
               'bob cannot add ingredients to alice recipe');
select t.fails($$select public.save_recipe_content('10000000-0000-0000-0000-000000000001', '[]', '[]')$$,
               'bob cannot use save_recipe_content on alice recipe');
select t.fails($$select public.save_recipe_content('10000000-0000-0000-0000-000000000001',
                   '[{"line":"1 kg panna"}]', '[{"body":"Add cream"}]')$$,
               'bob cannot overwrite alice recipe content with new shapes');
select t.fails($$select public.save_recipe_content('10000000-0000-0000-0000-000000000002',
                   '[{"line":"x"}]', '[]')$$,
               'bob cannot use save_recipe_content on alice draft');
select t.ok((select count(*) = 3 from public.recipe_ingredients
              where recipe_id = '10000000-0000-0000-0000-000000000001'), 'alice ingredients untouched');
select t.affects_none($$update public.profiles set display_name = 'x'
                        where id = '00000000-0000-0000-0000-00000000000a'$$,
               'bob cannot edit alice profile');

-- Search
select t.ok((select count(*) = 1 from public.search_recipes('guanc')), 'search by ingredient');
select t.ok((select count(*) = 1 from public.search_recipes('carbo')), 'search by title prefix');
select t.ok((select count(*) = 0 from public.search_recipes('ragù')), 'search ignores others drafts');
select t.ok((select count(*) = 1 from public.search_recipes('PEPE NERO')), 'search by ingredient line, case-insensitive');
select t.ok((select count(*) = 0 from public.search_recipes('macinato')), 'search ignores draft ingredients');
select t.ok((select count(*) = 1 from public.search_recipes(null)), 'empty search = latest published');
select t.ok((select count(*) = 1 from public.search_recipes('  ', null, 20, 0)), 'blank search = latest published');

-- People search
select t.ok((select count(*) = 2 from public.search_people('ALI')), 'search_people by username (case-insensitive)');
select t.ok((select username = 'alice' and display_name = 'Alice' and recipe_count = 1
               from public.search_people('ali') limit 1),
            'search_people: most recipes first, counts only published (draft not counted)');
select t.ok((select recipe_count = 0 from public.search_people('ali')
              where id = '00000000-0000-0000-0000-00000000000c'), 'search_people: zero recipes counted as 0');
select t.ok((select count(*) = 1 and bool_and(id = '00000000-0000-0000-0000-00000000000b')
               from public.search_people('rob')), 'search_people by display name');
select t.ok((select count(*) = 1 and bool_and(username = 'bob') from public.search_people('%')),
            'search_people: % is literal (only the name containing %)');
select t.ok((select count(*) = 0 from public.search_people('a_i')), 'search_people: _ is literal');
select t.ok((select count(*) = 1 and bool_and(id = '00000000-0000-0000-0000-00000000000c')
               from public.search_people('e_')), 'search_people: matches literal _ in username');
select t.ok((select count(*) = 1 from public.search_people('0%')), 'search_people: matches literal % in name');
select t.ok((select count(*) = 0 from public.search_people('1%0')), 'search_people: % is not a wildcard mid-string');
select t.ok((select count(*) = 0 from public.search_people('')), 'search_people: empty q returns nothing');
select t.ok((select count(*) = 0 from public.search_people('   ')), 'search_people: blank q returns nothing');
select t.ok((select count(*) = 0 from public.search_people(null)), 'search_people: null q returns nothing');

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

select t.ok((select array_agg(line order by position) = array['320 g spaghetti','150 g guanciale','pepe nero q.b.']
               from public.recipe_ingredients i join fork_id f on f.id = i.recipe_id),
            'fork copied ingredient lines in order');
select t.ok((select r.title = 'Carbonara' and r.servings = 4 and r.cover_photo_path is null and r.published_at is null
               from public.recipes r join fork_id f on f.id = r.id), 'fork copied recipe fields');
select t.ok((select count(*) = 1 from public.search_people('bob') where recipe_count = 0),
            'search_people: bob draft fork not counted');

-- Favorites
insert into public.favorites (recipe_id) values ('10000000-0000-0000-0000-000000000001');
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
select t.ok((select count(*) = 1 and bool_and(recipe_count = 1) from public.search_people('alice')
              where id = '00000000-0000-0000-0000-00000000000a'),
            'search_people: own draft not counted even for the author');
select t.ok((select count(*) = 0 from pg_tables where schemaname = 'public'
              and tablename in ('collections', 'collection_items')), 'collections dropped');
select t.ok((select count(*) = 0 from information_schema.columns where table_schema = 'public'
              and table_name = 'recipe_cards'
              and column_name in ('tags','language','prep_minutes','cook_minutes','total_minutes')),
            'recipe_cards has no dropped columns');
select t.ok((select count(*) = 1 from storage.objects), 'members can read photos');
select t.affects_none($$delete from storage.objects$$, 'cannot delete others photos');

-- Categories (kind)
select t.ok((select kind = 'savoury' from public.recipes
              where id = '10000000-0000-0000-0000-000000000001'), 'kind defaults to savoury');
insert into public.recipes (id, title, status, kind)
values ('10000000-0000-0000-0000-000000000003', 'Tiramisù', 'published', 'sweet');
select t.fails($$insert into public.recipes (title, kind) values ('odd', 'spicy')$$,
               'invalid kind rejected by check constraint');
select t.fails($$update public.recipes set kind = 'Sweet'
                  where id = '10000000-0000-0000-0000-000000000001'$$,
               'kind is case-sensitive: Sweet rejected');
select t.ok((select count(*) = 2 from public.search_recipes(null)), 'search without kind returns both');
select t.ok((select count(*) = 2 from public.search_recipes(null, null)), 'kind null = both');
select t.ok((select count(*) = 1 and bool_and(title = 'Tiramisù')
               from public.search_recipes(null, 'sweet')), 'search filters by kind sweet');
select t.ok((select count(*) = 1 and bool_and(title = 'Carbonara')
               from public.search_recipes(null, 'savoury')), 'search filters by kind savoury');
select t.ok((select count(*) = 0 from public.search_recipes('carbo', 'sweet')), 'kind filter combines with q');
select t.ok((select count(*) = 1 from public.search_recipes(q => 'tira', kind => 'sweet', page_size => 5, page => 0)),
            'search_recipes named params');
select t.ok((select kind = 'sweet' from public.recipe_cards
              where id = '10000000-0000-0000-0000-000000000003'), 'recipe_cards exposes kind');

delete from public.comments where recipe_id = '10000000-0000-0000-0000-000000000001';
select t.ok((select count(*) = 0 from public.comments), 'author can remove comments on own recipe');

-- Bob forks the sweet recipe: kind is copied ---------------------------------------
select t.login('00000000-0000-0000-0000-00000000000b');
create temp table fork2_id as select public.fork_recipe('10000000-0000-0000-0000-000000000003') as id;
select t.ok((select r.kind = 'sweet' from public.recipes r join fork2_id f on f.id = r.id),
            'fork copies kind');

-- Anonymous ----------------------------------------------------------------------
reset role;
select set_config('request.jwt.claims', '', false);
set role anon;
select t.fails($$select * from public.recipes$$, 'anon cannot read recipes');
select t.fails($$select * from public.recipe_cards$$, 'anon cannot read recipe_cards');
select t.fails($$select * from public.profiles$$, 'anon cannot read profiles');
select t.fails($$select public.search_recipes('carbo')$$, 'anon cannot call search');
select t.fails($$select public.search_people('ali')$$, 'anon cannot call search_people');
select t.fails($$select public.save_recipe_content('10000000-0000-0000-0000-000000000001', '[]', '[]')$$,
               'anon cannot call save_recipe_content');
select t.fails($$select * from public.recipe_ingredients$$, 'anon cannot read ingredients');

reset role;
\echo ALL RLS TESTS PASSED
