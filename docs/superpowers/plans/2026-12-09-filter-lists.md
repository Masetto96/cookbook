# Filter long lists (Favorites, someone's page) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** When the Favorites tab or the Recipes section of someone's page (`/me`, `/user/:id`) holds more than 12 recipes, show a "Find by name" line that narrows the list as you type.

**Architecture:** Both lists are already loaded whole (`favoriteRecipes()`, `recipesBy()`), so the filter runs on the phone with no new query. A pure matcher and a small field widget live in `app/lib/ui/recipe_list.dart` next to `recipeLines`. Each screen keeps a `TextEditingController` and filters its list at build time.

**Tech Stack:** Flutter (`material_ui`), go_router, flutter_test, ARB localisation (en, it, es, fr).

**Spec:** None written. The decisions agreed in chat on 2026-12-09 are listed under Global Constraints.

## Global Constraints

- The field is shown only when the **unfiltered** list has more than 12 recipes (`kFilterFrom = 13`). At 12 or fewer, the page looks exactly as it does today.
- Matching looks at **title and description only** (the cards hold no ingredients). It ignores case and accents: "tiramisu" finds "Tiramisù". Every word typed must appear (in any order); surrounding spaces are ignored.
- Filtering is local and instant: no debounce, no network, no `autofocus`.
- When nothing matches, the note reads `noFilterResults` (it points to the Search tab, which also searches ingredients).
- New strings, exactly:
  - `filterHint`: en "Find by name" · it "Cerca per nome" · es "Buscar por nombre" · fr "Chercher par nom"
  - `noFilterResults`: en "No recipe here by that name. Search also looks in the ingredients." · it "Nessuna ricetta qui con questo nome. Cerca guarda anche negli ingredienti." · es "No hay ninguna receta aquí con ese nombre. Buscar también mira en los ingredientes." · fr "Aucune recette ici sous ce nom. Chercher regarde aussi dans les ingrédients."
- The field looks like the Search tab's: `RuledField` with `Icon(Icons.search, size: 20, color: n.pencil)` as prefix, `TextCapitalization.none`, `TextInputAction.search`.
- Placement: Favorites, under the page title (on a spread, on the left page, narrowing both Savoury and Sweet). Someone's page, under the "Recipes" heading (on a spread, on the right page).
- `flutter analyze` clean and `flutter test` green at the end of every task.

## Review Focus

- Unfavouriting a recipe while a filter is typed, and the list drops to 12: the field disappears **and** the filter is cleared, so no recipes stay hidden behind a field you can't see. → Task 2 test.
- Going from one person's page to another's (same `ProfileScreen` state, `didUpdateWidget`): the filter text is cleared, so Marco's page doesn't open filtered by what you typed on Giulia's. → Task 3 test.
- Accented and mixed-case input against Italian titles ("TIRAMISU", "venerdi" finding "Pizza del venerdì"). → Task 1 tests.
- Pull-to-refresh, or coming back from a recipe (`onReturn: _load`), keeps the typed filter applied to the reloaded list. → Task 2 test (reload via `recipesChanged`).
- On a spread, a filter that leaves only sweet recipes: the left page shows Savoury with "–", and the right page shows the matches. If nothing matches on either page, there is one `noFilterResults` note on the left and no headings. → Task 2 test.

---

### Task 1: Matcher, field widget and strings

**Files:**
- Modify: `app/lib/ui/recipe_list.dart` (add below `recipeLines`, ~line 129)
- Modify: `app/lib/l10n/app_en.arb`, `app_it.arb`, `app_es.arb`, `app_fr.arb` (add `filterHint`, `noFilterResults`, values from Global Constraints)
- Modify: `app/test/helpers/fake_repository.dart` (expose a card builder for tests)
- Create: `app/test/list_filter_test.dart`

**Interfaces:**
- Produces (in `recipe_list.dart`):
  - `const kFilterFrom = 13;`
  - `bool matchesFilter(RecipeCard recipe, String query)`: true when `query` is blank, or when every whitespace-separated word of the folded query is in the folded `title + ' ' + (description ?? '')`.
  - `@visibleForTesting String foldForFilter(String s)`: lower-cased, with à á â ä ã å → a, è é ê ë → e, ì í î ï → i, ò ó ô ö õ → o, ù ú û ü → u, ç → c, ñ → n.
  - `class ListFilter extends StatelessWidget { const ListFilter({super.key, required this.controller, required this.onChanged}); final TextEditingController controller; final ValueChanged<String> onChanged; }`: the `RuledField` described in Global Constraints with `hint: l.filterHint`. Screens give it `key: const ValueKey('list-filter')`.
