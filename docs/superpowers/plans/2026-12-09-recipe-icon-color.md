# Recipe Icon Colour Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** let the cook pick the ink a recipe's drawing is drawn in, from the six avatar inks.

**Architecture:** nullable `recipes.icon_color` (null = notebook ink), exposed by `recipe_cards`. `RecipeCard.iconColor` carries it; `RecipeIcon` draws it with `avatarInk`; the editor's drawing menu gets a row of six ink dots.

**Tech Stack:** Postgres/Supabase migrations + `supabase/tests/rls_test.sql`; Flutter (`app/`), widget tests with `FakeRepository`.

**Spec:** `docs/superpowers/specs/2026-12-09-recipe-icon-color-design.md`

## Global Constraints

- Colour keys: exactly `'ink','tomato','basil','saffron','plum','olive'` (same set as `profiles.avatar_color`); case-sensitive.
- Null means automatic = ink. Picking ink stores null; nothing new ever stores `'ink'` from the app (the DB still accepts it).
- Day/night shades come from `avatarInk(context, key)` in `app/lib/ui/widgets/cook_avatar.dart`; `avatarInk(context, 'ink')` equals `context.notebook.ink`.
- Colour names come from existing strings `inkInk`, `inkTomato`, `inkBasil`, `inkSaffron`, `inkPlum`, `inkOlive` (all four locales already have them).
- Hosted DB is not migrated by CI: the migration must be applied to Supabase before `develop` reaches `main`.

## Review Focus

- A row with an unknown/garbage `icon_color` (e.g. `'Tomato'`, `''`) reads as null and draws in ink, not a crash → Task 2 test.
- Night notebook: a coloured drawing uses the night shade → Task 2 test.
- Automatic drawing + chosen colour: big editor drawing is faint *in that colour* → Task 3 test.
- Editing an existing recipe keeps its colour when only the title changes → Task 3 test (editor loads `c.iconColor`).
- Picking a colour must not close the menu (picking a drawing still does) → Task 3 test.

---

### Task 1: Database column

**Files:**
- Create: `supabase/migrations/20261209000001_recipe_icon_color.sql`
- Test: `supabase/tests/rls_test.sql` (after the `-- Icons` block)

**Interfaces:**
- Produces: `recipes.icon_color text null` with check constraint `recipes_icon_color_check`; `recipe_cards.icon_color` appended after `source_url`.

- [ ] **Step 1: Write failing SQL tests** after the icon tests: default null; `'basil'` saved on update; set on insert; set back to null; `recipe_cards` exposes it; `'Tomato'`, `''`, `'blue'` rejected (`t.fails`).
- [ ] **Step 2: Run** `./supabase/tests/run_local_tests.sh` — expected: fails (column missing).
- [ ] **Step 3: Migration**: `alter table public.recipes add column icon_color text constraint recipes_icon_color_check check (icon_color in ('ink','tomato','basil','saffron','plum','olive'));` then `create or replace view public.recipe_cards` copied verbatim from `20261208000007_source_and_reports.sql` with `r.icon_color` appended after `r.source_url` (comment: same columns as 007 with icon_color appended).
- [ ] **Step 4: Run** `./supabase/tests/run_local_tests.sh` — expected: exits 0.
- [ ] **Step 5: Commit** `Recipes: icon_color column, in recipe_cards`.

### Task 2: Model, repository, drawing in colour

**Files:**
- Modify: `app/lib/data/models.dart` (`RecipeCard`, near `icon`)
- Modify: `app/lib/data/repository.dart` (`saveRecipe`)
- Modify: `app/lib/ui/widgets/recipe_icon.dart` (`RecipeIcon`)
- Modify: `app/lib/ui/recipe_list.dart:59`, `app/lib/ui/recipe_detail_screen.dart:414`
- Modify: `app/test/helpers/fake_repository.dart` (`_card`, `saveRecipe`; give one seeded card a colour, e.g. r3 pizza `'tomato'`)
- Test: `app/test/recipe_screens_test.dart`

**Interfaces:**
- Produces: `RecipeIconColors.all` (in models.dart, `const ['ink','tomato','basil','saffron','plum','olive']`); `RecipeCard.iconColor: String?` (`fromMap` keeps it only if in `RecipeIconColors.all` and not `'ink'`, else null); `saveRecipe({..., String? iconColor})` sends `'icon_color'`; `RecipeIcon(key, {colorKey: String?, color, size, semanticLabel})` — `color` wins, else `avatarInk(context, colorKey ?? 'ink')`.

