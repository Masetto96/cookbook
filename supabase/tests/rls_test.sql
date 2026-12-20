-- RLS behaviour tests. Run after local_stub.sql + migrations (see run_local_tests.sh).
\set ON_ERROR_STOP on

create schema t;
grant usage on schema t to anon, authenticated, supabase_auth_admin;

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

-- Runs a statement that must be refused by a daily limit, for this table.
create function t.limited(stmt text, detail text, msg text) returns void language plpgsql as $$
declare st text; m text; d text;
begin
  begin
    execute stmt;
  exception when others then
    get stacked diagnostics st = returned_sqlstate, m = message_text, d = pg_exception_detail;
    if st = 'P0001' and m = 'daily_limit' and d = detail then
      raise notice 'ok - % (daily_limit: %)', msg, d;
      return;
    end if;
    raise exception 'FAIL: % (got % / % / %)', msg, st, m, d;
  end;
  raise exception 'FAIL: expected daily_limit: %', msg;
end $$;

-- Runs a statement that must raise exactly this error message (bad_token, bad_request).
create function t.raises(stmt text, message text, msg text) returns void language plpgsql as $$
declare st text; m text;
begin
  begin
    execute stmt;
  exception when others then
    get stacked diagnostics st = returned_sqlstate, m = message_text;
    if st = 'P0001' and m = message then
      raise notice 'ok - % (%)', msg, m;
      return;
    end if;
    raise exception 'FAIL: % (got % / %)', msg, st, m;
  end;
  raise exception 'FAIL: expected %: %', message, msg;
end $$;

grant execute on all functions in schema t to anon, authenticated, supabase_auth_admin;