- Produces (in `fake_repository.dart`): `static RecipeCard extraCard(String id, String title, String authorId, String kind, {String? description})`, which forwards to the private `_card`.

- [ ] **Step 1: Write the failing tests** in `app/test/list_filter_test.dart`

```dart
RecipeCard c(String title, [String? description]) =>
    FakeRepository.extraCard('x', title, 'u1', RecipeKind.savoury, description: description);

test('blank query matches everything', () {
  expect(matchesFilter(c('Torta di mele'), ''), isTrue);
  expect(matchesFilter(c('Torta di mele'), '   '), isTrue);
});
test('ignores case and accents, both ways', () {
  expect(matchesFilter(c('Tiramisù classico'), 'TIRAMISU'), isTrue);
  expect(matchesFilter(c('Pizza del venerdì'), 'venerdi'), isTrue);
  expect(matchesFilter(c('Pizza del venerdi'), 'venerdì'), isTrue);
});
test('every word must appear, in any order, in title or description', () {
  expect(matchesFilter(c('Pasta e ceci', 'Thick, with the chickpea water.'), 'chickpea pasta'), isTrue);
  expect(matchesFilter(c('Pasta e ceci'), 'pasta pizza'), isFalse);
});
test('the fold', () => expect(foldForFilter('ÀÉÎÕÜ Çñ'), 'aeiou cn'));
test('the new strings exist in all four languages', () {
  for (final code in ['en', 'it', 'es', 'fr']) {
    final l = lookupAppLocalizations(Locale(code));
    expect(l.filterHint, isNotEmpty);
    expect(l.noFilterResults, isNotEmpty);
  }
});
```

- [ ] **Step 2: Run them and check they fail**

Run: `cd app && flutter test test/list_filter_test.dart`
Expected: compile errors: `matchesFilter`, `foldForFilter`, `extraCard`, `filterHint` not defined.

- [ ] **Step 3: Add the strings** to the four ARB files, then run `flutter gen-l10n`. Add `extraCard` to the fake.

- [ ] **Step 4: Implement `kFilterFrom`, `foldForFilter`, `matchesFilter` and `ListFilter`** in `recipe_list.dart`. Upper-case accented letters fold because the string is lower-cased first.

- [ ] **Step 5: Run the tests and check they pass**

Run: `cd app && flutter test test/list_filter_test.dart test/l10n_test.dart && flutter analyze`
Expected: all pass, no issues.

- [ ] **Step 6: Commit**

```bash
git add app/lib/ui/recipe_list.dart app/lib/l10n app/test/list_filter_test.dart app/test/helpers/fake_repository.dart
git commit -m "A matcher and a Find by name line for long recipe lists"
```

### Task 2: Filter on Favorites

**Files:**
- Modify: `app/lib/ui/home_screen.dart` (`_FavoritesScreenState`, ~lines 746-812)
- Test: `app/test/list_filter_test.dart`

**Interfaces:**
- Consumes: `kFilterFrom`, `matchesFilter`, `ListFilter` from Task 1.

- [ ] **Step 1: Write the failing widget tests.** Use `pumpNotebook` from `shell_test.dart` and a `FakeRepository` set in `setUp` as `follow_test.dart` does. Mark all 14 fake cards as favourites with `repo.favorites.addAll(FakeRepository.cards.map((c) => c.id))`.

  - `'$name: a few favourites, no filter line'` (wide 1440×900 and phone 390×844): leave the default 3 favourites. `find.byKey(ValueKey('list-filter'))` finds nothing.
  - `'$name: 14 favourites, typing narrows the list'` (both sizes): `enterText(filter, 'tiramisu')`, then `pump()`. "Tiramisù della zia Carla" and "Tiramisù classico" are found, and "Pizza del venerdì" is not.
  - `'nothing matches: one note pointing to Search'` (wide): enter `'zzz'`. `find.text(l.noFilterResults)` finds one widget, and the Savoury and Sweet headings are not found.
  - `'wide: only sweet matches: Savoury shows a dash'`: enter `'tiramisu'`. The Savoury heading is there with `'–'`, and the tiramisù recipes are on the right page.
  - `'the filter survives a reload'`: enter `'tiramisu'`, then `notifyRecipesChanged()` (from `session.dart`), then `pumpAndSettle()`. The list is still filtered.
  - `'dropping to 12 hides the field and clears the filter'`: enter `'tiramisu'`, then remove two favourites from `repo.favorites`, call `notifyRecipesChanged()`, and `pumpAndSettle()`. The field is gone and all 12 favourites are listed.