- [ ] **Step 1: Failing tests**
  - `RecipeCard.fromMap` with `icon_color: 'plum'` → `iconColor == 'plum'`; with `'Tomato'`, `''`, `'ink'`, missing → null.
  - `lists draw each recipe in its ink`: on `/search`, the pizza `RecipeIcon` has `colorKey == 'tomato'` and its `SvgPicture.colorFilter == ColorFilter.mode(avatarColors['tomato']!, BlendMode.srcIn)`; a recipe without colour uses `Palette.crimsonViolet`.
  - Night: same with the night notebook (use the existing night setup in `notebook_test.dart`/`pumpNotebook` if it has one) → `avatarColorsNight['tomato']`.
  - Recipe page `/recipe/r3` passes `colorKey: 'tomato'`.
- [ ] **Step 2: Run** `cd app && flutter test test/recipe_screens_test.dart` — expected: FAIL.
- [ ] **Step 3: Implement** the interfaces above; list and detail pass `colorKey: recipe.iconColor` / `card.iconColor`.
- [ ] **Step 4: Run** `cd app && flutter test` — expected: all pass.
- [ ] **Step 5: Commit** `Recipe drawings drawn in their chosen ink`.

### Task 3: Picking the colour in the editor

**Files:**
- Modify: `app/lib/ui/widgets/recipe_icon.dart` (`RecipeIconMenu`, `RecipeIconPicker`, new `RecipeInkPicker`)
- Modify: `app/lib/ui/recipe_editor_screen.dart` (`_iconColor` state, load at :130, save at :186, menu at :253)
- Modify: `app/lib/l10n/app_{en,it,es,fr}.arb` + regenerate: `recipeIconHelper` mentions colours; new `recipeIconColors` heading ("Ink" / "Inchiostro" / "Tinta" / "Encre")
- Test: `app/test/recipe_screens_test.dart`

**Interfaces:**
- Consumes: `RecipeIcon.colorKey`, `RecipeCard.iconColor`, `saveRecipe(iconColor:)`, `avatarInk`.
- Produces: `RecipeIconMenu({selected, fallback, onChanged, color: String?, onColorChanged: ValueChanged<String?>, size})`; `RecipeIconPicker` gains `color: String?` (drawings drawn in it); `RecipeInkPicker({selected: String?, onChanged: ValueChanged<String?>})` — six hand-ringed filled dots like `AvatarPicker`'s ink row, labels from `inkX` strings, `inMutuallyExclusiveGroup`, ink shows selected when `selected == null`, tapping ink calls `onChanged(null)`.

- [ ] **Step 1: Failing tests**
  - `the ink picker: ink is automatic, choose one, back to ink`: starts with `Blue-black` selected; tap `Basil` → `changes == ['basil']`, Basil selected; tap `Blue-black` → `[..., null]`; tap-target and labeled-tap-target guidelines met.
  - Extend `the editor starts on the automatic drawing and picks one`: open menu, tap `Plum` → menu still open (`_choice('Fish')` found), big drawing's `RecipeIcon.colorKey == 'plum'` and faint (colour alpha < 1 since drawing is automatic); then pick Fish → closes; save → `repo.saved.last.iconColor == 'plum'`, `icon == 'fish'`.
  - `editing keeps the ink`: open editor for r3 (`/recipe/r3/edit` or the existing edit route), save unchanged → `repo.saved.last.iconColor == 'tomato'`.
  - `Make it my way` from r3 → saved copy `iconColor == 'tomato'`.
- [ ] **Step 2: Run** `cd app && flutter test test/recipe_screens_test.dart` — expected: FAIL.
- [ ] **Step 3: Implement.** Menu column: helper text, drawings, 12 px gap, `recipeIconColors` heading in `n.small`/`n.pencil`, `RecipeInkPicker`. Colour taps call `onColorChanged` without `_menu.close()`; the menu's own drawings and anchor read `widget.color` so they recolour on rebuild. Anchor: `RecipeIcon(shown, colorKey: color)` with alpha 0.35 when `selected == null` (apply `.withValues(alpha: 0.35)` to `avatarInk(context, color ?? 'ink')`). Editor holds `String? _iconColor`, loads `c.iconColor`, saves `iconColor: _iconColor`.
- [ ] **Step 4: Run** `cd app && flutter gen-l10n && flutter analyze && flutter test` — expected: no issues, all pass.
- [ ] **Step 5: Commit** `Editor: pick the ink of the recipe's drawing`, including spec + plan docs.

### Finish

- [ ] `git push origin develop`; remind the user to apply `20261209000001_recipe_icon_color.sql` to hosted Supabase before merging to `main`.
