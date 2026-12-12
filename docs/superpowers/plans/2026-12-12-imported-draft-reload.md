# Keep an imported recipe through a reload — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** On the web, an imported recipe survives reload and back/forward on `/new/write`, and the route never throws on a missing or wrong-type `extra`.

**Architecture:** `ImportedDraft` moves to the data layer and gets a JSON form. A one-slot import store (web: `sessionStorage`; elsewhere: memory) keeps the latest import under a short id that also goes in the URL (`/new/write?import=<id>`). The route prefers `extra is ImportedDraft`, then the stored copy, else a blank editor; `?import=` with no copy redirects to `/new`.

**Tech Stack:** Flutter, go_router 14.8, `package:web` (already a dependency), flutter_test.

**Spec:** `docs/superpowers/specs/2026-12-12-imported-draft-reload-design.md`

## Global Constraints

- All work in `app/`, on branch `fix/imported-draft-reload` (off develop).
- Never run `dart format`; match the surrounding style by hand (long lines are fine).
- No new user-facing text (so no `.arb` changes). If one turns out to be needed: all four languages (it, en, es, fr), gender-neutral, French uses tu, then `flutter gen-l10n` in `app/`.
- Web-only code goes behind a conditional export, like `lib/ui/leaving/page_unload.dart`.
- Done when `flutter analyze` and `flutter test` pass in `app/`.

## Review Focus

- Corrupt or foreign JSON in the session-storage slot (hand-edited, older shape): `keptImport` returns null, never throws → the route redirects to `/new`. Test in Task 1.
- A wrong-type `extra` together with a valid `?import=` id: the stored copy fills the editor. Test in Task 2.
- "Write it myself" must still push plain `/new/write` with no `?import=` and leave the slot alone. Test in Task 2.
- A second import replaces the first: an id from the earlier import no longer loads. Test in Task 1.
- Saving clears the slot, so a later `?import=<same id>` lands on `/new`. Test in Task 2.

---

### Task 1: `ImportedDraft` JSON and the one-slot import store

**Files:**
- Modify: `app/lib/data/recipe_draft.dart` (add `RecipeDraft.toJson`; move `ImportedDraft` here from `lib/ui/recipe_editor_screen.dart:33-42`, adding JSON)
- Modify: `app/lib/ui/recipe_editor_screen.dart` (delete the class; add `export '../data/recipe_draft.dart' show ImportedDraft;` so `router.dart` and `new_recipe_screen.dart` compile unchanged)
- Create: `app/lib/data/import_store.dart`, `app/lib/data/import_slot.dart`, `app/lib/data/import_slot_stub.dart`, `app/lib/data/import_slot_web.dart`
- Test: `app/test/recipe_draft_test.dart`, `app/test/import_store_test.dart` (new)

**Interfaces:**
- Produces:
  - `Map<String, dynamic> RecipeDraft.toJson()`: the keys `fromJson` reads (`title, kind, servings, total_minutes, description, ingredients, steps, utensils, transcript, source_url`).
  - `ImportedDraft.fromJson(Map<String, dynamic>)` / `Map<String, dynamic> toJson()`: `{'draft': draft.toJson(), 'by_voice': byVoice}`; a missing/non-bool `by_voice` → false.
  - `import_slot.dart`: `export 'import_slot_stub.dart' if (dart.library.js_interop) 'import_slot_web.dart';` with `String? readImportSlot()` and `void writeImportSlot(String? value)` (null removes). Stub: a private top-level `String?`. Web: `web.window.sessionStorage` key `'cookbook.import'`.
  - `import_store.dart`: `String newImportId()` (8 base-36 characters from `Random()`); `void keepImport(String id, ImportedDraft imported)` (writes `{'id': id, 'imported': imported.toJson()}` as JSON, replacing any earlier one); `ImportedDraft? keptImport(String? id)` (null for a null id, no slot, another id, or anything that fails to decode: catch everything); `void forgetImport()`.

- [ ] **Step 1: Write the failing tests**

In `recipe_draft_test.dart`:
- `'an import survives JSON and back'`: `ImportedDraft(RecipeDraft.fromJson({...all fields, 'total_minutes': 45, 'source_url': 'https://example.com/r'}), byVoice: true)` → `ImportedDraft.fromJson(jsonDecode(jsonEncode(x.toJson())))` has the same title, kind, servings, totalMinutes, description, ingredients, steps, utensils, transcript, sourceUrl, and `byVoice == true`.
- `'an import without by_voice is not by voice'`: `ImportedDraft.fromJson({'draft': {'title': 'X'}}).byVoice == false`.

In `import_store_test.dart` (call `forgetImport()` in `setUp`):
- `'keeps the latest import under its id'`: `keepImport('a1', d)` → `keptImport('a1')?.draft.title == d.draft.title`; `keptImport('zz')` is null; `keptImport(null)` is null.
- `'a newer import replaces the older'`: keep `'a1'`, then `'b2'` → `keptImport('a1')` null, `keptImport('b2')` non-null.
- `'forgetImport empties the slot'`.
- `'a corrupt slot reads as nothing'`: `writeImportSlot('{not json')` → `keptImport('a1')` null; `writeImportSlot('{"id":"a1","imported":5}')` → null.
- `'ids are 8 base-36 characters and differ'`: `newImportId()` matches `RegExp(r'^[0-9a-z]{8}$')`; two calls differ.

- [ ] **Step 2: Run and see them fail**

Run: `cd app && flutter test test/recipe_draft_test.dart test/import_store_test.dart`
Expected: FAIL to compile (`toJson`, `import_store.dart` missing).