- [ ] **Step 2: Run them and check they fail**

Run: `cd app && flutter test test/list_filter_test.dart`
Expected: the "14 favourites" tests fail: no widget with key `list-filter`.

- [ ] **Step 3: Implement.** Give the state a `final _filter = TextEditingController()` (dispose it). In `build`, `showFilter = all.length >= kFilterFrom`, and `shown = all.where((r) => matchesFilter(r, _filter.text))`. When `!showFilter && _filter.text.isNotEmpty`, clear it in `_load` after `setState` (not in `build`). Put `ListFilter(key: const ValueKey('list-filter'), controller: _filter, onChanged: (_) => setState(() {}))` after `PageTitle(l.tabSaved)` on both layouts. Split savoury and sweet from `shown`. When `all` is not empty but `shown` is, show `PencilNote(l.noFilterResults)` in place of the headings (wide) or the list (phone).

- [ ] **Step 4: Run the tests and check they pass**

Run: `cd app && flutter test && flutter analyze`
Expected: all pass, no issues.

- [ ] **Step 5: Commit**

```bash
git add app/lib/ui/home_screen.dart app/test/list_filter_test.dart
git commit -m "Favorites: a Find by name line once there are more than 12"
```

### Task 3: Filter on someone's page

**Files:**
- Modify: `app/lib/ui/profile_screen.dart` (`_ProfileScreenState`, ~lines 29-128)
- Test: `app/test/list_filter_test.dart`

**Interfaces:**
- Consumes: `kFilterFrom`, `matchesFilter`, `ListFilter` from Task 1, and `FakeRepository.extraCard`.

- [ ] **Step 1: Write the failing widget tests.** In the test file, define `class _Prolific extends FakeRepository` that overrides `recipesBy(id)` to return `super.recipesBy(id)` plus 12 `extraCard('x$i', 'Pane $i', id, RecipeKind.savoury)`. Do this only for `u4` (Marco) and `u1` (me), so `u2` keeps her few recipes.

  - `'$name: my page with 15 recipes shows the filter under Recipes'` (both sizes, `/me`): the field is found. It sits below the "Recipes" heading (compare `getTopLeft` dy values).
  - `'typing on someone\'s page narrows their recipes'` (`/user/u4`): enter `'pizza'`. "Pizza del venerdì" is found, and "Pane 0" is not.
  - `'a short page has no filter'` (`/user/u2`): the field is not found.
  - `'moving to another person clears the filter'`: on `/user/u4`, enter `'pizza'`, then `router.go('/user/u1')` and `pumpAndSettle()`. The field's text is empty, and "Pane 0" is shown. This exercises `didUpdateWidget` if go_router reuses the state. Otherwise it passes trivially, which is still the behaviour we want.

- [ ] **Step 2: Run them and check they fail**

Run: `cd app && flutter test test/list_filter_test.dart`
Expected: the new page tests fail: no widget with key `list-filter`.

- [ ] **Step 3: Implement.** Use a `_filter` controller (disposed). In `didUpdateWidget`, when `userId` changes, call `_filter.clear()` before `_load()`. In `build`, after `SectionHeading(l.searchRecipes)`, show `ListFilter(...)` when `(_recipes?.length ?? 0) >= kFilterFrom`. Pass the filtered list to `recipeLines`, with `emptyText: l.noFilterResults` when the full list is not empty but the filtered one is. Otherwise keep today's `noOwnRecipes` / `noRecipes`.

- [ ] **Step 4: Run the tests and check they pass**

Run: `cd app && flutter test && flutter analyze`
Expected: all pass, no issues.

- [ ] **Step 5: Commit**

```bash
git add app/lib/ui/profile_screen.dart app/test/list_filter_test.dart
git commit -m "Someone's page: a Find by name line once they have more than 12 recipes"
```