create function t.login(uid uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated')::text, false);
$$;
grant execute on function t.login(uuid) to anon, authenticated;

-- Users (as admin, like accepting an invite) -----------------------------------
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000a', 'alice@example.com', '{"display_name":"Alice"}'),
  ('00000000-0000-0000-0000-00000000000b', 'bob@example.com', '{"display_name":"Roberto 100%"}'),
  ('00000000-0000-0000-0000-00000000000c', 'alice@other.org', '{}');
-- Confirmed, so the people lists show them.
update auth.users set email_confirmed_at = now()
 where id in ('00000000-0000-0000-0000-00000000000a', '00000000-0000-0000-0000-00000000000b',
              '00000000-0000-0000-0000-00000000000c');

select t.ok((select count(*) = 3 from public.profiles), 'profiles created by trigger');
select t.ok((select username ~ '^cook_[a-z0-9]{6}$' and display_name = 'Alice' and name_chosen
               from public.profiles where id = '00000000-0000-0000-0000-00000000000a'),
            'random username; a sign-up name counts as chosen');
select t.ok((select display_name = 'Cook' and not name_chosen and username not like '%alice%'
               from public.profiles where id = '00000000-0000-0000-0000-00000000000c'),
            'no name given: placeholder, asked later, nothing from the email');

-- Alice creates two recipes ------------------------------------------------------
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');

insert into public.recipes (id, title)
values ('10000000-0000-0000-0000-000000000001', 'Carbonara');
insert into public.recipes (id, title)
values ('10000000-0000-0000-0000-000000000002', 'Ragù');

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
select t.ok((select count(*) = 3 from public.recipe_ingredients
              where recipe_id = '10000000-0000-0000-0000-000000000001'), 'ingredients saved');

select t.fails($$insert into public.recipes (title, author_id)
                 values ('spoof', '00000000-0000-0000-0000-00000000000b')$$,
               'cannot create recipe as someone else');

-- Bob ---------------------------------------------------------------------------
select t.login('00000000-0000-0000-0000-00000000000b');

select t.ok((select count(*) = 2 from public.recipes), 'bob sees every recipe as soon as it is saved');
select t.ok((select count(*) = 4 from public.recipe_ingredients), 'bob sees every recipe ingredients');

select t.affects_none($$update public.recipes set title = 'hacked'$$, 'bob cannot edit alice recipe');
select t.affects_none($$delete from public.recipes$$, 'bob cannot delete alice recipe');
select t.affects_none($$delete from public.recipe_ingredients$$, 'bob cannot delete alice ingredients');
select t.affects_none($$update public.recipe_ingredients set line = 'cream'$$, 'bob cannot edit alice ingredients');
select t.affects_none($$delete from public.recipe_steps$$, 'bob cannot delete alice steps');
select t.affects_none($$update public.recipe_steps set body = 'hacked'$$, 'bob cannot edit alice steps');
select t.fails($$insert into public.recipe_steps (recipe_id, position, body)
                 values ('10000000-0000-0000-0000-000000000001', 9, 'Add cream')$$,
               'bob cannot add steps to alice recipe');
select t.fails($$insert into public.recipe_ingredients (recipe_id, position, line)
                 values ('10000000-0000-0000-0000-000000000001', 9, 'cream')$$,
               'bob cannot add ingredients to alice recipe');
select t.fails($$select public.save_recipe_content('10000000-0000-0000-0000-000000000001', '[]', '[]')$$,
               'bob cannot use save_recipe_content on alice recipe');
select t.fails($$select public.save_recipe_content('10000000-0000-0000-0000-000000000001',
                   '[{"line":"1 kg panna"}]', '[{"body":"Add cream"}]')$$,
               'bob cannot overwrite alice recipe content with new shapes');
select t.ok((select count(*) = 3 from public.recipe_ingredients
              where recipe_id = '10000000-0000-0000-0000-000000000001'), 'alice ingredients untouched');
select t.affects_none($$update public.profiles set display_name = 'x'
                        where id = '00000000-0000-0000-0000-00000000000a'$$,
               'bob cannot edit alice profile');

-- Search
select t.ok((select count(*) = 1 from public.search_recipes('guanc')), 'search by ingredient');
select t.ok((select count(*) = 1 from public.search_recipes('carbo')), 'search by title prefix');
select t.ok((select count(*) = 1 from public.search_recipes('ragù')), 'search finds others recipes');
select t.ok((select count(*) = 1 from public.search_recipes('PEPE NERO')), 'search by ingredient line, case-insensitive');
select t.ok((select count(*) = 1 from public.search_recipes('macinato')), 'search by ingredient of any recipe');
select t.ok((select count(*) = 2 from public.search_recipes(null)), 'empty search = all recipes');
select t.ok((select title = 'Ragù' from public.search_recipes(null) limit 1), 'empty search: newest first');
select t.ok((select count(*) = 2 from public.search_recipes('  ', null, 20, 0)), 'blank search = all recipes');

-- People search
select t.ok((select count(*) = 1 and bool_and(id = '00000000-0000-0000-0000-00000000000a')
               from public.search_people('ALI')), 'search_people by display name (case-insensitive)');
select t.ok((select display_name = 'Alice' and recipe_count = 2
               from public.search_people('ali') limit 1),
            'search_people: most recipes first, counts every recipe');
select t.ok((select recipe_count = 0 from public.search_people('coo')
              where id = '00000000-0000-0000-0000-00000000000c'), 'search_people: zero recipes counted as 0');
select t.ok((select count(*) = 1 and bool_and(id = '00000000-0000-0000-0000-00000000000b')
               from public.search_people('rob')), 'search_people by display name');
select t.ok((select count(*) = 1 and bool_and(display_name = 'Roberto 100%') from public.search_people('%')),
            'search_people: % is literal (only the name containing %)');
select t.ok((select count(*) = 0 from public.search_people('a_i')), 'search_people: _ is literal');
select t.ok((select count(*) = 0 from public.search_people('cook_')),
            'search_people: a query matching only a username finds nobody');
select t.ok((select count(*) = 1 from public.search_people('0%')), 'search_people: matches literal % in name');
select t.ok((select count(*) = 0 from public.search_people('1%0')), 'search_people: % is not a wildcard mid-string');
select t.ok((select count(*) = 0 from public.search_people('')), 'search_people: empty q returns nothing');
select t.ok((select count(*) = 0 from public.search_people('   ')), 'search_people: blank q returns nothing');
select t.ok((select count(*) = 0 from public.search_people(null)), 'search_people: null q returns nothing');

-- Comments / cooked it
insert into public.comments (recipe_id, body) values ('10000000-0000-0000-0000-000000000001', 'Buonissima!');
insert into public.cooked_it (recipe_id) values ('10000000-0000-0000-0000-000000000001');
select t.fails($$insert into public.comments (recipe_id, body, author_id)
                 values ('10000000-0000-0000-0000-000000000002', 'hi', '00000000-0000-0000-0000-00000000000c')$$,
               'cannot comment as someone else');
select t.fails($$insert into public.cooked_it (recipe_id, user_id)
                 values ('10000000-0000-0000-0000-000000000001', '00000000-0000-0000-0000-00000000000c')$$,
               'cannot mark cooked for someone else');

-- A third member, neither the comment's author nor the recipe's, cannot touch it
select t.login('00000000-0000-0000-0000-00000000000c');
select t.affects_none($$delete from public.comments$$,
                      'cannot delete a comment by someone else on someone else''s recipe');
select t.affects_none($$update public.comments set body = 'changed'$$,
                      'cannot edit a comment by someone else');
select t.login('00000000-0000-0000-0000-00000000000b');

-- Forks: the app saves a new recipe that names its original
select t.ok((select count(*) = 0 from pg_proc where proname = 'fork_recipe'), 'fork_recipe dropped');
select t.fails($$insert into public.recipes (title, parent_recipe_id)
                 values ('orphan', '10000000-0000-0000-0000-0000000000ff')$$,
               'cannot fork a recipe that does not exist');
insert into public.recipes (id, title, parent_recipe_id, fork_note)
values ('10000000-0000-0000-0000-00000000000b', 'Spaghetti di Bob',
        '10000000-0000-0000-0000-000000000001', 'with cream');
select t.ok((select author_id = '00000000-0000-0000-0000-00000000000b'
                    and parent_recipe_id = '10000000-0000-0000-0000-000000000001'
               from public.recipes where id = '10000000-0000-0000-0000-00000000000b'),
            'fork is bob recipe linked to the original');
select t.ok((select count(*) = 1 from public.search_people('rob') where recipe_count = 1),
            'search_people: bob fork counted');

-- Favorites
insert into public.favorites (recipe_id) values ('10000000-0000-0000-0000-000000000001');
insert into public.favorites (recipe_id) values ('10000000-0000-0000-0000-000000000002');
select t.fails($$insert into public.favorites (recipe_id) values ('10000000-0000-0000-0000-0000000000ff')$$,
               'cannot favorite a recipe that does not exist');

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

select t.ok((select comment_count = 1 and cooked_count = 1 and fork_count = 1
               from public.recipe_cards where id = '10000000-0000-0000-0000-000000000001'),
            'counts: comments, cooked, forks');
select t.ok((select count(*) = 0 from public.favorites), 'favorites are private');
select t.ok((select count(*) = 0 from information_schema.columns where table_schema = 'public'
              and table_name in ('recipes', 'recipe_cards') and column_name in ('status', 'published_at')),
            'no drafts: status and published_at dropped from recipes and recipe_cards');
select t.ok((select count(*) = 0 from pg_tables where schemaname = 'public'
              and tablename in ('collections', 'collection_items')), 'collections dropped');
select t.ok((select count(*) = 0 from information_schema.columns where table_schema = 'public'
              and table_name = 'recipe_cards'
              and column_name in ('language','prep_minutes','cook_minutes')),
            'recipe_cards has no dropped columns');
select t.ok((select count(*) = 0 from storage.objects), 'members cannot read photos');
select t.affects_none($$delete from storage.objects$$, 'cannot delete others photos');
select t.ok((select count(*) = 0 from pg_policies where schemaname = 'storage' and tablename = 'objects'
              and policyname like 'photos:%'), 'photo storage policies dropped');

-- Categories (kind)
select t.ok((select kind = 'savoury' from public.recipes
              where id = '10000000-0000-0000-0000-000000000001'), 'kind defaults to savoury');
insert into public.recipes (id, title, kind)
values ('10000000-0000-0000-0000-000000000003', 'Tiramisù', 'sweet');
select t.fails($$insert into public.recipes (title, kind) values ('odd', 'spicy')$$,
               'invalid kind rejected by check constraint');
select t.fails($$update public.recipes set kind = 'Sweet'
                  where id = '10000000-0000-0000-0000-000000000001'$$,
               'kind is case-sensitive: Sweet rejected');
select t.ok((select count(*) = 4 from public.search_recipes(null)), 'search without kind returns both');
select t.ok((select count(*) = 4 from public.search_recipes(null, null)), 'kind null = both');
select t.ok((select count(*) = 1 and bool_and(title = 'Tiramisù')
               from public.search_recipes(null, 'sweet')), 'search filters by kind sweet');
select t.ok((select count(*) = 3 and bool_and(kind = 'savoury')
               from public.search_recipes(null, 'savoury')), 'search filters by kind savoury');
select t.ok((select count(*) = 0 from public.search_recipes('carbo', 'sweet')), 'kind filter combines with q');
select t.ok((select count(*) = 1 from public.search_recipes(q => 'tira', kind => 'sweet', page_size => 5, page => 0)),
            'search_recipes named params');
select t.ok((select kind = 'sweet' from public.recipe_cards
              where id = '10000000-0000-0000-0000-000000000003'), 'recipe_cards exposes kind');

delete from public.comments where recipe_id = '10000000-0000-0000-0000-000000000001';
select t.ok((select count(*) = 0 from public.comments), 'author can remove comments on own recipe');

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
select t.ok((select display_name = 'Cook' and not name_chosen from public.profiles
              where id = '00000000-0000-0000-0000-00000000000d'),
            'banned sign-up display name falls back to "Cook", not chosen');
select t.ok((select display_name = 'Cook' and username <> 'merda' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000e'),
            'no name given: "Cook", nothing from the e-mail');

-- A sign-up name of only spaces counts as no name.
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-00000000000f', 'spaces@example.com', '{"display_name":"   "}');
select t.ok((select display_name = 'Cook' and not name_chosen from public.profiles
              where id = '00000000-0000-0000-0000-00000000000f'),
            'a sign-up name of only spaces counts as no name');

set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');

select t.fails($$update public.profiles set display_name = '   '
                  where id = '00000000-0000-0000-0000-00000000000a'$$, 'a name of only spaces is refused');
select t.fails($$update public.profiles set display_name = 'Al' || repeat(' ', 100)
                  where id = '00000000-0000-0000-0000-00000000000a'$$, 'a name padded past 60 characters is refused');

-- The later drawings (migration 20261211000013) can be picked like the first five.
update public.profiles set avatar_key = 'rolling_pin'
 where id = '00000000-0000-0000-0000-00000000000a';
update public.profiles set avatar_key = 'olives'
 where id = '00000000-0000-0000-0000-00000000000a';
select t.ok((select avatar_key = 'olives' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000a'), 'user picks one of the later drawings');
select t.ok((select pg_get_constraintdef(oid) ~ all (array['spoon','whisk','moka','lemon','garlic','tomato',
               'chili','mushroom','cheese','rolling_pin','broccoli','carrot','olives','apple'])
               from pg_constraint where conname = 'profiles_avatar_key_check'),
            'the fourteen drawings are allowed');

-- The apple and the six later inks (migration 20261214000019).
update public.profiles set avatar_key = 'apple', avatar_color = 'lavender'
 where id = '00000000-0000-0000-0000-00000000000a';
select t.ok((select avatar_key = 'apple' and avatar_color = 'lavender' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000a'), 'the apple and a later ink can be picked');
select t.ok((select pg_get_constraintdef(oid) ~ all (array['ink','tomato','basil','saffron','plum','olive',
               'berry','paprika','cocoa','sea','blueberry','lavender'])
               from pg_constraint where conname = 'profiles_avatar_color_check'),
            'the twelve inks are allowed for avatars');
select t.fails($$update public.profiles set avatar_color = 'neon'
                  where id = '00000000-0000-0000-0000-00000000000a'$$, 'an unknown ink is refused');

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
insert into public.recipes (id, title, utensils)
values ('10000000-0000-0000-0000-000000000004', 'Pizza',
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
select t.fails($$insert into public.recipes (title, icon) values ('x', 'sushi')$$, 'unknown icon rejected');
select t.fails($$insert into public.recipes (title, icon) values ('x', 'Pizza')$$, 'icon keys are case-sensitive');
select t.fails($$insert into public.recipes (title, icon) values ('x', '')$$, 'empty icon rejected');
select t.fails($$update public.recipes set icon = 'spoon'
                  where id = '10000000-0000-0000-0000-000000000004'$$, 'unknown icon rejected on update');
-- In two batches of nine: the daily limit (migration 20261220000002) is 20
-- recipes, and alice already has a few.
insert into public.recipes (title, icon)
select 'Icon test ' || k, k
  from unnest(array['pot','pasta','soup','bread','pizza','fish','meat',
                    'salad','cake']) k;
select t.ok((select count(distinct icon) = 9 from public.recipes where title like 'Icon test %'),
            'the first nine icon keys accepted');
delete from public.recipes where title like 'Icon test %';
insert into public.recipes (title, icon)
select 'Icon test ' || k, k
  from unnest(array['biscuits','tart','jar',
                    'rice','legumes','ovendish','greens','burger','saucepan']) k;
select t.ok((select count(distinct icon) = 9 from public.recipes where title like 'Icon test %'),
            'the other nine icon keys accepted (all 18 across both batches)');
delete from public.recipes where title like 'Icon test %';
select t.ok((select icon = 'pizza' from public.recipe_cards
              where id = '10000000-0000-0000-0000-000000000004'), 'recipe_cards exposes icon');

-- Icon colours ---------------------------------------------------------------------------
select t.ok((select icon_color is null from public.recipes
              where id = '10000000-0000-0000-0000-000000000001'), 'icon_color defaults to null (ink)');
update public.recipes set icon_color = 'basil' where id = '10000000-0000-0000-0000-000000000004';
select t.ok((select icon_color = 'basil' from public.recipes
              where id = '10000000-0000-0000-0000-000000000004'), 'valid icon_color saved');
select t.ok((select icon_color = 'basil' from public.recipe_cards
              where id = '10000000-0000-0000-0000-000000000004'), 'recipe_cards exposes icon_color');
insert into public.recipes (id, title, kind, icon_color) values
  ('10000000-0000-0000-0000-00000000000a', 'Crostata', 'sweet', 'plum');
select t.ok((select icon_color = 'plum' from public.recipes
              where id = '10000000-0000-0000-0000-00000000000a'), 'icon_color set on insert');
update public.recipes set icon_color = null where id = '10000000-0000-0000-0000-00000000000a';
select t.ok((select icon_color is null from public.recipes
              where id = '10000000-0000-0000-0000-00000000000a'), 'icon_color can be set back to null');
delete from public.recipes where id = '10000000-0000-0000-0000-00000000000a';
select t.fails($$insert into public.recipes (title, icon_color) values ('x', 'blue')$$, 'unknown icon_color rejected');
select t.fails($$insert into public.recipes (title, icon_color) values ('x', 'Tomato')$$, 'icon_color keys are case-sensitive');
select t.fails($$insert into public.recipes (title, icon_color) values ('x', '')$$, 'empty icon_color rejected');
insert into public.recipes (title, icon_color)
select 'Ink test ' || k, k
  from unnest(array['ink','tomato','basil','saffron','plum','olive',
                    'berry','paprika','cocoa','sea','blueberry','lavender']) k;
select t.ok((select count(distinct icon_color) = 12 from public.recipes where title like 'Ink test %'),
            'all 12 inks accepted');
delete from public.recipes where title like 'Ink test %';
select t.ok((select icon = 'pizza' from public.search_recipes('pizza')), 'search_recipes returns icon');

-- Total time ---------------------------------------------------------------------------
select t.ok((select total_minutes is null from public.recipes
              where id = '10000000-0000-0000-0000-000000000001'), 'total_minutes defaults to null');
update public.recipes set total_minutes = 90 where id = '10000000-0000-0000-0000-000000000004';
select t.ok((select total_minutes = 90 from public.recipe_cards
              where id = '10000000-0000-0000-0000-000000000004'), 'recipe_cards exposes total_minutes');
select t.ok((select total_minutes = 90 from public.search_recipes('pizza')), 'search_recipes returns total_minutes');
update public.recipes set total_minutes = 10080 where id = '10000000-0000-0000-0000-000000000004';
select t.ok((select total_minutes = 10080 from public.recipes
              where id = '10000000-0000-0000-0000-000000000004'), 'a week is accepted');
update public.recipes set total_minutes = null where id = '10000000-0000-0000-0000-000000000004';
select t.fails($$insert into public.recipes (title, total_minutes) values ('x', 0)$$, 'zero minutes rejected');
select t.fails($$insert into public.recipes (title, total_minutes) values ('x', -5)$$, 'negative minutes rejected');
select t.fails($$insert into public.recipes (title, total_minutes) values ('x', 10081)$$, 'more than a week rejected');
select t.ok((select count(*) = 0 from information_schema.columns where table_schema = 'public'
              and table_name in ('recipes', 'recipe_cards') and column_name = 'cover_photo_path'),
            'cover_photo_path dropped from recipes and recipe_cards');

-- Word filter (as alice, an ordinary member) -------------------------------------------
select t.fails($$select public.find_banned_word('cazzo')$$, 'members cannot call find_banned_word');
-- Its matching rules, checked directly as admin (members only meet it through the triggers).
reset role;
select t.ok(public.find_banned_word('che cazzo dici') = 'cazzo', 'find_banned_word finds a word');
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
set role authenticated;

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
insert into public.recipes (id, title) values
  ('10000000-0000-0000-0000-000000000005', 'Finocchio gratinato'),
  ('10000000-0000-0000-0000-000000000006', 'Fave e pecorino'),
  ('10000000-0000-0000-0000-000000000007', 'Fichi secchi'),
  ('10000000-0000-0000-0000-000000000008', 'Spaghetti alla puttanesca');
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
select t.ok((select count(*) = 0 from pg_policies where schemaname = 'private' and tablename = 'banned_words'), 'word list has no policies');
select t.ok((select bool_and(roles = '{supabase_auth_admin}' and cmd = 'SELECT') and count(*) = 1
               from pg_policies where schemaname = 'private' and tablename = 'allowed_emails'),
            'the invite list has one policy: Auth reads it');
select t.fails($$select public.reject_banned_words()$$, 'trigger function not callable');
select t.ok((select count(*) = 1 from pg_policies
              where schemaname = 'public' and tablename = 'recipe_ingredients'
                and cmd in ('SELECT', 'ALL') and 'authenticated' = any(roles)),
            'ingredients: one read policy for members');
select t.ok((select count(*) = 1 from pg_policies
              where schemaname = 'public' and tablename = 'recipe_steps'
                and cmd in ('SELECT', 'ALL') and 'authenticated' = any(roles)),
            'steps: one read policy for members');
select t.ok((select count(*) = 0 from pg_proc p
              where p.pronamespace = 'public'::regnamespace and p.prosecdef
                and has_function_privilege('anon', p.oid, 'execute')
                -- The moderation page: the token is the key (tested below).
                and p.oid not in ('public.moderation_report(text)'::regprocedure,
                                  'public.moderate(text, text, text)'::regprocedure)),
            'anon cannot execute any security definer function in public but the moderation page''s');

-- Bob ---------------------------------------------------------------------------------
select t.login('00000000-0000-0000-0000-00000000000b');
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

-- Admin emails: nothing goes out until Resend is set up in Vault
select t.ok((select count(*) = 0 from net.sent), 'no email without the Resend settings');
insert into vault.decrypted_secrets values ('resend_api_key', 're_test'), ('notify_email', 'maker@example.com');
set role authenticated;
select t.fails($$select private.email_admin('x', 'y', null)$$, 'members cannot send admin emails');
insert into public.feedback (body) values ('Il timer ora va benissimo.');
reset role;
select t.ok((select count(*) = 1
                and bool_and(url = 'https://api.resend.com/emails'
                  and headers ->> 'Authorization' = 'Bearer re_test'
                  and body -> 'to' = '["maker@example.com"]'
                  and body ->> 'from' = 'Cookbook <onboarding@resend.dev>'
                  and body ->> 'reply_to' = 'bob@example.com'
                  and body ->> 'subject' = 'Cookbook feedback from Roberto 100%'
                  and body ->> 'text' = E'Feedback from Roberto 100% (@' || (select username from public.profiles where id = '00000000-0000-0000-0000-00000000000b') || E', bob@example.com):\n\nIl timer ora va benissimo.')
               from net.sent), 'feedback is emailed to the maker, replying to the sender');
-- A failing send still stores the feedback
alter function net.http_post(text, jsonb, jsonb, jsonb, integer) rename to http_post_ok;
create function net.http_post(url text, body jsonb default '{}', params jsonb default '{}',
  headers jsonb default '{}', timeout_milliseconds integer default 5000)
returns bigint language plpgsql as $$ begin raise exception 'network down'; end $$;
set role authenticated;
insert into public.feedback (body) values ('Terzo messaggio.');
reset role;
drop function net.http_post(text, jsonb, jsonb, jsonb, integer);
alter function net.http_post_ok(text, jsonb, jsonb, jsonb, integer) rename to http_post;
select t.ok((select count(*) = 3 from public.feedback), 'feedback is stored even when the email fails');
delete from net.sent;
set role authenticated;

-- Following ----------------------------------------------------------------------
-- Bob (logged in above) follows Alice; Carol (c) follows nobody.
select t.login('00000000-0000-0000-0000-00000000000b');
select t.ok((select count(*) = 0 from public.following_recipes()), 'following nobody: no recipes');
select t.ok((select count(*) = (select count(*) - 1 from public.profiles where email_confirmed) and bool_and(not following)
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
                                where author_id = '00000000-0000-0000-0000-00000000000a')
               and bool_and(author_id = '00000000-0000-0000-0000-00000000000a')
               from public.following_recipes()),
            'following_recipes: all recipes of the people I follow, nothing else');
select t.ok((select bool_and(kind = 'sweet') from public.following_recipes('sweet')),
            'following_recipes: kind filter');
select t.ok((select following from public.list_people() where id = '00000000-0000-0000-0000-00000000000a')
             and (select not following from public.list_people() where id = '00000000-0000-0000-0000-00000000000c'),
            'list_people: shows whom I follow');
select t.ok((select recipe_count = (select count(*) from public.recipes
                                     where author_id = '00000000-0000-0000-0000-00000000000a')
               from public.list_people() where id = '00000000-0000-0000-0000-00000000000a'),
            'list_people: counts the person recipes');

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

-- Source links: credited, and locked on variations -------------------------------
select t.login('00000000-0000-0000-0000-00000000000a');
insert into public.recipes (id, title, source_url) values ('10000000-0000-0000-0000-0000000000a1', 'Pasta e ceci', 'https://www.giallozafferano.it/ricetta/pasta-e-ceci');
select t.ok((select source_url = 'https://www.giallozafferano.it/ricetta/pasta-e-ceci' from public.recipe_cards where id = '10000000-0000-0000-0000-0000000000a1'),
            'a recipe keeps its source link, shown on cards');
select t.fails($$update public.recipes set source_url = 'ftp://x.it/' where id = '10000000-0000-0000-0000-0000000000a1'$$,
               'source link must be http or https');
select t.fails($$update public.recipes set source_url = 'https://' || repeat('a', 2000) where id = '10000000-0000-0000-0000-0000000000a1'$$,
               'over-long source link refused');

select t.login('00000000-0000-0000-0000-00000000000b');
insert into public.recipes (id, title, parent_recipe_id, source_url) values ('10000000-0000-0000-0000-0000000000b1', 'Pasta e ceci di Bob', '10000000-0000-0000-0000-0000000000a1', null);
select t.ok((select source_url = 'https://www.giallozafferano.it/ricetta/pasta-e-ceci' from public.recipes where id = '10000000-0000-0000-0000-0000000000b1'),
            'a variation inherits the source even when the app sends none');
insert into public.recipes (id, title, parent_recipe_id, source_url)
values ('10000000-0000-0000-0000-0000000000b2', 'Pasta e ceci bis', '10000000-0000-0000-0000-0000000000a1', 'https://evil.example/');
select t.ok((select source_url = 'https://www.giallozafferano.it/ricetta/pasta-e-ceci' from public.recipes where id = '10000000-0000-0000-0000-0000000000b2'),
            'a variation cannot credit another source');
update public.recipes set source_url = null where id = '10000000-0000-0000-0000-0000000000b1';
select t.ok((select source_url = 'https://www.giallozafferano.it/ricetta/pasta-e-ceci' from public.recipes where id = '10000000-0000-0000-0000-0000000000b1'),
            'a variation cannot drop the credit');
update public.recipes set source_url = 'https://evil.example/' where id = '10000000-0000-0000-0000-0000000000b1';
select t.ok((select source_url = 'https://www.giallozafferano.it/ricetta/pasta-e-ceci' from public.recipes where id = '10000000-0000-0000-0000-0000000000b1'),
            'a variation cannot change the credit');
update public.recipes set parent_recipe_id = null where id = '10000000-0000-0000-0000-0000000000b1';
update public.recipes set source_url = null where id = '10000000-0000-0000-0000-0000000000b1';
select t.ok((select parent_recipe_id = '10000000-0000-0000-0000-0000000000a1' and source_url = 'https://www.giallozafferano.it/ricetta/pasta-e-ceci' from public.recipes where id = '10000000-0000-0000-0000-0000000000b1'),
            'a variation cannot be unlinked from its original to drop the credit');
insert into public.recipes (id, title, parent_recipe_id, source_url)
values ('10000000-0000-0000-0000-0000000000b3', 'Ragù di Bob', '10000000-0000-0000-0000-000000000002', 'https://x.it/');
select t.ok((select source_url is null from public.recipes where id = '10000000-0000-0000-0000-0000000000b3'),
            'a variation of an uncredited recipe gets no source');

-- Reports: members report others' recipes; nobody reads them through the API
insert into public.recipe_reports (recipe_id, reason) values ('10000000-0000-0000-0000-0000000000a1', 'Copiata parola per parola da un blog');
select t.ok(true, 'member reports a recipe');
select t.fails($$insert into public.recipe_reports (recipe_id) values ('10000000-0000-0000-0000-0000000000a1')$$,
               'cannot report the same recipe twice');
select t.fails($$insert into public.recipe_reports (recipe_id) values ('10000000-0000-0000-0000-0000000000b1')$$,
               'cannot report my own recipe');
select t.fails($$insert into public.recipe_reports (recipe_id, reporter_id) values ('10000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000000a')$$,
               'cannot report as someone else');
select t.fails($$insert into public.recipe_reports (recipe_id) values ('10000000-0000-0000-0000-0000000000ff')$$,
               'cannot report a recipe that does not exist');
select t.fails($$insert into public.recipe_reports (recipe_id, reason)
                 values ('10000000-0000-0000-0000-000000000002', repeat('a', 501))$$,
               'over-long report reason refused');
select t.fails($$select * from public.recipe_reports$$, 'members cannot read reports');
select t.fails($$update public.recipe_reports set reason = 'x'$$, 'cannot edit reports');
select t.fails($$delete from public.recipe_reports$$, 'cannot delete reports');
reset role;
select t.ok((select count(*) = 1 and bool_and(reporter_id = '00000000-0000-0000-0000-00000000000b' and recipe_id = '10000000-0000-0000-0000-0000000000a1')
               from public.recipe_reports), 'report stored once, under the reporter');
select t.ok((select count(*) = 1
                and bool_and(body ->> 'subject' = 'Cookbook: recipe reported: Pasta e ceci'
                  and body ->> 'reply_to' = 'bob@example.com'
                  and body ->> 'text' = E'Roberto 100% (@' || (select username from public.profiles where id = '00000000-0000-0000-0000-00000000000b') || E', bob@example.com) reported a recipe by Alice (@' || (select username from public.profiles where id = '00000000-0000-0000-0000-00000000000a') || E', alice@example.com).\n'
                                     || E'Recipe id: 10000000-0000-0000-0000-0000000000a1\n\n'
                                     || E'Pasta e ceci\n\n'
                                     || E'Reason: other\nNote: Copiata parola per parola da un blog\n\n'
                                     || 'Moderation token (no app_url in Vault): '
                                     || (select token from public.reports
                                          where target_id = '10000000-0000-0000-0000-0000000000a1'))
               from net.sent), 'reports are emailed to the maker; without app_url, with the token');
set role authenticated;

select t.login('00000000-0000-0000-0000-00000000000a');
update public.recipes set source_url = null where id = '10000000-0000-0000-0000-0000000000a1';
select t.ok((select source_url is null from public.recipes where id = '10000000-0000-0000-0000-0000000000a1'),
            'the author can remove the source of a recipe that is not a variation');
delete from public.recipes where id = '10000000-0000-0000-0000-0000000000a1';
select t.ok((select source_url = 'https://www.giallozafferano.it/ricetta/pasta-e-ceci' and parent_recipe_id is null from public.recipes where id = '10000000-0000-0000-0000-0000000000b1'),
            'a variation keeps its credit when the original is deleted');
reset role;
select t.ok((select count(*) = 0 from public.recipe_reports), 'reports go with the recipe');
set role authenticated;

-- Invite list --------------------------------------------------------------------
reset role;
insert into private.allowed_emails (email, name) values
  (' Maria@Example.com ', ' Zia Maria '),
  ('nina@example.com', null);
select t.fails($$insert into private.allowed_emails (email) values ('maria@example.com')$$,
               'an address is on the invite list once, whatever its case');
select t.fails($$insert into private.allowed_emails (email) values ('not an email')$$,
               'only email addresses go on the invite list');
select t.fails($$insert into private.allowed_emails (email, name) values ('x@example.com', '  ')$$,
               'a blank name is refused');

set role supabase_auth_admin;
select t.ok(private.before_user_created('{"user":{"email":"maria@example.com"}}') = '{}',
            'the hook lets a listed address join');
select t.ok(private.before_user_created('{"user":{"email":"MARIA@example.COM"}}') = '{}',
            'the hook ignores case');
select t.ok(private.before_user_created('{"user":{"email":"eve@example.com"}}') -> 'error' ->> 'http_code' = '403',
            'the hook refuses an address that is not listed, with a 403');
select t.ok(private.before_user_created('{"user":{"email":"eve@example.com"}}') -> 'error' ->> 'message' <> '',
            'the refusal carries a message');
select t.ok(private.before_user_created('{"user":{"phone":"393331234567"}}') -> 'error' ->> 'http_code' = '403',
            'the hook refuses a sign-up without an email');
select t.fails($$select * from public.profiles$$, 'the hook role reads nothing but the list');
reset role;

insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000f1', 'maria@example.com'),
  ('00000000-0000-0000-0000-0000000000f2', 'nina@example.com');
select t.ok((select display_name = 'Zia Maria' and name_chosen from public.profiles where id = '00000000-0000-0000-0000-0000000000f1'),
            'a new member is called by their name on the invite list');
select t.ok((select display_name = 'Cook' and not name_chosen from public.profiles where id = '00000000-0000-0000-0000-0000000000f2'),
            'without a name on the list: "Cook", nothing from the email');
insert into private.allowed_emails (email, name) values ('ugo@example.com', 'Zio Ugo');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000f3', 'ugo@example.com', '{"display_name":"Ugo"}');
select t.ok((select display_name = 'Ugo' from public.profiles where id = '00000000-0000-0000-0000-0000000000f3'),
            'a display name sent with the sign-up wins over the one on the list');

-- A password set before the owner confirmed with their code is forgotten.
update auth.users set encrypted_password = '$2a$stranger' where id = '00000000-0000-0000-0000-0000000000f1';
update auth.users set email_confirmed_at = now() where id = '00000000-0000-0000-0000-0000000000f1';
select t.ok((select encrypted_password = '' from auth.users where id = '00000000-0000-0000-0000-0000000000f1'),
            'confirming an account forgets a password set before');
update auth.users set encrypted_password = '$2a$mine' where id = '00000000-0000-0000-0000-0000000000f1';
update auth.users set email_confirmed_at = now() where id = '00000000-0000-0000-0000-0000000000f1';
select t.ok((select encrypted_password = '$2a$mine' from auth.users where id = '00000000-0000-0000-0000-0000000000f1'),
            'a confirmed member keeps a password they set later');
insert into auth.users (id, email, encrypted_password, email_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000f4', 'made@example.com', '$2a$byhand', now());
select t.ok((select encrypted_password = '$2a$byhand' from auth.users where id = '00000000-0000-0000-0000-0000000000f4'),
            'an account made already confirmed keeps its password');

set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');
select t.fails($$select * from private.allowed_emails$$, 'members cannot read the invite list');
select t.fails($$insert into private.allowed_emails (email) values ('eve@example.com')$$,
               'members cannot add to the invite list');
select t.fails($$select private.before_user_created('{}')$$, 'members cannot call the hook');

-- Welcome email and passwords ----------------------------------------------------
reset role;
-- No secrets: nothing is sent.
delete from net.sent;
insert into private.allowed_emails (email) values ('quiet@example.com');
select t.ok((select count(*) = 0 from net.sent where url like '%/auth/v1/otp'),
            'without project_url/anon_key no welcome email is asked for');

insert into vault.decrypted_secrets values
  ('project_url', 'https://proj.supabase.co'), ('anon_key', 'anon-test');
insert into private.allowed_emails (email, name) values (' Lia@Example.com ', 'Nonna Lia');
select t.ok((select count(*) = 1 from net.sent
              where url = 'https://proj.supabase.co/auth/v1/otp'
                and body = '{"email":"lia@example.com","create_user":true}'
                and headers ->> 'apikey' = 'anon-test'),
            'adding an address asks Auth to email it, trimmed and lower-cased');

-- Removing / correcting addresses.
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000a1', 'lia@example.com');
insert into private.allowed_emails (email) values ('typo@gmial.com');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000a2', 'typo@gmial.com');
update private.allowed_emails set email = 'typo@gmail.com' where email = 'typo@gmial.com';
select t.ok((select count(*) = 1 from net.sent
              where url = 'https://proj.supabase.co/auth/v1/otp'
                and body = '{"email":"typo@gmail.com","create_user":true}'),
            'correcting an address emails the corrected one');
select count(*) as sent_before from net.sent \gset
select t.ok(not exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000a2'),
            'correcting an address removes the account made for the typo');
select t.ok(not exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-0000000000a2'),
            'and its profile');
update private.allowed_emails set email = 'LIA@example.com' where lower(btrim(email)) = 'lia@example.com';
select t.ok(exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000a1'),
            'changing only the case keeps the account');
select t.ok((select count(*) = :sent_before from net.sent), 'and sends no new email');
delete from private.allowed_emails where lower(btrim(email)) = 'lia@example.com';
select t.ok(not exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000a1'),
            'deleting an address removes an account that never signed in');
delete from private.allowed_emails where lower(btrim(email)) = 'maria@example.com';
select t.ok(exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000f1'),
            'deleting the address of someone who signed in keeps their account');
-- (f1 = maria: confirmed, with password '$2a$mine', by the invite-list tests above.
--  f2 = nina: unconfirmed, no password.)

-- has_password: only a password chosen on a confirmed account counts.
-- f5: joined before passwords were forgotten at confirmation, so it still has
-- the random password Auth gave it at creation (never updated since).
-- f6: its only password was set before confirming, so it was forgotten.
insert into auth.users (id, email, encrypted_password, email_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000f5', 'early@example.com', '$2a$random64', now());
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000f6', 'late@example.com');
update auth.users set encrypted_password = '$2a$before' where id = '00000000-0000-0000-0000-0000000000f6';
update auth.users set email_confirmed_at = now(), encrypted_password = encrypted_password
 where id = '00000000-0000-0000-0000-0000000000f6';
select t.ok(not exists (select 1 from private.chosen_passwords
                         where user_id = '00000000-0000-0000-0000-0000000000f6'),
            'a password forgotten at confirmation is not noted as chosen');
-- Auth rewrites the whole row on sign-in: an unchanged password is not a new one.
update auth.users set encrypted_password = encrypted_password, email_confirmed_at = email_confirmed_at
 where id = '00000000-0000-0000-0000-0000000000f5';
set role authenticated;
select t.login('00000000-0000-0000-0000-0000000000f1');
select t.ok(public.has_password(), 'has_password is true for a member who chose a password after confirming');
select t.login('00000000-0000-0000-0000-0000000000f2');
select t.ok(not public.has_password(), 'has_password is false without one');
select t.login('00000000-0000-0000-0000-0000000000f5');
select t.ok(not public.has_password(), 'has_password is false for the random password an account was made with');
select t.login('00000000-0000-0000-0000-0000000000f4');
select t.ok(not public.has_password(), 'has_password is false for a password an account was made with');
select t.login('00000000-0000-0000-0000-0000000000f6');
select t.ok(not public.has_password(), 'has_password is false when the only password was set before confirming');
select t.fails($$select * from private.chosen_passwords$$, 'members cannot read the chosen passwords list');
reset role;
update auth.users set encrypted_password = '$2a$chosen' where id = '00000000-0000-0000-0000-0000000000f5';
set role authenticated;
select t.login('00000000-0000-0000-0000-0000000000f5');
select t.ok(public.has_password(), 'has_password is true once that member chooses one');
reset role;
update auth.users set encrypted_password = '' where id = '00000000-0000-0000-0000-0000000000f5';
set role authenticated;
select t.login('00000000-0000-0000-0000-0000000000f5');
select t.ok(not public.has_password(), 'has_password is false again when the password is removed');
reset role;
select set_config('request.jwt.claims', '', false);
set role anon;
select t.fails($$select public.has_password()$$, 'anon cannot ask has_password');
reset role;
delete from vault.decrypted_secrets where name in ('project_url', 'anon_key');

-- Tags ---------------------------------------------------------------------------
-- Dora (d) cooks two vegetarian recipes, Elio (e) one, Fede (f) one untagged
-- recipe; Gina is the one looking; Hugo has no recipes.
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000d0', 'dora@example.com', '{"display_name":"Dora"}'),
  ('00000000-0000-0000-0000-0000000000e0', 'elio@example.com', '{"display_name":"Elio"}'),
  ('00000000-0000-0000-0000-0000000000f0', 'fede@example.com', '{"display_name":"Fede"}'),
  ('00000000-0000-0000-0000-0000000000d3', 'gina@example.com', '{"display_name":"Gina"}'),
  ('00000000-0000-0000-0000-0000000000d4', 'hugo@example.com', '{"display_name":"Hugo"}');
update auth.users set email_confirmed_at = now()
 where id in ('00000000-0000-0000-0000-0000000000d0', '00000000-0000-0000-0000-0000000000e0',
              '00000000-0000-0000-0000-0000000000f0', '00000000-0000-0000-0000-0000000000d3',
              '00000000-0000-0000-0000-0000000000d4');
set role authenticated;

select t.login('00000000-0000-0000-0000-0000000000d0');
insert into public.recipes (id, title, tags) values
  ('20000000-0000-0000-0000-0000000000d1', 'Dal', array['spicy','vegetarian','spicy']),
  ('20000000-0000-0000-0000-0000000000d2', 'Parmigiana', array['vegetarian']);
select t.ok((select tags = array['vegetarian','spicy'] from public.recipes
              where id = '20000000-0000-0000-0000-0000000000d1'),
            'recipe tags: no duplicates, in the list''s order');
select t.ok((select tags = array['vegetarian','spicy'] from public.recipe_cards
              where id = '20000000-0000-0000-0000-0000000000d1'), 'recipe_cards carries the tags');
select t.fails($$insert into public.recipes (title, tags) values ('odd', array['nope'])$$,
               'unknown recipe tag refused');
select t.fails($$insert into public.recipes (title, tags) values ('odd', array['crowd'])$$,
               'a profile-only tag is refused on a recipe');
select t.ok((select tags = '{}' from public.recipes where id = '10000000-0000-0000-0000-000000000001'),
            'recipes start without tags');

select t.login('00000000-0000-0000-0000-0000000000e0');
insert into public.recipes (id, title, kind, tags) values
  ('20000000-0000-0000-0000-0000000000e1', 'Torta di carote', 'sweet', array['vegetarian','baking']);

select t.login('00000000-0000-0000-0000-0000000000f0');
insert into public.recipes (id, title) values ('20000000-0000-0000-0000-0000000000f1', 'Bollito');
update public.profiles set taste_tags = array['crowd','meat','crowd']
 where id = '00000000-0000-0000-0000-0000000000f0';
select t.ok((select taste_tags = array['meat','crowd'] from public.profiles
              where id = '00000000-0000-0000-0000-0000000000f0'),
            'profile tags: no duplicates, in the list''s order');
select t.fails($$update public.profiles set taste_tags = array['nope']
                  where id = '00000000-0000-0000-0000-0000000000f0'$$, 'unknown profile tag refused');

-- Search by tag
select t.ok((select count(*) = 3 from public.search_recipes(null, null, 20, 0, 'vegetarian')),
            'search by tag');
select t.ok((select count(*) = 1 and bool_and(title = 'Torta di carote')
               from public.search_recipes(null, 'sweet', 20, 0, 'vegetarian')), 'search by tag and kind');
select t.ok((select count(*) = 1 and bool_and(title = 'Dal')
               from public.search_recipes('da', null, 20, 0, 'vegetarian')), 'search by tag and words');
select t.ok((select count(*) = 0 from public.search_recipes(null, null, 20, 0, 'fish')),
            'search by a tag nobody used');
select t.ok((select count(*) >= 4 from public.search_recipes(null, null, 20, 0)),
            'search without a tag still returns everything');

-- Suggested cooks, for Gina
select t.login('00000000-0000-0000-0000-0000000000d3');
select t.ok((select count(*) > 0 and bool_and(matches = '[]'::jsonb and shared_tags = '{}')
               from public.suggest_cooks()), 'suggest_cooks without tastes: no reasons');
select t.ok((select recipe_count = (select max(recipe_count) from public.list_people())
               from public.suggest_cooks() limit 1), 'suggest_cooks without tastes: the most active first');
update public.profiles set taste_tags = array['vegetarian','crowd']
 where id = '00000000-0000-0000-0000-0000000000d3';
select t.ok((select array_agg(display_name order by n) = array['Dora','Elio','Fede']
               from (select display_name, row_number() over () as n from public.suggest_cooks() limit 3) s),
            'suggest_cooks: most recipes with my tags, then shared tastes');
select t.ok((select matches = '[{"tag":"vegetarian","n":2}]'::jsonb and recipe_count = 2
               from public.suggest_cooks() where display_name = 'Dora'), 'suggest_cooks: counts per tag');
select t.ok((select matches = '[]'::jsonb and shared_tags = array['crowd']
               from public.suggest_cooks() where display_name = 'Fede'), 'suggest_cooks: shared tastes');
select t.ok((select count(*) <= 10
                and bool_and(id not in ('00000000-0000-0000-0000-0000000000d3',
                                        '00000000-0000-0000-0000-0000000000d4'))
               from public.suggest_cooks()), 'suggest_cooks: not me, nobody without recipes, 10 at most');
insert into public.follows (followee_id) values ('00000000-0000-0000-0000-0000000000d0');
select t.ok((select count(*) = 0 from public.suggest_cooks() where display_name = 'Dora')
             and (select display_name = 'Elio' from public.suggest_cooks() limit 1),
            'suggest_cooks: not the people I follow');

-- Recipes tab ----------------------------------------------------------------
select t.login('00000000-0000-0000-0000-0000000000d3');
delete from public.follows;  -- Gina follows nobody (nothing later relies on her follows)
select t.ok((select count(*) = 0 from public.following_recipes()), 'old call, following nobody: nothing');
select t.ok(not public.friends_have_recipes(), 'friends_have_recipes: following nobody');
select t.ok((select count(*) = (select count(*) from public.recipes where author_id <> '00000000-0000-0000-0000-0000000000d3')
                    and bool_and(author_id <> '00000000-0000-0000-0000-0000000000d3')
               from public.following_recipes(null, 50, 0, 'newest')),
            'following nobody: everyone''s recipes but mine');
-- Following someone with no recipes (Hugo, d4) changes nothing
insert into public.follows (followee_id) values ('00000000-0000-0000-0000-0000000000d4');
select t.ok((select count(*) = 0 from public.following_recipes()), 'following a cook without recipes: old call, nothing');
select t.ok(not public.friends_have_recipes(), 'friends_have_recipes: only a cook without recipes');
select t.ok((select count(*) = (select count(*) from public.recipes where author_id <> '00000000-0000-0000-0000-0000000000d3')
               from public.following_recipes(null, 50, 0, 'newest')),
            'following a cook without recipes: everyone''s recipes but mine');
-- Following Dora (has recipes)
insert into public.follows (followee_id) values ('00000000-0000-0000-0000-0000000000d0');
select t.ok(public.friends_have_recipes(), 'friends_have_recipes: Dora has recipes');
select t.ok((select count(*) > 0 and bool_and(author_id = '00000000-0000-0000-0000-0000000000d0')
               from public.following_recipes(null, 50, 0, 'newest')),
            'with friends: only theirs');
select t.ok((select count(*) > 0 and array_agg(id order by n) = (select array_agg(id order by n)
                 from (select id, row_number() over () as n
                         from public.following_recipes(null, 20, 0, 'newest')) s2)
               from (select id, row_number() over () as n from public.following_recipes()) s),
            'with friends: the old call returns the same ids in the same order');
select t.ok((select count(*) = 0 from public.following_recipes('sweet')),
            'old call with kind: Dora has no sweet recipe, nothing');
select t.ok((select count(*) > 0 and bool_and(kind = 'savoury' and author_id = '00000000-0000-0000-0000-0000000000d0')
               from public.following_recipes('savoury')),
            'old call with kind: only Dora''s savoury recipes');
-- for_you while following someone with recipes: only theirs, never my own
insert into public.recipes (id, title, tags)
values ('20000000-0000-0000-0000-0000000000d9', 'Gina''s own', array['vegetarian']);
select t.ok((select count(*) > 0 and bool_and(author_id = '00000000-0000-0000-0000-0000000000d0')
               from public.following_recipes(null, 50, 0, 'for_you')),
            'for_you with friends: only theirs, never my own recipes');
select t.ok((select bool_and(sc >= lead_sc or lead_sc is null)
                and bool_and(sc > lead_sc or created_at >= lead_at or lead_sc is null)
               from (select sc, created_at,
                            lead(sc) over (order by n) as lead_sc,
                            lead(created_at) over (order by n) as lead_at
                       from (select row_number() over () as n, created_at,
                                    cardinality(array(select x from unnest(rc.tags) x
                                                       where x = any(coalesce((select taste_tags from public.profiles
                                                                       where id = '00000000-0000-0000-0000-0000000000d3'), '{}')))) as sc
                               from public.following_recipes(null, 50, 0, 'for_you') rc) s) s2),
            'for_you with friends: scores never rise, newest first within a score');
delete from public.follows where followee_id = '00000000-0000-0000-0000-0000000000d4';
-- Back to following nobody for the ordering checks (everyone's recipes)
delete from public.follows;
select t.ok((select bool_and(created_at >= lead_at or lead_at is null) from
              (select created_at, lead(created_at) over (order by n) as lead_at
                 from (select created_at, row_number() over () as n
                         from public.following_recipes(null, 50, 0, 'newest')) s) s2),
            'newest: newest first');
select t.ok((select bool_and(sc >= lead_sc or lead_sc is null)
                and bool_and(sc > lead_sc or created_at >= lead_at or lead_sc is null)
               from (select sc, created_at,
                            lead(sc) over (order by n) as lead_sc,
                            lead(created_at) over (order by n) as lead_at
                       from (select row_number() over () as n, created_at,
                                    cardinality(array(select x from unnest(rc.tags) x
                                                       where x = any(coalesce((select taste_tags from public.profiles
                                                                       where id = '00000000-0000-0000-0000-0000000000d3'), '{}')))) as sc
                               from public.following_recipes(null, 50, 0, 'for_you') rc) s) s2),
            'for_you: scores never rise, newest first within a score');
select t.ok((select bool_and(author_id <> '00000000-0000-0000-0000-0000000000d3')
               from public.following_recipes(null, 50, 0, 'for_you')),
            'for_you following nobody: never my own recipes');
select t.ok((select sc > 0 from (select row_number() over () as n,
                    cardinality(array(select x from unnest(rc.tags) x
                       where x = any(coalesce((select taste_tags from public.profiles where id = '00000000-0000-0000-0000-0000000000d3'), '{}')))) as sc
               from public.following_recipes(null, 50, 0, 'for_you') rc) s
              where n = 1),
            'for_you: the best match first');
-- No tastes: for_you is newest
create temp table saved_tastes as select taste_tags from public.profiles where id = '00000000-0000-0000-0000-0000000000d3';
update public.profiles set taste_tags = '{}' where id = '00000000-0000-0000-0000-0000000000d3';
select t.ok((select array_agg(id order by n) from (select id, row_number() over () as n
               from public.following_recipes(null, 50, 0, 'for_you')) s)
            = (select array_agg(id order by n) from (select id, row_number() over () as n
               from public.following_recipes(null, 50, 0, 'newest')) s),
            'for_you without tastes: same order as newest');
update public.profiles set taste_tags = (select taste_tags from saved_tastes) where id = '00000000-0000-0000-0000-0000000000d3';
drop table saved_tastes;
-- Paging
select t.ok((select count(distinct id) = count(*)
                and count(*) = (select count(*) from public.following_recipes(null, 50, 0, 'for_you'))
               from (select p, (select id from public.following_recipes(null, 1, p, 'for_you')) as id
                       from generate_series(0, (select count(*) - 1 from public.following_recipes(null, 50, 0, 'for_you'))::int) p) s
              where id is not null),
            'for_you: paging one by one shows every recipe once');
select t.ok((select array_agg(id order by n) from (select id, row_number() over () as n
               from public.following_recipes(null, 50, 0, 'oldest')) s)
            = (select array_agg(id order by n) from (select id, row_number() over () as n
               from public.following_recipes(null, 50, 0, 'newest')) s),
            'an unknown sort is newest');
select t.ok((select count(*) > 0 and bool_and(kind = 'sweet')
               from public.following_recipes('sweet', 50, 0, 'newest')),
            'kind filter with a sort');
delete from public.recipes where id = '20000000-0000-0000-0000-0000000000d9';

-- Recipe translations: members read, only the service role writes ----------------
reset role;
insert into public.recipe_translations (recipe_id, language, source_fingerprint, source_language, description)
values ('10000000-0000-0000-0000-000000000002', 'it', 'abc', 'en', 'Un ragù');
select t.ok(true, 'service role saves a translation');
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000b');
select t.ok((select count(*) = 1 from public.recipe_translations), 'members read translations');
select t.fails($$insert into public.recipe_translations (recipe_id, language, source_fingerprint, source_language)
                 values ('10000000-0000-0000-0000-000000000002', 'en', 'x', 'it')$$,
               'members cannot add translations');
select t.fails($$update public.recipe_translations set description = 'x'$$,
               'members cannot change translations');
select t.fails($$delete from public.recipe_translations$$, 'members cannot delete translations');
reset role;
select t.fails($$insert into public.recipe_translations (recipe_id, language, source_fingerprint, source_language)
                 values ('10000000-0000-0000-0000-000000000002', 'de', 'x', 'it')$$,
               'only the four languages');
insert into public.recipes (id, title, author_id)
values ('10000000-0000-0000-0000-0000000000f1', 'Throwaway', '00000000-0000-0000-0000-00000000000a');
insert into public.recipe_translations (recipe_id, language, source_fingerprint, source_language)
values ('10000000-0000-0000-0000-0000000000f1', 'fr', 'x', 'it');
delete from public.recipes where id = '10000000-0000-0000-0000-0000000000f1';
select t.ok((select count(*) = 0 from public.recipe_translations
              where recipe_id = '10000000-0000-0000-0000-0000000000f1'), 'translations go with the recipe');

-- Private names ------------------------------------------------------------------
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-0000000000b1', 'gemma@example.com', '{"display_name":"Gemma"}');
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');
select t.ok((select count(*) = 0 from public.list_people() where id = '00000000-0000-0000-0000-0000000000b1')
            and (select count(*) = 0 from public.search_people('gemma'))
            and (select count(*) = 0 from public.suggest_cooks() where id = '00000000-0000-0000-0000-0000000000b1'),
            'unconfirmed: not listed or found');
reset role;
update auth.users set email_confirmed_at = now() where id = '00000000-0000-0000-0000-0000000000b1';
select t.ok((select email_confirmed from public.profiles where id = '00000000-0000-0000-0000-0000000000b1'),
            'confirming flips email_confirmed');
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');
select t.ok((select count(*) = 1 from public.list_people() where id = '00000000-0000-0000-0000-0000000000b1')
            and (select count(*) = 1 from public.search_people('gemma')),
            'confirmed: listed and found');
update public.profiles set name_chosen = false, email_confirmed = false
 where id = '00000000-0000-0000-0000-00000000000a';
select t.ok((select name_chosen and email_confirmed from public.profiles
              where id = '00000000-0000-0000-0000-00000000000a'),
            'bookkeeping columns ignored');
select t.login('00000000-0000-0000-0000-00000000000c');
select t.ok((select not name_chosen from public.profiles where id = '00000000-0000-0000-0000-00000000000c'),
            'placeholder name not chosen yet');
update public.profiles set display_name = 'Cook', name_chosen = true
 where id = '00000000-0000-0000-0000-00000000000c';
select t.ok((select name_chosen from public.profiles where id = '00000000-0000-0000-0000-00000000000c'),
            'keeping the placeholder on purpose counts as chosen');
-- An old app edits the name without knowing name_chosen.
reset role;
insert into auth.users (id, email, email_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000b2', 'ugo2@example.com', now());
set role authenticated;
select t.login('00000000-0000-0000-0000-0000000000b2');
select t.ok((select not name_chosen from public.profiles where id = '00000000-0000-0000-0000-0000000000b2'),
            'a new account without a name is not chosen');
update public.profiles set display_name = 'Ugo Due' where id = '00000000-0000-0000-0000-0000000000b2';
select t.ok((select name_chosen from public.profiles where id = '00000000-0000-0000-0000-0000000000b2'),
            'a changed name counts as chosen without name_chosen sent');
-- Existing members: only names that are the e-mail or old username are unchosen.
reset role;
do $$
begin
  insert into auth.users (id, email, raw_user_meta_data) values
    ('00000000-0000-0000-0000-0000000000b3', 'mario.rossi@example.com', '{"display_name":"Mario.Rossi"}'),
    ('00000000-0000-0000-0000-0000000000b4', 'pina@example.com', '{"display_name":"Nonna Pina"}'),
    ('00000000-0000-0000-0000-0000000000b5', null, '{"display_name":"Senza Email"}');
  perform private.mark_unchosen_names();
  if not (select name_chosen from public.profiles where id = '00000000-0000-0000-0000-0000000000b5') then
    raise exception 'FAIL: an account without an e-mail keeps its chosen name';
  end if;
  raise notice 'ok - an account without an e-mail does not stop the names migration';
  if not (select not name_chosen from public.profiles where id = '00000000-0000-0000-0000-0000000000b3') then
    raise exception 'FAIL: a name that is the e-mail prefix is unchosen';
  end if;
  if not (select name_chosen from public.profiles where id = '00000000-0000-0000-0000-0000000000b4') then
    raise exception 'FAIL: a different name stays chosen';
  end if;
end $$;

-- Moderation ---------------------------------------------------------------------
-- Alice writes a recipe (with content, Bob's comment and a saved translation)
-- and a comment. Bob reports them and her profile; each report's email carries
-- a token, and the token alone hides or keeps the post (Stefano, signed out).
-- R = 30..01 (Alice's recipe), K = 31..01 (Alice's comment on her Ragù).
reset role;
delete from net.sent;
insert into vault.decrypted_secrets values ('app_url', 'https://cook.example/app/');
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');
insert into public.recipes (id, title, description)
values ('30000000-0000-0000-0000-000000000001', 'Pasta alla Norma',
        'Melanzane fritte, pomodoro e ricotta salata.');
select public.save_recipe_content('30000000-0000-0000-0000-000000000001',
  '[{"line":"2 melanzane"}]'::jsonb, '[{"body":"Friggi le melanzane"}]'::jsonb);
insert into public.comments (id, recipe_id, body)
values ('31000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000002', 'Il mio ragù è il migliore');
select t.ok((select hidden_reason is null and
                    (select column_name from information_schema.columns
                      where table_schema = 'public' and table_name = 'recipe_cards'
                      order by ordinal_position desc limit 1) = 'hidden_reason'
               from public.recipe_cards where id = '30000000-0000-0000-0000-000000000001'),
            'recipe_cards: hidden_reason is the last column, null for a visible recipe');
select t.login('00000000-0000-0000-0000-00000000000b');
insert into public.comments (id, recipe_id, body)
values ('31000000-0000-0000-0000-000000000002', '30000000-0000-0000-0000-000000000001', 'Che buona!');
insert into public.follows (followee_id) values ('00000000-0000-0000-0000-00000000000a') on conflict do nothing;
reset role;
insert into public.recipe_translations (recipe_id, language, source_fingerprint, source_language, description)
values ('30000000-0000-0000-0000-000000000001', 'en', 'fp', 'it', 'Fried aubergines');
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000b');
select recipe_count as alice_recipes from public.list_people()
 where id = '00000000-0000-0000-0000-00000000000a' \gset

-- An old app reports a recipe the old way.
insert into public.recipe_reports (recipe_id, reason)
values ('30000000-0000-0000-0000-000000000001', 'Non è una sua ricetta');
reset role;
select t.ok((select count(*) = 1 from public.reports
              where kind = 'recipe' and target_id = '30000000-0000-0000-0000-000000000001'
                and reporter_id = '00000000-0000-0000-0000-00000000000b'
                and reason = 'other' and note = 'Non è una sua ricetta'
                and resolved_at is null),
            'an old app report becomes a moderation report: reason other, its text as the note');
select token as recipe_token from public.reports
 where kind = 'recipe' and target_id = '30000000-0000-0000-0000-000000000001' \gset
select t.ok((select count(*) = 1
                and bool_and(body ->> 'subject' = 'Cookbook: recipe reported: Pasta alla Norma'
                  and body ->> 'reply_to' = 'bob@example.com'
                  and strpos(body ->> 'text', E'Pasta alla Norma\nMelanzane fritte, pomodoro e ricotta salata.') > 0
                  and strpos(body ->> 'text', E'Reason: other\nNote: Non è una sua ricetta') > 0
                  and strpos(body ->> 'text', 'Hide it: https://cook.example/app/#/moderate?t=' || :'recipe_token' || '&a=hide') > 0
                  and strpos(body ->> 'text', 'It''s fine: https://cook.example/app/#/moderate?t=' || :'recipe_token' || '&a=keep') > 0)
               from net.sent),
            'the report email shows the recipe and links to the moderation page, hide and keep');
select t.ok((select count(*) = 1 from net.sent where strpos(body ->> 'text', '/moderate?t=') > 0),
            'one email per report');

-- The new way: comments and profiles, with a reason. (app_url without its
-- trailing slash this time: the links come out the same.)
delete from net.sent;
update vault.decrypted_secrets set decrypted_secret = 'https://cook.example/app' where name = 'app_url';
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000b');
insert into public.reports (kind, target_id, reason)
values ('comment', '31000000-0000-0000-0000-000000000001', 'spam');
insert into public.reports (kind, target_id, reason, note)
values ('profile', '00000000-0000-0000-0000-00000000000a', 'spam', 'Pubblicità nella bio');
do $$
begin
  insert into public.reports (kind, target_id, reason)
  values ('comment', '31000000-0000-0000-0000-000000000001', 'offensive');
  raise exception 'FAIL: reporting the same comment twice';
exception when unique_violation then
  raise notice 'ok - cannot report the same thing twice (unique_violation)';
end $$;
select t.fails($$insert into public.reports (kind, target_id, reason)
                 values ('recipe', '10000000-0000-0000-0000-0000000000ff', 'spam')$$,
               'cannot report a recipe that does not exist');
select t.fails($$insert into public.reports (kind, target_id, reason)
                 values ('comment', '31000000-0000-0000-0000-0000000000ff', 'spam')$$,
               'cannot report a comment that does not exist');
select t.fails($$insert into public.reports (kind, target_id, reason)
                 values ('profile', '00000000-0000-0000-0000-0000000000ff', 'spam')$$,
               'cannot report a profile that does not exist');
select t.fails($$insert into public.reports (kind, target_id, reason)
                 values ('photo', '00000000-0000-0000-0000-00000000000c', 'spam')$$,
               'only recipes, comments and profiles');
select t.fails($$insert into public.reports (kind, target_id, reason)
                 values ('profile', '00000000-0000-0000-0000-00000000000c', 'ugly')$$,
               'only the four reasons');
select t.fails($$insert into public.reports (kind, target_id, reason, note)
                 values ('profile', '00000000-0000-0000-0000-00000000000c', 'other', repeat('a', 501))$$,
               'over-long note refused');
select t.fails($$insert into public.reports (kind, target_id, reason, reporter_id)
                 values ('profile', '00000000-0000-0000-0000-00000000000c', 'other', '00000000-0000-0000-0000-00000000000a')$$,
               'cannot report as someone else');
select t.fails($$insert into public.reports (kind, target_id, reason, token)
                 values ('profile', '00000000-0000-0000-0000-00000000000c', 'other', gen_random_uuid())$$,
               'cannot choose the token');
select t.fails($$select * from public.reports$$, 'members cannot read reports (or their tokens)');
select t.fails($$update public.reports set resolved_at = now()$$, 'members cannot close reports');
select t.fails($$delete from public.reports$$, 'members cannot delete reports');
select t.fails($$select * from private.hidden_profiles$$, 'members cannot read the hidden names');
reset role;
select t.ok((select count(*) = 2 from net.sent), 'a comment report and a profile report: one email each');
select t.ok((select count(*) = 1 from net.sent
              where body ->> 'subject' = 'Cookbook: comment reported: Il mio ragù è il migliore'
                and strpos(body ->> 'text', E'Il mio ragù è il migliore\n\nReason: spam\n') > 0
                and strpos(body ->> 'text', 'reported a comment by Alice (@') > 0),
            'the comment report email shows the comment and its author');
select t.ok((select count(*) = 1 from net.sent
              where body ->> 'subject' = 'Cookbook: profile reported: Alice'
                and strpos(body ->> 'text', E'Alice\nAmo il finocchio e le fave\n\nReason: spam\nNote: Pubblicità nella bio') > 0),
            'the profile report email shows the name and bio');
select t.ok((select count(*) = 2 from net.sent
              where strpos(body ->> 'text', 'Hide it: https://cook.example/app/#/moderate?t=') > 0
                and strpos(body ->> 'text', 'It''s fine: https://cook.example/app/#/moderate?t=') > 0),
            'app_url with or without a trailing slash: the links open the app''s #/moderate route');
select token as comment_token from public.reports
 where kind = 'comment' and target_id = '31000000-0000-0000-0000-000000000001' \gset
select token as profile_token from public.reports
 where kind = 'profile' and target_id = '00000000-0000-0000-0000-00000000000a' \gset

-- Reporting yourself
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');
select t.fails($$insert into public.reports (kind, target_id, reason)
                 values ('recipe', '30000000-0000-0000-0000-000000000001', 'spam')$$,
               'cannot report my own recipe');
select t.fails($$insert into public.reports (kind, target_id, reason)
                 values ('comment', '31000000-0000-0000-0000-000000000001', 'spam')$$,
               'cannot report my own comment');
select t.fails($$insert into public.reports (kind, target_id, reason)
                 values ('profile', '00000000-0000-0000-0000-00000000000a', 'spam')$$,
               'cannot report my own profile');

-- Opening the page (an email scanner too) only reads.
select t.ok((select kind = 'recipe'
                    and excerpt = E'Pasta alla Norma\nMelanzane fritte, pomodoro e ricotta salata.'
                    and author_name = 'Alice' and reason = 'other' and note = 'Non è una sua ricetta'
                    and not hidden and not resolved
               from public.moderation_report(:'recipe_token')),
            'moderation_report: what was reported, by whom, why');
select public.moderation_report(:'recipe_token');
select public.moderation_report(:'recipe_token');
reset role;
select t.ok((select hidden_at is null and hidden_reason is null from public.recipes
              where id = '30000000-0000-0000-0000-000000000001')
            and (select resolved_at is null from public.reports where token = :'recipe_token'),
            'opening the moderation page twice changes nothing');

-- Hide a recipe
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000c');
select public.moderate(:'recipe_token', 'hide', 'offensive');
select t.login('00000000-0000-0000-0000-00000000000b');
select t.ok((select count(*) = 0 from public.recipes where id = '30000000-0000-0000-0000-000000000001'),
            'hidden recipe: others cannot read it');
select t.ok((select count(*) = 0 from public.recipe_cards where id = '30000000-0000-0000-0000-000000000001'),
            'hidden recipe: not in recipe_cards for others');
select t.ok((select count(*) = 0 from public.recipe_ingredients where recipe_id = '30000000-0000-0000-0000-000000000001'),
            'hidden recipe: ingredients hidden too');
select t.ok((select count(*) = 0 from public.recipe_steps where recipe_id = '30000000-0000-0000-0000-000000000001'),
            'hidden recipe: steps hidden too');
select t.ok((select count(*) = 0 from public.comments where recipe_id = '30000000-0000-0000-0000-000000000001'),
            'hidden recipe: its comments hidden too, even my own');
select t.ok((select count(*) = 0 from public.recipe_translations where recipe_id = '30000000-0000-0000-0000-000000000001'),
            'hidden recipe: saved translations hidden too');
select t.ok((select count(*) = 0 from public.search_recipes('norma')), 'hidden recipe: not found by search');
select t.ok((select count(*) = 0 from public.following_recipes(null, 50, 0, null)
              where id = '30000000-0000-0000-0000-000000000001'),
            'hidden recipe: not in the recipes of the people I follow');
select t.ok((select recipe_count = :alice_recipes - 1 from public.list_people()
              where id = '00000000-0000-0000-0000-00000000000a'),
            'hidden recipe: not counted in list_people');
select t.login('00000000-0000-0000-0000-00000000000a');
select t.ok((select hidden_reason = 'offensive' from public.recipe_cards
              where id = '30000000-0000-0000-0000-000000000001'),
            'the author still sees her hidden recipe, with the reason');
select t.ok((select count(*) = 1 from public.recipe_ingredients where recipe_id = '30000000-0000-0000-0000-000000000001')
            and (select count(*) = 1 from public.comments where recipe_id = '30000000-0000-0000-0000-000000000001')
            and (select count(*) = 1 from public.recipe_translations where recipe_id = '30000000-0000-0000-0000-000000000001'),
            'the author still sees its content, comments and translations');
select t.ok((select hidden and resolved from public.moderation_report(:'recipe_token')),
            'moderation_report: hidden and resolved');

-- The guard: members cannot set or clear the moderation columns.
update public.recipes set hidden_at = null, hidden_reason = null
 where id = '30000000-0000-0000-0000-000000000001';
select t.ok((select hidden_reason = 'offensive' from public.recipe_cards
              where id = '30000000-0000-0000-0000-000000000001'),
            'the author cannot unhide her recipe');
insert into public.recipes (id, title, hidden_at, hidden_reason)
values ('30000000-0000-0000-0000-000000000002', 'Già nascosta', now(), 'spam');
select t.ok((select hidden_at is null and hidden_reason is null from public.recipes
              where id = '30000000-0000-0000-0000-000000000002'),
            'a new recipe cannot arrive hidden');
update public.recipes set hidden_at = now(), hidden_reason = 'spam'
 where id = '30000000-0000-0000-0000-000000000002';
select t.ok((select hidden_at is null and hidden_reason is null from public.recipes
              where id = '30000000-0000-0000-0000-000000000002'),
            'members cannot hide a recipe themselves');
delete from public.recipes where id = '30000000-0000-0000-0000-000000000002';

-- Undo
select public.moderate(:'recipe_token', 'unhide');
select t.login('00000000-0000-0000-0000-00000000000b');
select t.ok((select count(*) = 1 from public.recipe_cards
              where id = '30000000-0000-0000-0000-000000000001' and hidden_reason is null)
            and (select count(*) = 1 from public.search_recipes('norma')),
            'unhide: others see the recipe again');

-- Hide a comment
select comment_count as ragu_comments from public.recipe_cards
 where id = '10000000-0000-0000-0000-000000000002' \gset
select public.moderate(:'comment_token', 'hide', 'spam');
select t.ok((select count(*) = 0 from public.comments where id = '31000000-0000-0000-0000-000000000001'),
            'hidden comment: others cannot read it');
select t.ok((select comment_count = :ragu_comments - 1
               from public.recipe_cards where id = '10000000-0000-0000-0000-000000000002'),
            'hidden comment: not counted');
select t.login('00000000-0000-0000-0000-00000000000a');
select t.ok((select hidden_reason = 'spam' from public.comments where id = '31000000-0000-0000-0000-000000000001'),
            'the author still sees her hidden comment, with the reason');
update public.comments set hidden_at = null, hidden_reason = null, body = 'Il mio ragù è buono'
 where id = '31000000-0000-0000-0000-000000000001';
select t.ok((select hidden_at is not null and hidden_reason = 'spam' and body = 'Il mio ragù è buono'
               from public.comments where id = '31000000-0000-0000-0000-000000000001'),
            'editing a hidden comment keeps it hidden');
insert into public.comments (id, recipe_id, body, hidden_at, hidden_reason)
values ('31000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000002', 'Nuovo', now(), 'spam');
select t.ok((select hidden_at is null and hidden_reason is null from public.comments
              where id = '31000000-0000-0000-0000-000000000003'),
            'a new comment cannot arrive hidden');
delete from public.comments where id = '31000000-0000-0000-0000-000000000003';

-- Hide a profile: the name and bio are replaced, the originals kept aside.
select public.moderate(:'profile_token', 'hide', 'spam');
select t.login('00000000-0000-0000-0000-00000000000b');
select t.ok((select display_name = 'Cook' and bio is null from public.profiles
              where id = '00000000-0000-0000-0000-00000000000a'),
            'hidden profile: others see the placeholder name and no bio');
select t.login('00000000-0000-0000-0000-00000000000a');
select t.ok((select hidden_reason = 'spam' from public.profiles where id = '00000000-0000-0000-0000-00000000000a'),
            'the person sees why');
select t.ok((select excerpt = E'Alice\nAmo il finocchio e le fave' and author_name = 'Alice' and hidden
               from public.moderation_report(:'profile_token')),
            'moderation_report shows the original name and bio of a hidden profile');
reset role;
select t.ok((select display_name = 'Alice' and bio = 'Amo il finocchio e le fave' from private.hidden_profiles
              where id = '00000000-0000-0000-0000-00000000000a'),
            'the originals are kept aside');
select public.moderate(:'profile_token', 'hide', 'offensive');
select t.ok((select display_name = 'Alice' from private.hidden_profiles
              where id = '00000000-0000-0000-0000-00000000000a')
            and (select hidden_reason = 'offensive' from public.profiles
                  where id = '00000000-0000-0000-0000-00000000000a'),
            'hiding twice keeps the originals');
set role authenticated;
select t.login('00000000-0000-0000-0000-00000000000a');
update public.profiles set hidden_reason = null, avatar_key = 'whisk'
 where id = '00000000-0000-0000-0000-00000000000a';
select t.ok((select hidden_reason = 'offensive' and display_name = 'Cook' from public.profiles
              where id = '00000000-0000-0000-0000-00000000000a'),
            'the person cannot clear the hide without changing the name or bio');
select t.login('00000000-0000-0000-0000-00000000000b');
update public.profiles set hidden_reason = 'spam' where id = '00000000-0000-0000-0000-00000000000b';
select t.ok((select hidden_reason is null from public.profiles where id = '00000000-0000-0000-0000-00000000000b'),
            'members cannot set hidden_reason');
select public.moderate(:'profile_token', 'unhide');
select t.ok((select display_name = 'Alice' and bio = 'Amo il finocchio e le fave' and hidden_reason is null
               from public.profiles where id = '00000000-0000-0000-0000-00000000000a'),
            'unhide restores the name and bio');
reset role;
select t.ok((select count(*) = 0 from private.hidden_profiles), 'and forgets the copy');
set role authenticated;
select public.moderate(:'profile_token', 'hide', 'spam');
select t.login('00000000-0000-0000-0000-00000000000a');
update public.profiles set display_name = 'Alice B.' where id = '00000000-0000-0000-0000-00000000000a';
select t.ok((select display_name = 'Alice B.' and bio is null and hidden_reason is null and name_chosen
               from public.profiles where id = '00000000-0000-0000-0000-00000000000a'),
            'saving a new name clears the hide');
reset role;
select t.ok((select count(*) = 0 from private.hidden_profiles), 'and forgets the hidden originals');
update public.profiles set display_name = 'Alice', bio = 'Amo il finocchio e le fave'
 where id = '00000000-0000-0000-0000-00000000000a';

-- Keep: closes the report, changes nothing else.
select public.moderate(:'comment_token', 'unhide');
update public.reports set resolved_at = null where token = :'comment_token';
set role authenticated;
select public.moderate(:'comment_token', 'keep');
reset role;
select t.ok((select resolved_at is not null from public.reports where token = :'comment_token')
            and (select hidden_at is null from public.comments where id = '31000000-0000-0000-0000-000000000001'),
            'keep closes the report and leaves the comment visible');

-- Bad tokens and requests change nothing.
set role authenticated;
select t.raises($$select * from public.moderation_report(gen_random_uuid()::text)$$, 'bad_token',
                'moderation_report: unknown token');
select t.raises($$select public.moderate(gen_random_uuid()::text, 'hide', 'spam')$$, 'bad_token',
                'moderate: unknown token');
select t.raises($$select * from public.moderation_report(null)$$, 'bad_token', 'moderation_report: no token');
-- A link cut short or mangled by a mail client is a bad token, not a crash.
select t.raises($$select * from public.moderation_report('not-a-token')$$, 'bad_token',
                'moderation_report: junk token');
select t.raises(format('select * from public.moderation_report(%L)', left(:'comment_token', 20)), 'bad_token',
                'moderation_report: cut-off token');
select t.raises($$select * from public.moderation_report('')$$, 'bad_token',
                'moderation_report: empty token');
select t.raises(format('select public.moderate(%L, %L, %L)', left(:'comment_token', 20), 'hide', 'spam'), 'bad_token',
                'moderate: cut-off token');
select t.raises(format('select public.moderate(%L, %L)', :'comment_token', 'delete'), 'bad_request',
                'moderate: unknown action');
select t.raises(format('select public.moderate(%L, %L)', :'comment_token', 'hide'), 'bad_request',
                'moderate: hide needs a reason');
select t.raises(format('select public.moderate(%L, %L, %L)', :'comment_token', 'hide', 'ugly'), 'bad_request',
                'moderate: only the four reasons');
select t.ok((select count(*) = 1 from public.comments
              where id = '31000000-0000-0000-0000-000000000001' and hidden_at is null),
            'a bad request changes nothing');
select t.login('00000000-0000-0000-0000-00000000000c');
insert into public.reports (kind, target_id, reason)
values ('recipe', '30000000-0000-0000-0000-000000000001', 'illegal');
reset role;
update public.reports set created_at = now() - interval '31 days'
 where reporter_id = '00000000-0000-0000-0000-00000000000c' and target_id = '30000000-0000-0000-0000-000000000001'
returning token as old_token \gset
set role authenticated;
select t.raises(format('select * from public.moderation_report(%L)', :'old_token'), 'bad_token',
                'moderation_report: a token older than 30 days');
select t.raises(format('select public.moderate(%L, %L, %L)', :'old_token', 'hide', 'illegal'), 'bad_token',
                'moderate: a token older than 30 days');
select t.ok((select count(*) = 1 from public.recipes
              where id = '30000000-0000-0000-0000-000000000001' and hidden_at is null),
            'an expired token changes nothing');

-- Daily limits -------------------------------------------------------------------
-- Busy (c1) is a new member. Bob writes 21 comments for Busy to report.
reset role;
select set_config('request.jwt.claims', '{}', false);  -- no member: not limited
insert into auth.users (id, email, raw_user_meta_data, email_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000c1', 'busy@example.com', '{"display_name":"Busy"}', now());
insert into public.comments (id, recipe_id, author_id, body)
select ('32000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid,
       '10000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-00000000000b', 'Spam ' || i
  from generate_series(1, 21) i;
delete from net.sent;
set role authenticated;
select t.login('00000000-0000-0000-0000-0000000000c1');
do $$ begin
  for i in 1..19 loop insert into public.recipes (title) values ('Ricetta ' || i); end loop;
end $$;
-- A client can't dodge the limit by saying when a post was made.
insert into public.recipes (id, title, created_at)
values ('30000000-0000-0000-0000-0000000000c1', 'Ricetta 20', '2000-01-01');
select t.ok((select created_at > now() - interval '1 minute' from public.recipes
              where id = '30000000-0000-0000-0000-0000000000c1'),
            'a new recipe is dated now, whatever the client sends');
select t.ok((select count(*) = 20 from public.recipes where author_id = '00000000-0000-0000-0000-0000000000c1'),
            '20 recipes in a day are fine');
select t.limited($$insert into public.recipes (title) values ('Ventunesima')$$, 'recipes',
                 'the 21st recipe in 24 hours is refused');
update public.recipes set created_at = '2000-01-01'
 where author_id = '00000000-0000-0000-0000-0000000000c1';
select t.ok((select bool_and(created_at > now() - interval '1 minute') from public.recipes
              where author_id = '00000000-0000-0000-0000-0000000000c1'),
            'members cannot back-date their recipes');
select t.limited($$insert into public.recipes (title) values ('Ventunesima')$$, 'recipes',
                 'still refused after trying to back-date');
do $$ begin
  for i in 1..49 loop
    insert into public.comments (recipe_id, body) values ('10000000-0000-0000-0000-000000000002', 'Commento ' || i);
  end loop;
end $$;
insert into public.comments (id, recipe_id, body, created_at)
values ('31000000-0000-0000-0000-0000000000c1', '10000000-0000-0000-0000-000000000002', 'Commento 50', '2000-01-01');
select t.ok((select created_at > now() - interval '1 minute' from public.comments
              where id = '31000000-0000-0000-0000-0000000000c1'),
            'a new comment is dated now, whatever the client sends');
select t.ok((select count(*) = 50 from public.comments where author_id = '00000000-0000-0000-0000-0000000000c1'),
            '50 comments in a day are fine');
select t.limited($$insert into public.comments (recipe_id, body) values ('10000000-0000-0000-0000-000000000002', 'Troppi')$$,
                 'comments', 'the 51st comment in 24 hours is refused');
update public.comments set created_at = '2000-01-01'
 where author_id = '00000000-0000-0000-0000-0000000000c1';
select t.ok((select bool_and(created_at > now() - interval '1 minute') from public.comments
              where author_id = '00000000-0000-0000-0000-0000000000c1'),
            'members cannot back-date their comments');
select t.limited($$insert into public.comments (recipe_id, body) values ('10000000-0000-0000-0000-000000000002', 'Troppi')$$,
                 'comments', 'still refused after trying to back-date');
do $$ begin
  for i in 1..20 loop
    insert into public.reports (kind, target_id, reason)
    values ('comment', ('32000000-0000-0000-0000-0000000000' || lpad(i::text, 2, '0'))::uuid, 'spam');
  end loop;
end $$;
select t.limited($$insert into public.reports (kind, target_id, reason)
                   values ('comment', '32000000-0000-0000-0000-000000000021', 'spam')$$,
                 'reports', 'the 21st report in 24 hours is refused');
select t.limited($$insert into public.recipe_reports (recipe_id) values ('10000000-0000-0000-0000-000000000002')$$,
                 'reports', 'old app reports count too');
reset role;
select t.ok((select count(*) = 20 from public.reports where reporter_id = '00000000-0000-0000-0000-0000000000c1')
            and (select count(*) = 20 from net.sent),
            'the refused reports are not stored or emailed');
-- Feedback: each message is an email to the maker, so 10 a day.
delete from net.sent;
set role authenticated;
select t.login('00000000-0000-0000-0000-0000000000c1');
do $$ begin
  for i in 1..10 loop insert into public.feedback (body) values ('Idea ' || i); end loop;
end $$;
select t.limited($$insert into public.feedback (body) values ('Undicesima idea')$$,
                 'feedback', 'the 11th feedback message in 24 hours is refused');
reset role;
select t.ok((select count(*) = 10 from public.feedback where user_id = '00000000-0000-0000-0000-0000000000c1')
            and (select count(*) = 10 from net.sent),
            'the refused feedback is not stored or emailed');
update public.recipes set created_at = now() - interval '25 hours'
 where author_id = '00000000-0000-0000-0000-0000000000c1';
update public.comments set created_at = now() - interval '25 hours'
 where author_id = '00000000-0000-0000-0000-0000000000c1';
update public.reports set created_at = now() - interval '25 hours'
 where reporter_id = '00000000-0000-0000-0000-0000000000c1';
update public.feedback set created_at = now() - interval '25 hours'
 where user_id = '00000000-0000-0000-0000-0000000000c1';
set role authenticated;
select t.login('00000000-0000-0000-0000-0000000000c1');
insert into public.feedback (body) values ('Il giorno dopo');
insert into public.recipes (title) values ('Il giorno dopo');
insert into public.comments (recipe_id, body) values ('10000000-0000-0000-0000-000000000002', 'Il giorno dopo');
insert into public.reports (kind, target_id, reason)
values ('comment', '32000000-0000-0000-0000-000000000021', 'spam');
select t.ok(true, 'rows older than 24 hours do not count');
select t.login('00000000-0000-0000-0000-00000000000a');
insert into public.recipes (title) values ('Alice non è limitata da Busy');
select t.ok(true, 'limits are per member');
reset role;
delete from public.recipes where author_id = '00000000-0000-0000-0000-0000000000c1';
delete from net.sent;

-- Delete account ----------------------------------------------------------------
-- Hana (e9) was invited (her address is on the invite list, written differently)
-- and has a recipe, a comment, a follow, a report, feedback, a translation and a
-- hidden profile; Alice made a variation of Hana's recipe. Zoe is invited too.
reset role;
select set_config('request.jwt.claims', '{}', false);
insert into private.allowed_emails (email, name) values (' Hana@Example.com ', 'Hana'), ('zoe@example.com', 'Zoe');
insert into auth.users (id, email, raw_user_meta_data, email_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000e9', 'hana@example.com', '{"display_name":"Hana"}', now());
insert into public.recipes (id, title, author_id)
values ('30000000-0000-0000-0000-0000000000e9', 'Ricetta di Hana', '00000000-0000-0000-0000-0000000000e9');
insert into public.recipes (id, title, author_id, parent_recipe_id)
values ('30000000-0000-0000-0000-0000000000ea', 'Variante di Alice', '00000000-0000-0000-0000-00000000000a',
        '30000000-0000-0000-0000-0000000000e9');
insert into public.recipe_translations (recipe_id, language, source_fingerprint, source_language, description)
values ('30000000-0000-0000-0000-0000000000e9', 'en', 'abc', 'it', 'Hana''s dish');
insert into private.hidden_profiles (id, display_name, bio)
values ('00000000-0000-0000-0000-0000000000e9', 'Hana', 'ciao');
set role authenticated;
select t.login('00000000-0000-0000-0000-0000000000e9');
insert into public.comments (recipe_id, body) values ('10000000-0000-0000-0000-000000000002', 'Commento di Hana');
insert into public.follows (followee_id) values ('00000000-0000-0000-0000-00000000000a');
insert into public.reports (kind, target_id, reason)
values ('recipe', '10000000-0000-0000-0000-000000000002', 'spam');
insert into public.feedback (body) values ('Addio, e grazie.');
select public.delete_my_account();
reset role;
select t.ok(not exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000e9'),
            'deleting my account removes the user');
select t.ok(not exists (select 1 from public.profiles where id = '00000000-0000-0000-0000-0000000000e9'),
            '... the profile');
select t.ok(not exists (select 1 from public.recipes where author_id = '00000000-0000-0000-0000-0000000000e9'),
            '... the recipes');
select t.ok(not exists (select 1 from public.comments where author_id = '00000000-0000-0000-0000-0000000000e9'),
            '... the comments');
select t.ok(not exists (select 1 from public.follows where follower_id = '00000000-0000-0000-0000-0000000000e9'),
            '... the follows');
select t.ok(not exists (select 1 from public.reports where reporter_id = '00000000-0000-0000-0000-0000000000e9'),
            '... the reports');
select t.ok(not exists (select 1 from public.feedback where user_id = '00000000-0000-0000-0000-0000000000e9'),
            '... the feedback');
select t.ok(not exists (select 1 from public.recipe_translations where recipe_id = '30000000-0000-0000-0000-0000000000e9'),
            '... the translations');
select t.ok(not exists (select 1 from private.hidden_profiles where id = '00000000-0000-0000-0000-0000000000e9'),
            '... the hidden-name copy');
select t.ok(not exists (select 1 from private.allowed_emails where lower(btrim(email)) = 'hana@example.com'),
            '... and her address on the invite list');
select t.ok(exists (select 1 from private.allowed_emails where email = 'zoe@example.com'),
            'other invited addresses stay');
delete from private.allowed_emails where email = 'zoe@example.com';
select t.ok((select parent_recipe_id is null and author_id = '00000000-0000-0000-0000-00000000000a'
               from public.recipes where id = '30000000-0000-0000-0000-0000000000ea'),
            'Alice''s variation stays hers, no longer linked to the deleted original');
delete from net.sent;

-- Opening day -------------------------------------------------------------------
-- Names nobody chose become the placeholder, so no email-like name is left.
reset role;
select set_config('request.jwt.claims', '{}', false);
insert into auth.users (id, email, raw_user_meta_data, email_confirmed_at) values
  ('00000000-0000-0000-0000-0000000000a3', 'pina@example.com', '{"display_name":"Pina"}', now()),
  ('00000000-0000-0000-0000-0000000000a4', 'gino@example.com', '{"display_name":"Zio Gino"}', now()),
  ('00000000-0000-0000-0000-0000000000a5', 'rosa@example.com', '{"display_name":"Rosa"}', null);
update public.profiles set display_name = 'pina', name_chosen = false
 where id = '00000000-0000-0000-0000-0000000000a3';
update public.profiles set display_name = 'rosa', name_chosen = false
 where id = '00000000-0000-0000-0000-0000000000a5';
select private.replace_unchosen_names();
select t.ok((select display_name = 'Cook' and not name_chosen from public.profiles
              where id = '00000000-0000-0000-0000-0000000000a3'),
            'opening day: a confirmed unchosen name becomes Cook');
select t.ok((select display_name = 'Cook' from public.profiles
              where id = '00000000-0000-0000-0000-0000000000a5'),
            '... also an unconfirmed one');
select t.ok((select display_name = 'Zio Gino' and name_chosen from public.profiles
              where id = '00000000-0000-0000-0000-0000000000a4'),
            '... a chosen name is untouched');
select t.ok(not exists (select 1 from public.profiles where not name_chosen and display_name <> 'Cook'),
            '... no unchosen name is left');
select t.ok(not has_function_privilege('authenticated', 'private.replace_unchosen_names()', 'execute'),
            '... members cannot run it');
delete from auth.users where id in ('00000000-0000-0000-0000-0000000000a3',
  '00000000-0000-0000-0000-0000000000a4', '00000000-0000-0000-0000-0000000000a5');
delete from net.sent;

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
select t.fails($$select * from private.allowed_emails$$, 'anon cannot read the invite list');
select t.fails($$select * from private.chosen_passwords$$, 'anon cannot read the chosen passwords list');
select t.fails($$select private.before_user_created('{}')$$, 'anon cannot call the hook');
select t.fails($$insert into public.feedback (body) values ('hi')$$, 'anon cannot send feedback');
select t.fails($$insert into public.recipe_reports (recipe_id) values ('10000000-0000-0000-0000-000000000002')$$,
               'anon cannot report');
select t.fails($$select * from public.follows$$, 'anon cannot read follows');
select t.fails($$select public.following_recipes()$$, 'anon cannot call following_recipes');
select t.fails($$select public.list_people()$$, 'anon cannot call list_people');
select t.fails($$select public.suggest_cooks()$$, 'anon cannot call suggest_cooks');
select t.fails($$select public.friends_have_recipes()$$, 'anon cannot call friends_have_recipes');
select t.fails($$select * from public.reports$$, 'anon cannot read reports');
select t.fails($$select public.delete_my_account()$$, 'anon cannot delete an account');
select t.fails($$insert into public.reports (kind, target_id, reason)
                 values ('profile', '00000000-0000-0000-0000-00000000000a', 'spam')$$, 'anon cannot report');
select t.fails($$select * from private.hidden_profiles$$, 'anon cannot read the hidden names');
select t.ok((select kind = 'recipe' and author_name = 'Alice' and not hidden
               from public.moderation_report(:'recipe_token')),
            'anon can open the moderation page with a token');
select public.moderate(:'recipe_token', 'hide', 'illegal');
select t.raises($$select * from public.moderation_report(gen_random_uuid()::text)$$, 'bad_token',
                'anon with an unknown token learns nothing');
select t.raises($$select * from public.moderation_report('junk')$$, 'bad_token',
                'anon with a junk token learns nothing');
reset role;
select t.ok((select hidden_reason = 'illegal' and hidden_at is not null from public.recipes
              where id = '30000000-0000-0000-0000-000000000001')
            and (select resolved_at is not null from public.reports where token = :'recipe_token'),
            'anon can hide with a token');
set role anon;
select public.moderate(:'recipe_token', 'unhide');
reset role;
select t.ok((select hidden_at is null and hidden_reason is null from public.recipes
              where id = '30000000-0000-0000-0000-000000000001'),
            'anon can show it again with the same token');

reset role;
\echo ALL RLS TESTS PASSED