- [ ] **Step 3: Implement the interfaces above.** `newImportId`: 8 characters, each `Random().nextInt(36)` into `'0123456789abcdefghijklmnopqrstuvwxyz'`.

- [ ] **Step 4: Run and see them pass**

Run: `cd app && flutter test test/recipe_draft_test.dart test/import_store_test.dart && flutter analyze`
Expected: all pass; `No issues found!`

- [ ] **Step 5: Commit**

```bash
git add app/lib/data app/lib/ui/recipe_editor_screen.dart app/test/recipe_draft_test.dart app/test/import_store_test.dart
git commit -m "Imported recipes: a JSON form and a one-slot store in the browser tab"
```

### Task 2: The route, the New recipe page and the editor use the store

**Files:**
- Modify: `app/lib/router.dart:106-115` (the `write` route)
- Modify: `app/lib/ui/new_recipe_screen.dart:44-47` (`_write`)
- Modify: `app/lib/ui/recipe_editor_screen.dart` (save path, next to `_saved = true`)
- Test: `app/test/imported_draft_route_test.dart` (new); `app/test/new_recipe_screen_test.dart` (two expectations added)

**Interfaces:**
- Consumes: `newImportId`, `keepImport`, `keptImport`, `forgetImport` from Task 1.
- Produces: the URL shape `/new/write?import=<id>` for an import; plain `/new/write` for a blank recipe.

- [ ] **Step 1: Write the failing tests**

`imported_draft_route_test.dart`: `setUp` as in `new_recipe_screen_test.dart` (FakeRepository, `myProfile.value = null`, light theme, `SharedPreferences.setMockInitialValues({})`) plus `forgetImport()`; reuse `pumpNotebook` from `shell_test.dart` and the `fields`/`path` helpers' idea. The draft: `RecipeDraft.fromJson` of the Pasta e ceci answer in `new_recipe_screen_test.dart` (source `https://www.giallozafferano.it/ricetta/pasta-e-ceci`).
- `'no extra: a blank editor'`: `pumpNotebook(location: '/new/write')` → one `RecipeEditorScreen`, every field empty, `tester.takeException()` null.
- `'a wrong kind of extra: a blank editor'`: `pumpNotebook(location: '/new')`, `router.push('/new/write', extra: 'not a draft')`, settle → blank editor, no exception.
- `'a reload brings the import back'`: `keepImport('abc12345', imported)`, `pumpNotebook(location: '/new/write?import=abc12345')` → `fields` contains `'Pasta e ceci'`; `'Filled in from the link. Check everything, then save.'` shown.
- `'a wrong kind of extra with an id: filled from the copy'`: keep, `pumpNotebook('/new')`, `router.push('/new/write?import=abc12345', extra: 42)` → filled.
- `'an id with no copy goes back to New recipe'`: `pumpNotebook(location: '/new/write?import=gone0000')` → `NewRecipeScreen` shown, `router.state.uri.path == '/new'`, no exception.
- `'saving forgets the import'`: keep, open as in the reload test, tap the Save `FilledButton` (the draft is savoury, so it can save) → `path` is `/recipe/new1`; `keptImport('abc12345')` null.

`new_recipe_screen_test.dart`:
- In `'From a link → sheet → filled editor'`: `router.state.uri.queryParameters['import']` is non-null and `keptImport(it)?.draft.title == 'Pasta e ceci'`.
- In `'Write it myself → blank editor; back returns here'`: `router.state.uri.queryParameters` has no `'import'`.

- [ ] **Step 2: Run and see them fail**

Run: `cd app && flutter test test/imported_draft_route_test.dart test/new_recipe_screen_test.dart`
Expected: the wrong-extra tests throw a `TypeError` from the cast; the reload, no-copy and import-param tests fail.

- [ ] **Step 3: Implement**
- `_write`: with an import, `final id = newImportId(); keepImport(id, imported);` and push `'/new/write?import=$id'` with `extra: imported`; without one, plain `'/new/write'` as now.
- `write` route: `redirect` returns `'/new'` when `queryParameters['import']` is set, `s.extra is! ImportedDraft` and `keptImport(id) == null`; else null. `pageBuilder` passes `imported: s.extra is ImportedDraft ? s.extra as ImportedDraft : keptImport(s.uri.queryParameters['import'])` (same shape as the `/new?from=` route's `RecipeTranslation` check). Update the route comment: the import comes as extra; the web's back, forward and reload drop it, and the copy in the tab brings it back.
- Editor: right after `_saved = true`, `if (widget.imported != null) forgetImport();`.

- [ ] **Step 4: Run and see them pass**

Run: `cd app && flutter test test/imported_draft_route_test.dart test/new_recipe_screen_test.dart`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add app/lib/router.dart app/lib/ui/new_recipe_screen.dart app/lib/ui/recipe_editor_screen.dart app/test/imported_draft_route_test.dart app/test/new_recipe_screen_test.dart
git commit -m "New recipe from an import: a reload or back/forward on the web keeps it"
```

### Task 3: Whole check

- [ ] **Step 1:** Run `cd app && flutter analyze && flutter test`. Expected: `No issues found!` and `All tests passed!`
- [ ] **Step 2:** Commit the spec and this plan: `git add docs/superpowers && git commit -m "Spec and plan: keep an imported recipe through a reload"`.
- [ ] **Step 3:** Ask the user to check by hand in Chrome (`flutter run -d chrome` in `app/`): import from a link → reload (confirm "Leave site?") → the editor is filled again; back to New recipe, forward → filled again; save → the recipe opens.
