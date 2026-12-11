# Search my friends Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A search field on the Friends tab that narrows the people I follow by name as I type, shown only past 3 friends.

**Architecture:** Reuse the existing "Find by name" filter: `ListFilter` (gains an optional hint) and the accent folding in `recipe_list.dart` (gains `filterPeople`). `FriendsRecipesScreen` filters its already-loaded `_friends` locally; no repository change.

**Tech Stack:** Flutter, flutter_test, gen-l10n ARB files (en template; it, es, fr).

**Spec:** `docs/superpowers/specs/2026-12-11-friends-search-design.md`

## Global Constraints

- Shown only when I follow more than 3 people (`_phoneFriends`), on phone and spread alike; not autofocused.
- Matching is local, ignores case and accents, on display name or username; recipes are unaffected.
- Strings in all four ARBs, gender-neutral, French uses tu:
  - `friendsFilterHint`: "Search friends" / "Busca entre tus amistades" / "Cherche parmi tes ami·es" / "Cerca tra le amicizie"
  - `friendsNoMatch` (placeholder `query`, String): "No friends match “{query}”" / "Ninguna amistad coincide con «{query}»" / "Aucun·e ami·e ne correspond à « {query} »" / "Nessuna amicizia corrisponde a «{query}»"
- Builder's call (deviates from the spec's "left to the builder"): **no × button**, to match the existing "Find by name" fields on My recipes, Saved and profiles.

## Review Focus

1. Unfollowing down to 3 friends while text is typed: the field disappears, so the filter must clear, or friends stay hidden behind an invisible filter (same rule as Saved: "A short list has no filter line"). Test in Task 2.
2. A follow change while filtering: the typed text stays and applies to the reloaded list. Test in Task 2.
3. Several words, any order ("rossi giulia"), like the recipe filter. Test in Task 1.
4. Whitespace-only text is no filter: phone stays at 3 + "See all". Test in Task 2.
5. A query with no match on a phone shows the note and no "See all". Test in Task 2.

---

### Task 1: `filterPeople` and a hint for `ListFilter`

**Files:**
- Modify: `app/lib/ui/recipe_list.dart` (next to `filterRecipes`, ~line 258; `ListFilter`, ~line 264)
- Test: `app/test/list_filter_test.dart`

**Interfaces:**
- Produces: `List<PersonResult> filterPeople(Iterable<PersonResult> people, String query)`: those whose display name or username contain every word of `query` (folded with `_filterWords`), in order; a blank query returns all.
- Produces: `ListFilter({Key? key, required TextEditingController controller, required ValueChanged<String> onChanged, String? hint})`: `hint` defaults to `l.filterHint`.

- [ ] **Step 1: Write the failing tests** in a new `group('filterPeople', ...)` in `list_filter_test.dart`, with a helper `PersonResult _p(String name, [String username = 'x'])` (`id: name`, `recipeCount: 0`):
  - blank or spaces → all, in order
  - `'lucia'` matches `_p('Lúcia')`; `'LÚ'` matches `_p('Lucia')`
  - `'nonnalia'` matches `_p('Nonna Lia', 'nonnalia')` (username)
  - `'rossi giulia'` matches `_p('Giulia Rossi')`; `'giulia marco'` does not
  - `filterPeople([_p('Giulia Rossi'), _p('Nonna Lia'), _p('Anna')], 'lia')` → names `['Giulia Rossi', 'Nonna Lia']`
- [ ] **Step 2:** `cd app && flutter test test/list_filter_test.dart` → FAIL (`filterPeople` not defined).
- [ ] **Step 3:** Implement `filterPeople` (match text: `foldForFilter('${p.displayName} ${p.username}')`) and the `hint` parameter.
- [ ] **Step 4:** `flutter test test/list_filter_test.dart` → PASS.
- [ ] **Step 5: Commit** `git add app/lib/ui/recipe_list.dart app/test/list_filter_test.dart && git commit -m "filterPeople: find people by name, like recipes"`

### Task 2: The field on the Friends tab

