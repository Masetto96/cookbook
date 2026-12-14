# More Icons, More Inks, Cream Paper Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Six more recipe drawings, a redrawn salad, an apple avatar, six more inks for recipes and avatars, and a cream day paper.

**Architecture:** Nothing new: keys behind database check constraints, one black SVG per drawing tinted at render time, colours in two Dart maps (day and night), names in the four `.arb` files. This plan only makes the lists longer and changes two palette values.

**Tech Stack:** Flutter (flutter_svg, gen-l10n), Supabase Postgres migrations, `scripts/make_icons.sh` (rsvg-convert + Pillow).

**Spec:** `docs/superpowers/specs/2026-12-14-more-icons-inks-cream-paper-design.md` (sketches in `docs/superpowers/specs/2026-12-14-more-icons-sketches/`).

## Global Constraints

- Work in a fresh worktree branched from `develop` (branch `feat/more-icons-inks`). The main folder holds someone's unrelated uncommitted work on another branch: do not touch it.
- In the worktree run `flutter gen-l10n` in `app/` before the first `flutter analyze` / `flutter test`, and again after every `.arb` edit (the generated files are not in git).
- New keys are **appended**, never inserted: an avatar's ring is drawn from its place in `avatarKeys`, an ink's from its place in the ink list.
- Drawings: `viewBox="0 0 48 48" fill="none" stroke="#000000" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"`, paths only, content inside roughly 5–43 on both axes, same hand-drawn wobble and stroke economy as `app/assets/recipe_icons/pot.svg` and `bread.svg`.
- Every string in en, it, es, fr. French uses tu; gender-neutral wording (these are all nouns, so nothing special).
- Every ink has WCAG contrast ≥ 5.0 on the day paper `#F6ECD6` and ≥ 6.0 on the night paper `#2A2C40`.
- The night notebook does not change. The pasta drawing does not change.
- The sign-in email templates (`supabase/templates/*.html`) keep their colours.
- Commit messages follow the repo's style (`Area: what changed`), ending with `Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>`.

## Review Focus

1. **A key this app doesn't know** (saved by a newer build): a recipe icon `'sushi'` draws the pot, an ink `'neon'` draws plain ink, in the recipe row, the detail page and the editor menu, with no exception. → Task 4 test.
2. **Narrow phone (320 px wide)**: the avatar picker with 14 drawings and 12 inks, and the recipe icon menu with 18 drawings and 12 inks, lay out with no overflow and every option ≥ 44 px to tap. → Tasks 3 and 4 tests.
3. **Large text (text scale 2.0)** on the same two pickers: no overflow. → Tasks 3 and 4, extend `app/test/large_text_test.dart`.
4. **Night theme**: every new ink is drawn in its night colour, not its day colour, in avatar and recipe icon. → Task 3 test.
5. **Screen reader**: every drawing and ink has a distinct spoken name in each language, and no raw key is ever spoken. → Tasks 3, 4, 5 tests.

---

### Task 1: Database accepts the new keys

**Files:**
- Create: `supabase/migrations/20261214000019_more_icons_inks.sql`
- Modify: `supabase/tests/rls_test.sql` (next to the existing `avatar_color = 'red'` and recipe `icon` checks, around lines 320–385)

**Interfaces:**
- Produces: the database accepts `recipes.icon` in the old twelve plus `rice, legumes, ovendish, greens, burger, saucepan`; `recipes.icon_color` and `profiles.avatar_color` in the old six plus `berry, paprika, cocoa, sea, blueberry, lavender`; `profiles.avatar_key` in the old thirteen plus `apple`.

- [ ] **Step 1: Write the failing tests** in `rls_test.sql`, in the file's own `t.ok` / `t.fails` style:

```sql
select t.ok((with u as (update public.profiles set avatar_key = 'apple', avatar_color = 'lavender'
                        where id = <the profile the nearby avatar tests use> returning 1) select count(*) = 1 from u),
            'the apple and a new ink can be picked');
select t.fails($$update public.profiles set avatar_color = 'neon' where id = ...$$, 'an unknown ink is refused');
select t.ok((with u as (update public.recipes set icon = 'saucepan', icon_color = 'paprika'
                        where id = <the recipe the nearby icon tests use> returning 1) select count(*) = 1 from u),
            'a new drawing and a new ink can be picked for a recipe');
select t.fails($$update public.recipes set icon = 'sushi' where id = ...$$, 'an unknown drawing is refused');
select t.fails($$update public.recipes set icon_color = 'neon' where id = ...$$, 'an unknown recipe ink is refused');
```

