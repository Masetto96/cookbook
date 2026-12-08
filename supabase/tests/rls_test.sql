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

-- Runs a statement that must be refused by the word filter with exactly this word.
create function t.banned(stmt text, word text, msg text) returns void language plpgsql as $$
declare st text; m text; d text;
begin
  begin
    execute stmt;
  exception when others then
    get stacked diagnostics st = returned_sqlstate, m = message_text, d = pg_exception_detail;
    if st = 'P0001' and m = 'banned_word' and d = word then
      raise notice 'ok - % (banned_word: %)', msg, d;
      return;
    end if;
    raise exception 'FAIL: % (got % / % / %)', msg, st, m, d;
  end;
  raise exception 'FAIL: expected banned_word: %', msg;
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
select t.ok((select r.title = 'Carbonara' and r.servings = 4 and r.icon is null and r.published_at is null
               from public.recipes r join fork_id f on f.id = r.id), 'fork copied recipe fields (null icon stays null)');
select t.ok((select count(*) = 1 from public.search_people('bob') where recipe_count = 0),
            'search_people: bob draft fork not counted');

-- Favorites
insert into public.favorites (recipe_id) values ('10000000-0000-0000-0000-000000000001');
select t.fails($$insert into public.favorites (recipe_id) values ('10000000-0000-0000-0000-000000000002')$$,
               'cannot favorite a hidden draft');