**Files:**
- Modify: `app/lib/l10n/app_{en,it,es,fr}.arb` (after `friendsSeeAll`), regenerated `app/lib/l10n/app_localizations*.dart`
- Modify: `app/lib/ui/home_screen.dart` (`_FriendsRecipesScreenState`, ~lines 227-355)
- Test: create `app/test/friends_search_test.dart` (setup copied from `follow_test.dart`: `FakeRepository`, `pumpNotebook`, `repo.follows.addAll(['u4', 'u5'])` for 4 friends)

**Interfaces:**
- Consumes: `filterPeople`, `ListFilter(hint:)` from Task 1.
- Field key: `ValueKey('friends-filter')`.

- [ ] **Step 1: Write the failing tests** (`_type(tester, text)` enters text into the `EditableText` under the key and `pumpAndSettle`s):
  - `'two friends: no search field'` (phone and wide): `find.byKey(friends-filter)` findsNothing.
  - `'phone: four friends, the field is under the title, above the friends'`: present; its top ≥ `PageTitle` bottom and its bottom ≤ first `PersonRow` top; hint `'Search friends'` shown; 3 `PersonRow`s and `'See all 4 people ›'`.
  - `'phone: typing narrows the friends, past the first three'`: `_type('a')` → 4 `PersonRow`s, no `See all`; `_type('giu')` → only Giulia Rossi; `_type('nonnalia')` → only Nonna Lia; `_type('')` → 3 rows and `See all` again; `_type('   ')` → 3 rows and `See all`.
  - `'phone: no match says so, recipes stay'`: `_type('zz')` → `'No friends match “zz”'`, no `PersonRow`, no `See all`; `'Branzino al forno'` still found.
  - `'wide: typing narrows the left page only'`: `_type('marco')` → one `PersonRow` (Marco Bianchi); `'Branzino al forno'` still on the right.
  - `'the filter stays through a reload'`: phone, 4 friends (the fake has only 4 other people), `_type('giu')`, then `followsChanged.value++; pumpAndSettle` → the field still holds `'giu'` and only Giulia Rossi shows.
  - `'dropping to three friends clears the hidden filter'`: 4 friends, `_type('marco')`, then `repo.follows.remove('u4'); followsChanged.value++; pumpAndSettle` → no field, 3 `PersonRow`s (Giulia, Nonna Lia, Anna).
  - `'the words are in all four languages'`: for it/es/fr, `lookupAppLocalizations(Locale(code)).friendsFilterHint` equals the spec's string and `friendsNoMatch('x')` contains `x`.
- [ ] **Step 2:** `cd app && flutter test test/friends_search_test.dart` → FAIL.
- [ ] **Step 3:** Add the two ARB keys (with `@friendsNoMatch` placeholder metadata in en), run `flutter gen-l10n`. In the state: a `_filter` `TextEditingController` (disposed); in `_loadFriends`, after setting `_friends`, `if (friends.length <= _phoneFriends) _filter.clear();`. In `build`: `shown = filterPeople(_friends, _filter.text)`, `filtering = _filter.text.trim().isNotEmpty`, and when `_friends.length > _phoneFriends` the `ListFilter(key: ValueKey('friends-filter'), hint: l.friendsFilterHint, ...)` right after `PageTitle` on both layouts. Phone rows: `filtering ? shown : shown.take(_phoneFriends)`; "See all" only when not filtering; `PencilNote(l.friendsNoMatch(_filter.text.trim()))` when filtering and `shown` is empty. Wide left page lists `shown`, same note. Raise the right page's leading `Gap(3)` by the field's height only if the existing wide test's "level with the first friend" intent needs it. Leave it at 3 otherwise; no test pins it.
- [ ] **Step 4:** `flutter test test/friends_search_test.dart` → PASS; then `flutter test` (all) → PASS, and `flutter analyze` → no issues.
- [ ] **Step 5: Commit** the ARBs, generated l10n, `home_screen.dart`, the new test, spec and this plan: `git commit -m "Friends: search the people I follow by name"`.

### Task 3: Push to develop

- [ ] `git fetch` and rebase the work on `origin/develop` (another session commits there), rerun `flutter test`, then `git push origin HEAD:develop`.