Put any row back afterwards if later tests in the file depend on its old values.

- [ ] **Step 2: Run to verify they fail.** The script cannot run against the local Supabase db; use a throwaway container:

```bash
docker run -d --rm --name cookbook-rls-pg -e POSTGRES_PASSWORD=pg -p 127.0.0.1:54399:5432 postgres:16
PGHOST=127.0.0.1 PGPORT=54399 PGUSER=postgres PGPASSWORD=pg supabase/tests/run_local_tests.sh
```

Expected: the three `t.ok`-with-new-keys tests FAIL with a check constraint violation.

- [ ] **Step 3: Write the migration.** Model it on `20261211000013_more_avatars.sql` (header comment saying what an older app shows for a key it doesn't know: the pot, plain ink, the wooden spoon). Four `drop constraint` / `add constraint` pairs with the full lists: `recipes_icon_check`, `recipes_icon_color_check` on `public.recipes`; `profiles_avatar_color_check`, `profiles_avatar_key_check` on `public.profiles`. No view or function changes.

- [ ] **Step 4: Run again.** Expected: all tests pass. Then `docker stop cookbook-rls-pg`.

- [ ] **Step 5: Commit** — `Database: six more recipe drawings, six more inks, an apple avatar`

---

### Task 2: Cream day paper

**Files:**
- Modify: `app/lib/ui/theme.dart` (`Palette.eggshell` line 9, `Palette.table` line 20, the contrast notes in the `Notebook` doc comment)
- Modify: `scripts/make_icons.py` (`PAPER`), `app/flutter_launcher_icons.yaml` (lines 20–21), `app/web/index.html` (line 44), `app/web/manifest.json` (lines 6–7)
- Regenerated by script: `app/assets/icon/*`, `app/web/favicon.*`, `app/web/icons/*`, iOS and Android launcher icons
- Test: `app/test/paper_test.dart`

**Interfaces:**
- Produces: `Palette.cream = Color(0xFFF6ECD6)` (renamed from `eggshell` everywhere: `theme.dart`, `widgets/cover.dart`, `test/cook_avatar_test.dart`, `test/cover_test.dart` and its test title) and `Palette.table = Color(0xFFEADCBE)`. Later tasks compare inks against `Palette.cream`.

- [ ] **Step 1: Write the failing test** in `paper_test.dart`:

```dart
test('the day paper is cream, the night paper is unchanged', () {
  expect(Palette.cream, const Color(0xFFF6ECD6));
  expect(Palette.table, const Color(0xFFEADCBE));
  expect(Palette.nightPaper, const Color(0xFF2A2C40));
});
```

- [ ] **Step 2: Run** `cd app && flutter test test/paper_test.dart` — expected: does not compile (`cream` undefined).

- [ ] **Step 3: Rename and revalue** the two palette constants; recompute the day numbers in the `Notebook` doc comment (ink, pencil, error on `#F6ECD6`) and fix any that the existing 4.5:1 tests in `shell_test.dart` now reject by darkening that colour minimally.

- [ ] **Step 4: Update the paper colour outside Dart**: `PAPER = "#F6ECD6"` in `make_icons.py`; the two hex values in `flutter_launcher_icons.yaml`, `index.html`, `manifest.json`. Run `scripts/make_icons.sh`; `git status` must show only icon files changed.

- [ ] **Step 5: Run** `cd app && flutter analyze && flutter test` — expected: all pass.

- [ ] **Step 6: Commit** — `Paper: the day notebook is cream`

---

### Task 3: Twelve inks

**Files:**
- Modify: `app/lib/data/models.dart` (`RecipeIconColors.all`, line ~110)
- Modify: `app/lib/ui/widgets/cook_avatar.dart` (`avatarColors`, `avatarColorsNight`, their contrast comments, `AvatarPicker.defaultColorNames`)
- Modify: `app/lib/ui/widgets/recipe_icon.dart` (`inkLabel`, the "six dots" comment)
- Modify: `app/lib/ui/profile_screen.dart` (`_inkNames`: build it from `avatarColors.keys` and `inkLabel` instead of a second hand-written list)
- Modify: `app/lib/l10n/app_{en,it,es,fr}.arb`
- Test: `app/test/cook_avatar_test.dart`, `app/test/recipe_screens_test.dart`, `app/test/large_text_test.dart`

**Interfaces:**
- Consumes: `Palette.cream` (Task 2).
- Produces: `RecipeIconColors.all == ['ink','tomato','basil','saffron','plum','olive','berry','paprika','cocoa','sea','blueberry','lavender']`; `avatarColors` / `avatarColorsNight` with the same twelve keys in that order; `inkLabel(AppLocalizations, String)` unchanged in signature.

Colours (day / night). Three existing day inks are darkened a hair for the cream paper:

| key | day | night |
|---|---|---|
| basil | `0xFF3A6E57` (was `3A6F57`) | unchanged |
| saffron | `0xFF825E0F` (was `85600F`) | unchanged |
| berry | `0xFFA1305A` | `0xFFEE9BB8` |
| paprika | `0xFF9F4E0F` | `0xFFF0A868` |
| cocoa | `0xFF70482E` | `0xFFD9B093` |
| sea | `0xFF1F6A7A` | `0xFF8FCBD6` |
| blueberry | `0xFF33609E` | `0xFF9DBFF0` |
| lavender | `0xFF5C4FA0` | `0xFFB9B0EE` |

Names (`inkBerry`, `inkPaprika`, `inkCocoa`, `inkSea`, `inkBlueberry`, `inkLavender`):

| | en | it | es | fr |
|---|---|---|---|---|
| berry | Berry | Frutti di bosco | Frutos rojos | Fruits rouges |
| paprika | Paprika | Paprika | Pimentón | Paprika |
| cocoa | Cocoa | Cacao | Cacao | Cacao |
| sea | Sea | Mare | Mar | Mer |
| blueberry | Blueberry | Mirtillo | Arándano | Myrtille |
| lavender | Lavender | Lavanda | Lavanda | Lavande |

- [ ] **Step 1: Write the failing tests.**

In `cook_avatar_test.dart`:

```dart
test('twelve inks, the same for avatars and recipes, readable on both papers', () {
  const keys = ['ink','tomato','basil','saffron','plum','olive','berry','paprika','cocoa','sea','blueberry','lavender'];
  expect(avatarColors.keys, keys);
  expect(avatarColorsNight.keys, keys);
  expect(RecipeIconColors.all, keys);
  expect(AvatarPicker.defaultColorNames.keys, keys);
  for (final k in keys) {
    expect(contrast(avatarColors[k]!, Palette.cream), greaterThanOrEqualTo(5.0), reason: '$k by day');
    expect(contrast(avatarColorsNight[k]!, Palette.nightPaper), greaterThanOrEqualTo(6.0), reason: '$k by night');
  }
});

test('every ink has its own name in the four languages', () {
  for (final locale in AppLocalizations.supportedLocales) {
    final l = lookupAppLocalizations(locale);
    final names = {for (final k in RecipeIconColors.all) inkLabel(l, k)};
    expect(names, hasLength(12), reason: locale.languageCode);
    expect(names.intersection(RecipeIconColors.all.toSet()), isEmpty, reason: 'no raw keys');
  }
});
```

(`contrast` is the WCAG helper already written inside `shell_test.dart`; move it to `test/helpers/` and use it from both.)

Widget tests:
- `'a new ink is drawn in its night colour at night'`: `CookAvatar(avatarKey: 'spoon', colorKey: 'sea')` and `RecipeIcon('pot', colorKey: 'sea')` under `ThemeMode.dark` have colour filter `Color(0xFF8FCBD6)`.
- `'the avatar picker fits a 320 px phone with twelve inks'`: pump `AvatarPicker` in a 320 × 640 surface; `tester.takeException()` is null; every ink option is at least 44 × 44.
- `'the recipe ink picker shows twelve inks, six to a row'`: in the open `RecipeIconMenu`, the twelve `_InkChoice`s sit on exactly two distinct `dy` values.
- In `large_text_test.dart`: the avatar picker and the open recipe icon menu at text scale 2.0 on a 320 px wide surface raise no exception.

- [ ] **Step 2: Run** `cd app && flutter test test/cook_avatar_test.dart test/recipe_screens_test.dart test/large_text_test.dart` — expected: FAIL (six keys, missing getters).

- [ ] **Step 3: Add the strings** to the four `.arb` files after `inkOlive`; run `flutter gen-l10n`.

- [ ] **Step 4: Extend the lists and maps**, `inkLabel`, `defaultColorNames` (English names from the table), `_inkNames`; recompute the contrast comments above both colour maps; update comments that say "six".

- [ ] **Step 5: Run** `cd app && flutter analyze && flutter test` — expected: all pass. If a picker overflows at 320 px or scale 2.0, fix the layout in the picker (it is a `Wrap`; let it wrap), not the test.

- [ ] **Step 6: Commit** — `Inks: six more, for avatars and recipe drawings`

---

### Task 4: Six more recipe drawings and a new salad

**Files:**
- Create: `app/assets/recipe_icons/{rice,legumes,ovendish,greens,burger,saucepan}.svg`
- Replace: `app/assets/recipe_icons/salad.svg`
- Modify: `app/lib/data/models.dart` (`RecipeIcons.all`), `app/lib/ui/widgets/recipe_icon.dart` (`recipeIconLabel`, comments saying "twelve"), `app/lib/l10n/app_{en,it,es,fr}.arb`
- Test: `app/test/recipe_screens_test.dart`, `app/test/large_text_test.dart`

**Interfaces:**
- Produces: `RecipeIcons.all == ['pot','pasta','soup','bread','pizza','fish','meat','salad','cake','biscuits','tart','jar','rice','legumes','ovendish','greens','burger','saucepan']`. `RecipeIcons.fallback` unchanged.

Names (`recipeIconRice`, `recipeIconLegumes`, `recipeIconOvenDish`, `recipeIconGreens`, `recipeIconBurger`, `recipeIconSaucepan`):

| | en | it | es | fr |
|---|---|---|---|---|
| rice | Rice | Riso | Arroz | Riz |
| legumes | Pulses | Legumi | Legumbres | Légumineuses |
| ovendish | Oven dish | Teglia | Fuente de horno | Plat au four |
| greens | Greens | Verdure | Verduras | Légumes verts |
| burger | Burger | Burger | Hamburguesa | Burger |
| saucepan | Saucepan | Pentolino | Cazo | Casserole |

What each drawing shows (redraw cleanly from the sketch of the same name in `docs/superpowers/specs/2026-12-14-more-icons-sketches/`; the sketches fix the idea and composition, not the exact strokes):

- **rice**: a footed bowl from the side, a mound of rice with a few grains, two chopsticks resting top right.
- **legumes**: an open pod on the diagonal with three round peas and a short stem.
- **ovendish**: a dish from the side with two small handles, a bumpy baked top, two wisps of steam.
- **greens**: one large leaf on the diagonal with a midrib and side veins.
- **burger**: bun with seeds, a wavy leaf of lettuce, patty, bottom bun.
- **saucepan**: a pan from the side with one long handle to the right, a wooden spoon standing in it, two wisps of steam. It must not be mistaken for `pot.svg` (lid, two side handles).
- **salad** (replaces the old one): a footed bowl seen from slightly above so the opening is an ellipse; inside, one leaf with a midrib and two tomatoes.

- [ ] **Step 1: Write the failing tests** in `recipe_screens_test.dart`:

```dart
test('eighteen recipe drawings, each a file and a name in the four languages', () {
  expect(RecipeIcons.all, [
    'pot','pasta','soup','bread','pizza','fish','meat','salad','cake','biscuits','tart','jar',
    'rice','legumes','ovendish','greens','burger','saucepan',
  ]);
  for (final k in RecipeIcons.all) {
    final svg = File('assets/recipe_icons/$k.svg').readAsStringSync();
    expect(svg, contains('viewBox="0 0 48 48"'), reason: k);
    expect(svg, contains('stroke-width="2.5"'), reason: k);
    expect(svg, isNot(contains('fill="#')), reason: '$k: lines only');
  }
  // (the existing per-language name check below this now expects 18)
});
```

Widget tests:
- `'a drawing this app does not know is shown as the pot, an unknown ink as ink'`: `RecipeIcon('sushi', colorKey: 'neon')` loads `assets/recipe_icons/pot.svg` with colour filter `Palette.twilightIndigo`, no exception; the same recipe values through the recipe row and through `RecipeIconMenu(selected: 'sushi', color: 'neon', ...)`, opened, raise no exception.
- `'the menu shows eighteen drawings, six to a row'`: in the open `RecipeIconMenu` the eighteen options sit on three distinct `dy` values; on a 320 px wide surface nothing overflows and each option is at least 44 px tall.
- In `large_text_test.dart`: the open menu with eighteen drawings at text scale 2.0 raises no exception (shared with Task 3's case).

- [ ] **Step 2: Run** `cd app && flutter test test/recipe_screens_test.dart` — expected: FAIL (twelve keys, missing files).

- [ ] **Step 3: Draw the seven SVGs.** After drawing, render them together with three existing ones for comparison and look at the result at 28 px and at 96 px:

```bash
rsvg-convert -w 28 app/assets/recipe_icons/rice.svg -o /tmp/rice-28.png   # and so on
```

Each must read at 28 px, sit centred, and match the stroke weight and looseness of its neighbours. Redo any that doesn't.

- [ ] **Step 4: Add the strings** after `recipeIconJar` in the four `.arb` files; `flutter gen-l10n`; extend `RecipeIcons.all` and `recipeIconLabel`; fix the comments that say "twelve" in `recipe_icon.dart` and `recipe_screens_test.dart`.

- [ ] **Step 5: Run** `cd app && flutter analyze && flutter test` — expected: all pass.

- [ ] **Step 6: Commit** — `Recipe drawings: rice, pulses, oven dish, greens, burger, saucepan; a new salad`

---

### Task 5: The apple avatar

**Files:**
- Create: `app/assets/avatars/apple.svg`
- Modify: `app/lib/ui/widgets/cook_avatar.dart` (`avatarKeys`, `avatarLabel`, `AvatarPicker.defaultDrawingNames`), `app/lib/l10n/app_{en,it,es,fr}.arb`
- Test: `app/test/cook_avatar_test.dart`

**Interfaces:**
- Produces: `avatarKeys` ends with `'olives', 'apple'` (fourteen). String `avatarApple`: Apple / Mela / Manzana / Pomme.

The drawing: an apple with a dimple top and bottom, a short stem, one leaf to the right, a small highlight arc on the left; same pen as the other avatars (`app/assets/avatars/tomato.svg` is the closest neighbour, and the apple must not be mistaken for it). Sketch: `docs/superpowers/specs/2026-12-14-more-icons-sketches/apple.svg`.

- [ ] **Step 1: Update the existing test** `'thirteen drawings to pick from…'` to fourteen: the expected list ends `'olives', 'apple'`, the reason strings say 14, and it stays true that `AvatarPicker.defaultDrawingNames.keys == avatarKeys`. The existing `'every drawing renders in every ink'` test then covers apple × twelve inks.

- [ ] **Step 2: Run** `cd app && flutter test test/cook_avatar_test.dart` — expected: FAIL.

- [ ] **Step 3: Draw `apple.svg`**, check it at 24 px and 96 px next to `tomato.svg` as in Task 4. Add the string after `avatarOlives`, `flutter gen-l10n`, extend the list, the label switch and `defaultDrawingNames`.

- [ ] **Step 4: Run** `cd app && flutter analyze && flutter test` — expected: all pass.

- [ ] **Step 5: Commit** — `Avatars: an apple`

---

### Task 6: See it in the app

- [ ] **Step 1:** Run the app (`scripts/local.sh`, with the Task 1 migration applied to the local database). By day and by night, on a phone-sized window: open the profile editor (14 drawings, 12 inks, pick the apple in lavender, save); create a recipe, open the drawing menu (18 drawings, 12 inks), pick the saucepan in paprika, save; check the recipe row, the detail page and the cover on the cream paper.
- [ ] **Step 2:** Screenshot each of those for Stefano. Report anything that looks off instead of fixing it silently.

## Shipping order

The migration goes to production before the app build that offers the new keys; otherwise saving a new drawing or ink is refused.
