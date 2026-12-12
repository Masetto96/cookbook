# Recipes tab and people-only Friends Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Favorites becomes a Recipes tab (my favorites, and my friends' recipes ranked For you or Newest), and the Friends tab shows only people: my friends and the cooks I might like.

**Architecture:** One migration gives `following_recipes` a `sort` argument (null keeps old APKs exactly as today; given, it ranks and falls back to everyone's recipes) and adds `friends_have_recipes()`. The app threads `sort` through `Repository` and `RecipePager`; a new `RecipesScreen` (own file) replaces `FavoritesScreen`; `FriendsRecipesScreen` loses its recipes and gains the suggestions pulled out of `PeopleScreen`, which keeps only Everyone.

**Tech Stack:** Supabase Postgres (SQL migration, `supabase/tests/rls_test.sql`), Flutter, flutter_test, go_router, shared_preferences, gen-l10n (en template; it, es, fr).

**Spec:** `docs/superpowers/specs/2026-12-12-recipes-tab-design.md`

**Branch:** `feature/recipes-tab` from `develop`.

## Global Constraints

- Old APKs call `following_recipes(kind, page_size, page)` by name: that call must return exactly today's rows (friends only, kind filter, newest first, never the fallback).
- Migrations are applied on release, not by hand. New file: `supabase/migrations/20261212000017_recipes_tab.sql`.
- Strings in all four ARBs, gender-neutral (it `*`, es `-e`, fr `·`), French uses tu. After any `.arb` edit run `flutter gen-l10n` in `app/` before analyze or test.
- Tab label: en "Recipes", it "Ricette", es "Recetas", fr "Recettes".
- Defaults: Favorites opens on Savoury (spread and phone); From friends opens on For you; the phone opens on From friends. Only For you / Newest is remembered (SharedPreferences key `recipes_sort`, values `for_you` / `newest`).
- Every tap target stays 48 px (`touch_targets_test.dart`), large text still fits (`large_text_test.dart`).
- SQL tests run on a throwaway `postgres:16` container: `docker run -d --rm --name cookbook-rls-pg -e POSTGRES_PASSWORD=pg -p 127.0.0.1:54399:5432 postgres:16`, then `PGHOST=127.0.0.1 PGPORT=54399 PGUSER=postgres PGPASSWORD=pg supabase/tests/run_local_tests.sh`, then `docker stop cookbook-rls-pg`.

## Review Focus

1. **Old APK, friends with no recipes:** the three-argument call returns nothing, never strangers' recipes. Test in Task 1.
2. **Switching For you ↔ Newest after scrolling:** the list starts again in the new order; no page of the old order is mixed in. Test in Task 3.
3. **Name filter with the Savoury / Sweet switch:** the filter line appears from `kFilterFrom` favorites counted across both kinds (my call: as today), and narrows only the chosen kind. Test in Task 3.
4. **Following someone while on the fallback:** after a follow, Recipes reloads and the "everyone" note goes away once that person has recipes. Test in Task 3.
5. **Changing my tastes while Recipes is open:** For you reloads in the new order. Test in Task 3.

---

### Task 1: `following_recipes` with a sort, and `friends_have_recipes`

**Files:**
- Create: `supabase/migrations/20261212000017_recipes_tab.sql`
- Test: `supabase/tests/rls_test.sql` (new block at the end of the tags section, after the `suggest_cooks` tests, logged in as Gina `…d3`, who has tastes `vegetarian, crowd` by then)

**Interfaces:**
- Produces: `public.following_recipes(kind text default null, page_size integer default 20, page integer default 0, sort text default null) returns setof public.recipe_cards`
- Produces: `public.friends_have_recipes() returns boolean`: whether anyone I follow has at least one recipe.

- [ ] **Step 1: Write the failing tests** (fixture-independent: they compute expectations from the tables)

```sql
-- Recipes tab ----------------------------------------------------------------
select t.login('00000000-0000-0000-0000-0000000000d3');
delete from public.follows;  -- Gina follows nobody
select t.ok((select count(*) = 0 from public.following_recipes()), 'old call, following nobody: nothing');
select t.ok(not public.friends_have_recipes(), 'friends_have_recipes: following nobody');
select t.ok((select count(*) = (select count(*) from public.recipes where author_id <> '00000000-0000-0000-0000-0000000000d3')
                    and bool_and(author_id <> '00000000-0000-0000-0000-0000000000d3')
               from public.following_recipes(null, 50, 0, 'newest')),
            'following nobody: everyone''s recipes but mine');
-- follow someone with no recipes (a profile created for this test)
--   → old call: 0 rows; new call: everyone's; friends_have_recipes() false
-- follow Dora (has recipes)
--   → new call: only Dora's; friends_have_recipes() true
select t.ok((select bool_and(created_at >= lead_at or lead_at is null) from
              (select created_at, lead(created_at) over (order by n) as lead_at
                 from (select created_at, row_number() over () as n
                         from public.following_recipes(null, 50, 0, 'newest')) s) s2),
            'newest: newest first');
-- for_you: scores never rise down the list; within a score, newest first.
--   score = cardinality(array(select x from unnest(tags) x where x = any(<my taste_tags>)))
-- for_you with no tastes (set Gina's taste_tags to '{}' temporarily): same ids, same order as 'newest'
-- paging: for page in 0..n with page_size 1, 'for_you' → count(distinct id) = count(*) = total
-- an unknown sort ('oldest') returns the same as 'newest'
-- kind still filters on the old call: following_recipes('sweet') all sweet
```

Write the commented cases as `t.ok` assertions in the same style.

- [ ] **Step 2:** Run the SQL tests (Global Constraints). Expected: FAIL at `friends_have_recipes` (function does not exist).
- [ ] **Step 3: Write the migration.** Drop `public.following_recipes(text, integer, integer)`; create the four-argument function (`language sql stable security invoker set search_path = ''`, page size clamped to 1..50 as today). Rows:
  - `sort is null`: today's body unchanged.
  - otherwise: my friends' recipes if `friends_have_recipes()`, else every recipe whose `author_id <> auth.uid()`; `kind` filter still applies.
  - Order: `for_you` → score desc, `created_at desc`, `id`; anything else → `created_at desc`, `id`. Score as in Step 1, using my `profiles.taste_tags`.
  Create `friends_have_recipes()` (same attributes). For both: `revoke execute … from public, anon; grant execute … to authenticated;`. Header comment says why `sort` null exists (old APKs).
- [ ] **Step 4:** Run the SQL tests. Expected: all `ok`, ending without `FAIL`.
- [ ] **Step 5: Commit** `git add supabase && git commit -m "following_recipes: For you or Newest, and everyone's when friends have none"`

### Task 2: Sort through the repository and the pager

**Files:**
- Modify: `app/lib/data/models.dart` (next to `RecipeKind`)
- Modify: `app/lib/data/repository.dart:85-95`
- Modify: `app/lib/ui/recipe_list.dart:144-190` (`RecipePager`)
- Modify: `app/test/helpers/fake_repository.dart:361-365`
- Test: `app/test/repository_order_test.dart` (its MockClient style), `app/test/search_tags_test.dart` (pager tests live there)

**Interfaces:**
- Produces: `abstract final class RecipeSort { static const forYou = 'for_you'; static const newest = 'newest'; }`
- Produces: `Repository.followingRecipes({String? kind, int page = 0, String? sort})`: passes `sort` to the RPC (omitted when null).
- Produces: `Repository.friendsHaveRecipes() → Future<bool>` (RPC `friends_have_recipes`).
- Produces: `RecipePager({…, this.sort})` with mutable `String? sort`; `following: true` passes it on.
- Produces (fake): `FakeRepository.followingRecipes` mirrors the database: with `sort` null exactly as today; with `sort` given, friends' cards, or everyone's but mine when none of `follows` has a card; `for_you` stable-sorts by the number of the card's tags in `myTastes`, most first. `friendsHaveRecipes()` likewise. `final askedSorts = <String?>[]` records each call's `sort`.

- [ ] **Step 1: Write the failing tests**
  - repository: `followingRecipes(sort: RecipeSort.forYou)` posts to `rpc/following_recipes` with body `{'kind': null, 'page_size': 20, 'page': 0, 'sort': 'for_you'}`; without `sort` the body has no `sort` key (old shape).
  - pager: `RecipePager(following: true, sort: RecipeSort.newest)` → after `loadMore`, `repo.askedSorts.last == 'newest'`; set `sort = RecipeSort.forYou`, `reset()` → `askedSorts.last == 'for_you'`.
  - fake: `repo.follows.clear()` → `followingRecipes(sort: 'newest')` contains no card with `authorId == 'u1'` and `friendsHaveRecipes()` is false; `myTastes = ['vegetarian']`, `follows = {'u3','u4'}` → the first two ids of `for_you` are, as a set, `{'r2','r9'}` (the only vegetarian ones).
- [ ] **Step 2:** `cd app && flutter test test/repository_order_test.dart test/search_tags_test.dart` → FAIL (`sort` not a parameter).
- [ ] **Step 3:** Implement the interfaces above.
- [ ] **Step 4:** Same command → PASS; then `flutter test` → all pass (Friends tab still uses `sort` null).
- [ ] **Step 5: Commit** `git add app/lib app/test && git commit -m "Recipes: the sort goes from the pager to the database"`

### Task 3: The Recipes tab

**Files:**
- Create: `app/lib/ui/recipes_screen.dart` (`RecipesScreen`; `FavoritesScreen` and its state move here from `home_screen.dart:871-960` and are rewritten)
- Modify: `app/lib/router.dart:67-73` (`/recipes` real route; `/favorites` → redirect to `/recipes`)
- Modify: `app/lib/ui/notebook_shell.dart` (`NotebookTab.favorites` → `NotebookTab.recipes`, `tabFor('/recipes')`, `_open`, labels at ~581 and ~660 to `l.tabRecipes`, phone icon `Icons.menu_book_outlined`→ pick one not used by my tab while loading, e.g. `Icons.restaurant_menu`)
- Modify: `app/lib/l10n/app_{en,it,es,fr}.arb`
- Test: create `app/test/recipes_tab_test.dart`; update `test/list_filter_test.dart` (Favorites group → `/recipes`, Savoury/Sweet switch instead of two pages), `test/shell_test.dart` (labels 'Favorites' → 'Recipes'), `test/notebook_test.dart:31,59`, `test/large_text_test.dart:87`, `test/touch_targets_test.dart:24` (`/favorites` → `/recipes`)

**Interfaces:**
- Consumes: `RecipeSort`, `RecipePager.sort`, `Repository.friendsHaveRecipes()` (Task 2).
- Produces: `RecipesScreen` (route `/recipes`), `NotebookTab.recipes`.
- New strings (en; translate per Global Constraints): `tabRecipes` "Recipes"; `fromFriends` "From friends"; `sortForYou` "For you"; `sortNewest` "Newest"; `fromEveryoneNote` "You don't follow anyone with recipes yet, so here's what everyone is cooking."; `noFavoritesSavoury` "No savoury favorites yet."; `noFavoritesSweet` "No sweet favorites yet."; `nobodyElseCooks` "Nobody else has written a recipe yet." Reuse `tabSaved` ("Favorites") for the heading and the phone switch.

Layout (spec, "Recipes tab"): spread — left: `PageTitle(tabRecipes)`, `SectionHeading(tabSaved)`, `WordChoice` Savoury/Sweet, `ListFilter` (from `kFilterFrom` favorites in all), that kind's lines; right: level with the left, `SectionHeading(fromFriends)`, `WordChoice` For you/Newest, the fallback note when `friendsHaveRecipes()` is false and the list is not empty (tap → `context.go('/friends')`), recipe lines with `onNearEnd: loadMore`. Phone: title, `WordChoice` Favorites/From friends (opens on From friends), then the chosen list's switch and lines. Reload favorites on `recipesChanged`; reload the friends list and `friendsHaveRecipes` on `recipesChanged`, `followsChanged` and `myProfile`. The sort is read from SharedPreferences before the first `loadMore` and written on change.

- [ ] **Step 1: Write the failing tests** in `recipes_tab_test.dart` (setup like `follow_test.dart`: `FakeRepository`, `SharedPreferences.setMockInitialValues({})`, `pumpNotebook`):
  - `wide: Favorites opens on Savoury, Sweet shows only sweet` — at `/recipes`: 'Pizza del venerdì' shown, 'Tiramisù della zia Carla' not; tap 'Sweet' → the reverse.
  - `wide: From friends opens on For you` — `askedSorts.first == 'for_you'`; 'For you' is the selected word; tap 'Newest' → `askedSorts.last == 'newest'`.
  - `phone: opens on From friends; Favorites shows Savoury / Sweet` — size 390×844: 'For you' visible, 'Savoury' not; tap 'Favorites' → 'Savoury' visible, 'For you' not.
  - `the order is remembered` — tap 'Newest'; `SharedPreferences.getInstance()` has `recipes_sort == 'newest'`; pump a new notebook → `askedSorts.last == 'newest'`.
  - `switching order starts the list again` — `repo.myTastes = ['fish']` (so the two orders differ), tap 'Newest' → the shown friend lines equal `followingRecipes(sort: 'newest')` exactly, nothing left from For you.
  - `following nobody: everyone's recipes, with the note` — `repo.follows.clear()` → `fromEveryoneNote` text shown, no card by 'u1'; tap the note → location `/friends`.
  - `a follow from elsewhere takes the note away` — after the previous, `repo.follows.add('u2')`, `followsChanged.value++`, pump → note gone, only u2's recipes.
  - `new tastes reorder For you` — `repo.myTastes = ['fish']`, `myProfile.value = await repo.profile('u1')` → 'Branzino al forno' is the first friend line.
  - `nobody else has recipes: the note` — a fake whose `cards` are all mine (subclass overriding `followingRecipes` to return `[]` and `friendsHaveRecipes` false) → `nobodyElseCooks` shown, no `fromEveryoneNote`.
  - `the name filter counts both kinds, narrows the chosen one` — 13 favorites split across kinds (`extraCard`), filter line shown; type a sweet title while on Savoury → `noFilterResults` note.
  - `an old /favorites link opens Recipes` — `pumpNotebook(location: '/favorites')` → `find.byType(RecipesScreen)` found, open tab 'Recipes'.
  - `the words are in all four languages` — like `friends_search_test.dart:192`, for the new keys.
- [ ] **Step 2:** `flutter gen-l10n && flutter test test/recipes_tab_test.dart` → FAIL (`RecipesScreen` not found).
- [ ] **Step 3:** Implement: strings, `recipes_screen.dart`, router, shell; delete `FavoritesScreen` from `home_screen.dart`.
- [ ] **Step 4:** Update the existing tests listed under Files; `flutter analyze && flutter test` → no issues, all pass.
- [ ] **Step 5: Commit** `git commit -m "Recipes: favorites and friends' recipes in one tab"` (all files above).

### Task 4: Friends shows people; `/people` shows everyone

**Files:**
- Create: `app/lib/ui/cook_suggestions.dart` (`CookSuggestions`, from `_PeopleScreenState._suggested`, `_reason`, the no-tastes note, `_followButton`)
- Modify: `app/lib/ui/home_screen.dart` (`FriendsRecipesScreen` ~222-400 → people only; delete `_FindPeopleLink`, `_FindPeopleButton`; `PeopleScreen` → Everyone only)
- Modify: `app/lib/l10n/app_{en,it,es,fr}.arb`
- Test: `app/test/follow_test.dart` (Friends tests 61-176 and People group 217-313), `app/test/friends_search_test.dart` (drop "the recipes stay" expectations), `app/test/shell_test.dart:275-292` (Find people link test goes)

**Interfaces:**
- Produces: `CookSuggestions({Key? key})`: a `Column` of `PageTitle(cooksYouMightLike)`, the no-tastes note (tap → `/me`), up to 10 rows with reason and follow button, then `"${l.everyone} ›"` as a two-line `PaperTap` (like `_SeeAllFriends`) pushing `/people`. Loads `suggestCooks()` and `listPeople()` itself; reloads suggestions on `myProfile` and `recipesChanged`, follow state on `followsChanged` (suggestions are not reloaded on a follow, as today).
- New string: `friendsNobodyYet` "Follow a few cooks to see their recipes under Recipes." Remove keys no longer used anywhere in `lib/` (check each with `grep -rn "l\.<key>\b" lib`): `findPeople`, `recipesNoFriends`, `noFriendRecipes`, `noFriendRecipesSavoury`, `noFriendRecipesSweet`, and any others the grep finds unused.

Layout (spec, "Friends tab"): spread — left: title, friend search, all friends (or `friendsNobodyYet`); right: `CookSuggestions`, at `Gap(3)`. Phone: title, search, first 3 friends + "See all N people ›" (or `friendsNobodyYet`), `Gap()`, `CookSuggestions`. `PeopleScreen`: `PageTitle(everyone)` and the alphabetical list with follow buttons, on one page (phone) or flowing left then right is the builder's choice; keep it on the left page with the right blank if simplest.

- [ ] **Step 1: Write the failing tests** (rewrite the follow_test cases in place):
  - `$name: Friends lists my friends and cooks I might like, no recipes` — `/friends`: 'Giulia Rossi', 'Nonna Lia' and 'Cooks you might like' shown; 'Tiramisù della zia Carla' not; no 'Savoury' word.
  - `wide: suggestions on the right page` — the 'Cooks you might like' title's dx > page middle.
  - `with my tastes, each suggestion says why` — moved from the People group, now at `/friends`.
  - `following nobody: the note, then the suggestions` — `repo.follows.clear()`: `friendsNobodyYet` shown above 'Cooks you might like'; `find.text('Find people')` finds nothing.
  - `Everyone › opens the list of everyone` — tap → top location `/people`; there 'Everyone' title and every other cook with a follow button; 'Cooks you might like' not shown.
  - `a follow from a suggestion adds a friend and the suggestion stays, hugging` — tap Follow on 'Marco Bianchi' → he appears in the friend rows, his suggestion row still there with the hug.
  - `the old /recipes link no longer opens Friends` — replaces `follow_test.dart:176`: `/recipes` opens `RecipesScreen`.
  - `the words are in all four languages` for `friendsNobodyYet`.
- [ ] **Step 2:** `flutter gen-l10n && flutter test test/follow_test.dart` → FAIL.
- [ ] **Step 3:** Implement `CookSuggestions`, the Friends and People changes, strings; remove the unused keys and widgets.
- [ ] **Step 4:** `flutter analyze && flutter test` → no issues, all pass (including `touch_targets_test`, `large_text_test`, `screen_reader_test`, `l10n_test`).
- [ ] **Step 5: Commit** `git commit -m "Friends: the people I follow and cooks I might like; Everyone behind a link"` (all files above).

### Task 5: Check the whole thing

- [ ] **Step 1:** SQL tests again (Global Constraints) → all `ok`.
- [ ] **Step 2:** `cd app && flutter analyze && flutter test` → no issues, all pass.
- [ ] **Step 3:** Run the app on the web at a wide window and at 390 px wide (the `run` skill): Recipes opens on From friends (phone) / both pages (wide); switches behave as in the spec; Friends shows suggestions; `/favorites` lands on Recipes. Report what was seen; fix anything off in the task it belongs to.