-- Storage: photos are gone (migration 004 drops the bucket's policies)
reset role;
insert into storage.objects (bucket_id, name)
values ('photos', '00000000-0000-0000-0000-00000000000b/recipes/old.jpg');
set role authenticated;
select t.fails($$insert into storage.objects (bucket_id, name)
                 values ('photos', '00000000-0000-0000-0000-00000000000b/recipes/x.jpg')$$,
               'cannot upload photos any more, not even into own folder');
select t.fails($$insert into storage.objects (bucket_id, name)
                 values ('photos', '00000000-0000-0000-0000-00000000000a/evil.jpg')$$,
               'cannot upload into another user folder');
select t.ok((select count(*) = 0 from storage.objects), 'cannot read photos any more, not even own');
select t.affects_none($$delete from storage.objects$$, 'cannot delete own old photos');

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
select t.ok((select count(*) = 0 from storage.objects), 'members cannot read photos');
select t.affects_none($$delete from storage.objects$$, 'cannot delete others photos');
select t.ok((select count(*) = 0 from pg_policies where schemaname = 'storage' and tablename = 'objects'
              and policyname like 'photos:%'), 'photo storage policies dropped');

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

-- =================================================================================
-- Notebook batch (migration 004): avatars, utensils, word filter
-- =================================================================================

-- Avatars ---------------------------------------------------------------------------
reset role;
select t.ok((select bool_and(avatar_key = 'spoon' and avatar_color = 'ink') from public.profiles),
            'avatar defaults: spoon / ink');
select t.ok((select count(*) = 0 from information_schema.columns where table_schema = 'public'
              and table_name = 'profiles' and column_name = 'avatar_path'), 'profiles.avatar_path dropped');

-- A new user whose invite display name trips the filter still gets a profile.
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000d', 'zed@example.com', '{"display_name":"Che cazzo"}'),
  ('00000000-0000-0000-0000-00000000000e', 'merda@example.com', '{}');
select t.ok((select display_name = 'zed' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000d'),
            'banned invite display name falls back to the username');
select t.ok((select username = 'merda' and display_name = 'Cook' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000e'),
            'banned e-mail name and username fall back to "Cook"');

set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');

update public.profiles set avatar_key = 'whisk', avatar_color = 'basil'
 where id = '00000000-0000-0000-0000-00000000000a';
select t.ok((select avatar_key = 'whisk' and avatar_color = 'basil' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000a'), 'user picks avatar + colour');
select t.fails($$update public.profiles set avatar_key = 'fork'
                  where id = '00000000-0000-0000-0000-00000000000a'$$, 'invalid avatar key rejected');
select t.fails($$update public.profiles set avatar_color = 'red'
                  where id = '00000000-0000-0000-0000-00000000000a'$$, 'invalid avatar colour rejected');
select t.fails($$update public.profiles set avatar_key = 'Moka'
                  where id = '00000000-0000-0000-0000-00000000000a'$$, 'avatar key is case-sensitive');
select t.fails($$update public.profiles set avatar_key = null
                  where id = '00000000-0000-0000-0000-00000000000a'$$, 'avatar key cannot be null');
select t.affects_none($$update public.profiles set avatar_key = 'lemon'
                        where id = '00000000-0000-0000-0000-00000000000b'$$,
               'cannot change someone else avatar');

select t.ok((select author_avatar_key = 'whisk' and author_avatar_color = 'basil' from public.recipe_cards
              where id = '10000000-0000-0000-0000-000000000001'), 'recipe_cards exposes author avatar key + colour');
select t.ok((select count(*) = 3 from information_schema.columns where table_schema = 'public'
              and table_name = 'recipe_cards'
              and column_name in ('author_avatar_key', 'author_avatar_color', 'utensils')),
            'recipe_cards has author_avatar_key, author_avatar_color, utensils');
select t.ok((select count(*) = 0 from information_schema.columns where table_schema = 'public'
              and table_name = 'recipe_cards' and column_name like '%avatar_path%'),
            'recipe_cards has no avatar_path');
select t.ok((select avatar_key = 'whisk' and avatar_color = 'basil'
               from public.search_people('alice')
              where id = '00000000-0000-0000-0000-00000000000a'),
            'search_people exposes avatar key + colour');
select t.ok((select 'avatar_key' = any(proargnames) and 'avatar_color' = any(proargnames)
                    and not ('avatar_path' = any(proargnames))
               from pg_proc where oid = 'public.search_people(text)'::regprocedure),
            'search_people has no avatar_path column');
select t.ok((select count(*) = 1 from public.search_recipes('carbo')), 'search_recipes still works after recreate');

-- Utensils ----------------------------------------------------------------------------
select t.ok((select utensils = '{}' from public.recipes
              where id = '10000000-0000-0000-0000-000000000001'), 'utensils default to empty');
insert into public.recipes (id, title, status, utensils)
values ('10000000-0000-0000-0000-000000000004', 'Pizza', 'published',
        array['whisk','oven','whisk','scale','rolling_pin','oven']);
select t.ok((select utensils = array['oven','whisk','rolling_pin','scale'] from public.recipes
              where id = '10000000-0000-0000-0000-000000000004'),
            'utensils deduped and kept in the fixed order');
select t.fails($$insert into public.recipes (title, utensils) values ('x', array['oven','microwave'])$$,
               'unknown utensil rejected');
select t.fails($$insert into public.recipes (title, utensils) values ('x', array['Oven'])$$,
               'utensil keys are case-sensitive');
select t.fails($$insert into public.recipes (title, utensils) values ('x', array['oven', null])$$,
               'null utensil rejected');
select t.fails($$update public.recipes set utensils = array['spoon']
                  where id = '10000000-0000-0000-0000-000000000004'$$, 'unknown utensil rejected on update');
update public.recipes set utensils = array['pan','stove','pan','pot','mixer','blender','baking_tin']
 where id = '10000000-0000-0000-0000-000000000004';
select t.ok((select utensils = array['stove','pot','pan','baking_tin','mixer','blender'] from public.recipes
              where id = '10000000-0000-0000-0000-000000000004'), 'utensils normalised on update, all keys valid');
select t.ok((select published_at is not null from public.recipes
              where id = '10000000-0000-0000-0000-000000000004'), 'before-write trigger still sets published_at');
select t.ok((select utensils = array['stove','pot','pan','baking_tin','mixer','blender'] from public.recipe_cards
              where id = '10000000-0000-0000-0000-000000000004'), 'recipe_cards exposes utensils');

-- Icons ---------------------------------------------------------------------------------
select t.ok((select icon is null from public.recipes
              where id = '10000000-0000-0000-0000-000000000001'), 'icon defaults to null (app chooses)');
update public.recipes set icon = 'pizza' where id = '10000000-0000-0000-0000-000000000004';
select t.ok((select icon = 'pizza' from public.recipes
              where id = '10000000-0000-0000-0000-000000000004'), 'valid icon saved');
insert into public.recipes (id, title, kind, icon) values
  ('10000000-0000-0000-0000-00000000000a', 'Crostata', 'sweet', 'tart');
select t.ok((select icon = 'tart' from public.recipes
              where id = '10000000-0000-0000-0000-00000000000a'), 'icon set on insert');
update public.recipes set icon = null where id = '10000000-0000-0000-0000-00000000000a';
select t.ok((select icon is null from public.recipes
              where id = '10000000-0000-0000-0000-00000000000a'), 'icon can be set back to null');
delete from public.recipes where id = '10000000-0000-0000-0000-00000000000a';
select t.fails($$insert into public.recipes (title, icon) values ('x', 'burger')$$, 'unknown icon rejected');
select t.fails($$insert into public.recipes (title, icon) values ('x', 'Pizza')$$, 'icon keys are case-sensitive');
select t.fails($$insert into public.recipes (title, icon) values ('x', '')$$, 'empty icon rejected');
select t.fails($$update public.recipes set icon = 'spoon'
                  where id = '10000000-0000-0000-0000-000000000004'$$, 'unknown icon rejected on update');
insert into public.recipes (title, icon)
select 'Icon test ' || k, k
  from unnest(array['pot','pasta','soup','bread','pizza','fish','meat',
                    'salad','cake','biscuits','tart','jar']) k;
select t.ok((select count(distinct icon) = 12 from public.recipes where title like 'Icon test %'),
            'all 12 icon keys accepted');
delete from public.recipes where title like 'Icon test %';
select t.ok((select icon = 'pizza' from public.recipe_cards
              where id = '10000000-0000-0000-0000-000000000004'), 'recipe_cards exposes icon');
select t.ok((select icon = 'pizza' from public.search_recipes('pizza')), 'search_recipes returns icon');
select t.ok((select count(*) = 0 from information_schema.columns where table_schema = 'public'
              and table_name in ('recipes', 'recipe_cards') and column_name = 'cover_photo_path'),
            'cover_photo_path dropped from recipes and recipe_cards');

-- Word filter (as alice, an ordinary member) -------------------------------------------
select t.ok(public.find_banned_word('che cazzo dici') = 'cazzo', 'authenticated can call find_banned_word');
select t.ok(public.find_banned_word('C4ZZO') = 'cazzo', 'leetspeak + upper case: C4ZZO');
select t.ok(public.find_banned_word('Cazzò!') = 'cazzo', 'accents removed: Cazzò');
select t.ok(public.find_banned_word('MERDÀ') = 'merda', 'upper-case accented letter: MERDÀ');
select t.ok(public.find_banned_word('what a $H1T show') = 'shit', 'leetspeak $ and 1: $H1T');
select t.ok(public.find_banned_word('you @ssh0le') = 'asshole', 'leetspeak @ and 0: @ssh0le');
select t.ok(public.find_banned_word('Pane, stronzo e fuck') = 'stronzo', 'first match in text order');
select t.ok(public.find_banned_word('fuck-it') = 'fuck', 'punctuation separates words');
select t.ok(public.find_banned_word(null) is null and public.find_banned_word('') is null, 'null / empty are clean');
select t.ok(public.find_banned_word('qué mierda') = 'mierda', 'Spanish: mierda');
select t.ok(public.find_banned_word('Gilipollas!') = 'gilipollas', 'Spanish: gilipollas');
select t.ok(public.find_banned_word('cabrón') = 'cabron', 'Spanish, accent removed: cabrón');
select t.ok(public.find_banned_word('putain de recette') = 'putain', 'French: putain');
select t.ok(public.find_banned_word('enculé') = 'encule', 'French, accent removed: enculé');
-- Cooking words that must never match (any of the four languages).
select t.ok(public.find_banned_word(
  'pollo con cono gelato, concha, bite-sized, coger la sartén, chatte, hostia, bordel, polla, cul de poule, chocolate negro, pain bâtard'
) is null, 'cooking words are not banned (es/fr/it/en)');
select t.ok(public.find_banned_word('Quel enfoiré') = 'enfoire', 'French: enfoiré');
select t.ok(public.find_banned_word('quelle conne') = 'conne', 'French: conne');
select t.ok(public.find_banned_word('pinche maricón') = 'maricon', 'Spanish: maricón');
select t.ok(public.find_banned_word(
  'Dulce de mamón, un puñado de panchitos, la cena di Giovanni Verga, cabrito asado, la torta di zia Marica, salade pour le pique-nique'
) is null, 'food and names allowed: mamón, panchitos, Verga, Marica, pique-nique');
select t.ok(public.find_banned_word('Finocchio gratinato') is null, 'food word allowed: finocchio');
select t.ok(public.find_banned_word('Fave e pecorino') is null, 'food word allowed: fave');
select t.ok(public.find_banned_word('Fichi secchi, fico, fica') is null, 'food words allowed: fichi/fico/fica');
select t.ok(public.find_banned_word('Passera di mare, piselli, patate, salsiccia') is null,
            'food words allowed: passera, piselli, patate, salsiccia');
select t.ok(public.find_banned_word('Spotted dick e faggots and peas, cock-a-leekie') is null,
            'English food names allowed: spotted dick, faggots, cock-a-leekie');
select t.ok(public.find_banned_word('Retard the dough overnight; il culo del pane') is null,
            'kitchen words allowed: retard (dough), culo del pane');
select t.ok(public.find_banned_word('Spaghetti alla puttanesca') is null,
            'substring not blocked (IT): puttanesca contains "puttane"');
select t.ok(public.find_banned_word('Le nozze di Figaro') is null,
            'substring not blocked (IT): Figaro contains "figa"');
select t.ok(public.find_banned_word('Scunthorpe sausage roll') is null,
            'substring not blocked (EN): Scunthorpe contains "cunt"');
select t.ok(public.find_banned_word('Shiitake and pissaladière') is null,
            'substring not blocked (EN/FR): pissaladière contains "piss"');

-- Recipes
select t.banned($$insert into public.recipes (title) values ('Torta di merda')$$, 'merda',
                'banned word blocks a new recipe title');
select t.banned($$insert into public.recipes (title) values ('C4ZZO di nonna')$$, 'cazzo',
                'leetspeak title blocked');
select t.banned($$update public.recipes set title = 'Carbonara del Cazzò'
                   where id = '10000000-0000-0000-0000-000000000001'$$, 'cazzo',
                'banned word blocks a title change');
select t.ok((select title = 'Carbonara' from public.recipes
              where id = '10000000-0000-0000-0000-000000000001'), 'title unchanged after refused update');
select t.banned($$update public.recipes set description = 'Fucking good'
                   where id = '10000000-0000-0000-0000-000000000001'$$, 'fucking',
                'banned word blocks description');
select t.banned($$insert into public.recipes (title, fork_note) values ('Pasta', 'less shit salt')$$, 'shit',
                'banned word blocks fork note');
insert into public.recipes (id, title, status) values
  ('10000000-0000-0000-0000-000000000005', 'Finocchio gratinato', 'published'),
  ('10000000-0000-0000-0000-000000000006', 'Fave e pecorino', 'draft'),
  ('10000000-0000-0000-0000-000000000007', 'Fichi secchi', 'draft'),
  ('10000000-0000-0000-0000-000000000008', 'Spaghetti alla puttanesca', 'draft');
select t.ok((select count(*) = 4 from public.recipes where id in (
               '10000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000006',
               '10000000-0000-0000-0000-000000000007', '10000000-0000-0000-0000-000000000008')),
            'food titles saved (finocchio, fave, fichi, puttanesca)');

-- Ingredients and steps via save_recipe_content: all-or-nothing
select t.banned($$select public.save_recipe_content('10000000-0000-0000-0000-000000000001',
                   '[{"line":"320 g spaghetti"},{"line":"un po'' di stronzate"}]',
                   '[{"body":"Boil the pasta"}]')$$, 'stronzate',
                'banned word in an ingredient line refused by save_recipe_content');
select t.ok((select array_agg(line order by position) = array['320 g spaghetti','150 g guanciale','pepe nero q.b.']
               from public.recipe_ingredients where recipe_id = '10000000-0000-0000-0000-000000000001'),
            'refused save leaves old ingredients intact');
select t.ok((select array_agg(body order by position) = array['Boil the pasta', E'Crisp the guanciale\nthen mix']
               from public.recipe_steps where recipe_id = '10000000-0000-0000-0000-000000000001'),
            'refused save leaves old steps intact');
select t.banned($$select public.save_recipe_content('10000000-0000-0000-0000-000000000001',
                   '[{"line":"320 g spaghetti"}]',
                   '[{"body":"Mix, porcodio, and serve"}]')$$, 'porcodio',
                'banned word in a step refused by save_recipe_content');
select t.ok((select count(*) = 3 from public.recipe_ingredients
              where recipe_id = '10000000-0000-0000-0000-000000000001'),
            'refused step leaves ingredients intact too');
select t.banned($$insert into public.recipe_steps (recipe_id, position, body)
                   values ('10000000-0000-0000-0000-000000000001', 9, 'Serve, bitches')$$, 'bitches',
                'banned word blocks a step insert');
select t.banned($$update public.recipe_ingredients set line = 'minchia di sale'
                   where recipe_id = '10000000-0000-0000-0000-000000000001' and position = 2$$, 'minchia',
                'banned word blocks an ingredient update');
select public.save_recipe_content('10000000-0000-0000-0000-000000000005',
  '[{"line":"2 finocchi"},{"line":"fave fresche"},{"line":"4 fichi secchi"}]',
  '[{"body":"Gratinare il finocchio"}]');
select t.ok((select count(*) = 3 from public.recipe_ingredients
              where recipe_id = '10000000-0000-0000-0000-000000000005'), 'food ingredient lines saved');

-- Comments and profiles
select t.banned($$insert into public.comments (recipe_id, body)
                   values ('10000000-0000-0000-0000-000000000004', 'Che schifo, stronzata')$$, 'stronzata',
                'banned word blocks a comment');
insert into public.comments (recipe_id, body)
values ('10000000-0000-0000-0000-000000000004', 'Buona anche con i fichi secchi!');
select t.ok((select count(*) = 1 from public.comments
              where recipe_id = '10000000-0000-0000-0000-000000000004'), 'clean comment saved');
select t.banned($$update public.comments set body = 'cunt'
                   where recipe_id = '10000000-0000-0000-0000-000000000004'$$, 'cunt',
                'banned word blocks a comment edit');
select t.banned($$update public.profiles set display_name = 'Stronzo'
                   where id = '00000000-0000-0000-0000-00000000000a'$$, 'stronzo',
                'banned word blocks a display name');
select t.banned($$update public.profiles set bio = 'I cook, motherfucker'
                   where id = '00000000-0000-0000-0000-00000000000a'$$, 'motherfucker',
                'banned word blocks a bio');
update public.profiles set bio = 'Amo il finocchio e le fave'
 where id = '00000000-0000-0000-0000-00000000000a';
select t.ok((select display_name = 'Alice' and bio = 'Amo il finocchio e le fave' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000a'), 'clean bio saved, name unchanged');

-- Older content (written before the filter) can still be edited elsewhere:
-- on update only the columns that change are checked.
reset role;
alter table public.recipes disable trigger recipes_word_filter;
insert into public.recipes (id, author_id, title)
values ('10000000-0000-0000-0000-000000000009', '00000000-0000-0000-0000-00000000000a', 'Vecchia merda');
alter table public.recipes enable trigger recipes_word_filter;
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');
update public.recipes set servings = 2 where id = '10000000-0000-0000-0000-000000000009';
select t.ok((select servings = 2 from public.recipes where id = '10000000-0000-0000-0000-000000000009'),
            'unchanged legacy title does not block other edits');
select t.banned($$update public.recipes set title = 'Merda nuova'
                   where id = '10000000-0000-0000-0000-000000000009'$$, 'merda',
                'changing the legacy title is checked');
delete from public.recipes where id = '10000000-0000-0000-0000-000000000009';

-- The word list is private
select t.fails($$select * from private.banned_words$$, 'authenticated cannot read the word list');
select t.fails($$insert into private.banned_words values ('pasta')$$, 'authenticated cannot change the word list');
-- (looked up by oid: resolving the name would itself need usage on the schema)
create temp table word_tbl as
  select c.oid from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'private' and c.relname = 'banned_words';
select t.ok((select not has_table_privilege('authenticated', oid, 'select')
                    and not has_table_privilege('anon', oid, 'select')
                    and not has_table_privilege('authenticated', oid, 'insert')
               from word_tbl)
            and not has_schema_privilege('authenticated', 'private', 'usage')
            and not has_schema_privilege('anon', 'private', 'usage'),
            'no API role has privileges on the word list');
select t.ok((select relrowsecurity from pg_class where oid = (select oid from word_tbl)),
            'word list has RLS enabled');
select t.ok((select count(*) = 0 from pg_policies where schemaname = 'private'), 'word list has no policies');
select t.fails($$select public.reject_banned_words()$$, 'trigger function not callable');

-- Bob forks the recipe with utensils: utensils copied --------------------------------
select t.login('00000000-0000-0000-0000-00000000000b');
create temp table fork3_id as select public.fork_recipe('10000000-0000-0000-0000-000000000004') as id;
select t.ok((select r.utensils = array['stove','pot','pan','baking_tin','mixer','blender']
               from public.recipes r join fork3_id f on f.id = r.id), 'fork copies utensils');
select t.ok((select r.icon = 'pizza' from public.recipes r join fork3_id f on f.id = r.id), 'fork copies icon');
select t.ok((select author_avatar_key = 'whisk' from public.recipe_cards
              where id = '10000000-0000-0000-0000-000000000004'), 'other members see the author avatar');

-- Feedback: members can send, nobody can read it through the API ------------------
insert into public.feedback (body) values ('Bella app, ma il timer è piccolo.');
select t.ok(true, 'member sends feedback');
select t.fails($$select * from public.feedback$$, 'members cannot read feedback');
select t.fails($$insert into public.feedback (body) values ('   ')$$, 'empty feedback refused');
select t.fails($$insert into public.feedback (body) values (repeat('a', 2001))$$, 'over-long feedback refused');
select t.fails($$insert into public.feedback (user_id, body)
                 values ('00000000-0000-0000-0000-00000000000a', 'pretending to be Alice')$$,
               'cannot send feedback as someone else');
select t.fails($$update public.feedback set body = 'x'$$, 'cannot edit feedback');
select t.fails($$delete from public.feedback$$, 'cannot delete feedback');
reset role;
select t.ok((select count(*) = 1 and bool_and(user_id = '00000000-0000-0000-0000-00000000000b')
               from public.feedback), 'feedback stored once, under the sender');
set role authenticated;

-- Following ----------------------------------------------------------------------
-- Bob (logged in above) follows Alice; Carol (c) follows nobody.
select t.login('00000000-0000-0000-0000-00000000000b');
select t.ok((select count(*) = 0 from public.following_recipes()), 'following nobody: no recipes');
select t.ok((select count(*) = (select count(*) - 1 from public.profiles) and bool_and(not following)
               and bool_and(id <> '00000000-0000-0000-0000-00000000000b') from public.list_people()),
            'list_people: everyone but me, nobody followed yet');
insert into public.follows (followee_id) values ('00000000-0000-0000-0000-00000000000a');
select t.ok((select follower_id = '00000000-0000-0000-0000-00000000000b' from public.follows),
            'follow: follower is me by default');
select t.fails($$insert into public.follows (followee_id) values ('00000000-0000-0000-0000-00000000000a')$$,
               'cannot follow twice');
insert into public.follows (follower_id, followee_id)
values ('00000000-0000-0000-0000-00000000000b', '00000000-0000-0000-0000-00000000000a')
on conflict do nothing;
select t.ok((select count(*) = 1 from public.follows), 'follow again (as the app does) changes nothing');
select t.fails($$insert into public.follows (followee_id) values ('00000000-0000-0000-0000-00000000000b')$$,
               'cannot follow yourself');
select t.fails($$insert into public.follows (follower_id, followee_id)
                 values ('00000000-0000-0000-0000-00000000000c', '00000000-0000-0000-0000-00000000000a')$$,
               'cannot follow on behalf of someone else');
select t.ok((select count(*) > 0
               and count(*) = (select count(*) from public.recipes
                                where author_id = '00000000-0000-0000-0000-00000000000a' and status = 'published')
               and bool_and(author_id = '00000000-0000-0000-0000-00000000000a' and status = 'published')
               from public.following_recipes()),
            'following_recipes: all published recipes of the people I follow, nothing else');
select t.ok((select bool_and(kind = 'sweet') from public.following_recipes('sweet')),
            'following_recipes: kind filter');
select t.ok((select following from public.list_people() where id = '00000000-0000-0000-0000-00000000000a')
             and (select not following from public.list_people() where id = '00000000-0000-0000-0000-00000000000c'),
            'list_people: shows whom I follow');
select t.ok((select recipe_count = (select count(*) from public.recipes
                                     where author_id = '00000000-0000-0000-0000-00000000000a' and status = 'published')
               from public.list_people() where id = '00000000-0000-0000-0000-00000000000a'),
            'list_people: counts published recipes only');

select t.login('00000000-0000-0000-0000-00000000000c');
select t.ok((select count(*) = 0 from public.follows), 'cannot see who others follow');
select t.ok((select count(*) = 0 from public.following_recipes()), 'follows of others do not fill my recipes');
select t.affects_none($$delete from public.follows$$, 'cannot remove follows of others');
select t.fails($$update public.follows set followee_id = '00000000-0000-0000-0000-00000000000c'$$,
               'follows cannot be edited');

select t.login('00000000-0000-0000-0000-00000000000a');
select t.ok((select count(*) = 0 from public.follows), 'alice cannot see that bob follows her');

select t.login('00000000-0000-0000-0000-00000000000b');
delete from public.follows where followee_id = '00000000-0000-0000-0000-00000000000a';
select t.ok((select count(*) = 0 from public.following_recipes()), 'unfollow: recipes gone from my list');
insert into public.follows (followee_id) values ('00000000-0000-0000-0000-00000000000c');
reset role;
select t.ok((select count(*) = 1 from public.follows), 'follow stored once');
set role authenticated;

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
select t.fails($$select public.find_banned_word('cazzo')$$, 'anon cannot call find_banned_word');
select t.fails($$select * from private.banned_words$$, 'anon cannot read the word list');
select t.fails($$insert into public.feedback (body) values ('hi')$$, 'anon cannot send feedback');
select t.fails($$select * from public.follows$$, 'anon cannot read follows');
select t.fails($$select public.following_recipes()$$, 'anon cannot call following_recipes');
select t.fails($$select public.list_people()$$, 'anon cannot call list_people');

reset role;
\echo ALL RLS TESTS PASSED
