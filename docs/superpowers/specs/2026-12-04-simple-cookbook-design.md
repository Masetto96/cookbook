# Simpler recipes, paper look, people search

Date: 2026-12-04 · Status: approved by Stefano ("go ahead")

## Why

The app works, but adding a recipe feels like filling in a form. It should feel
like writing a page in a family cookbook. The look should be paper-like, calm and
easy on the eyes; usefulness first, nothing "modern app". People in the
community should be able to find each other and browse each other's recipes.

## Decisions (from the conversation)

- Remove from recipes: **tags, units, quantity boxes, ingredient/step sections,
  drag-to-reorder, prep/cook minutes, recipe language**. (Last two: Claude's call,
  not objected to.)
- **Ingredients are free text, one per line** (`200 g farina`, `sale q.b.`).
- **Method is free text; each paragraph (blank-line separated) is one step**,
  shown numbered on the recipe page.
- **Keep the servings scaler (option A):** the number at the start of an
  ingredient line is rescaled; lines without a leading number stay unchanged.
- Keep the optional short description ("a few words about it"), at the bottom
  of the editor.
- **Remove collections** entirely (UI, routes, tables).
- **Keep favorites and "I made this" as two separate buttons**, as today.
- **Two categories: savoury (salato) and sweet (dolce).** Required choice in the
  editor, nothing preselected for new recipes (added after the first round).
  Home has an All / Savoury / Sweet switch under the search bar that filters
  recipe results (not people). Recipe page shows the category.
- Keep comments and forks ("make my own version" + "what I changed" note).
- **Search bar finds people and recipes.** People by display name or username
  (shows recipe count, opens their profile); recipes by title, description or
  ingredient. Empty search = latest recipes.

- **Login is email + password for now** (added later the same day): accounts
  are created by hand in the dashboard, no email is sent. The 6-digit email
  code can come back once custom SMTP is configured.
- **Hosted on GitHub Pages** (`.github/workflows/pages.yml`), deployed on every
  push to `main`.

## Non-goals

- No dark mode. No offline mode. No new features beyond the above.
- No data migration: the production database is empty.

## Data model after the change

- `recipes`: drop `tags`, `prep_minutes`, `cook_minutes`, `language`.
  Add `kind text not null default 'savoury' check (kind in ('savoury','sweet'))`.
  Keep `title, description, servings, cover_photo_path, status, fork_note,
  parent_recipe_id`, timestamps.
- `recipe_ingredients`: `recipe_id, position, line text not null (1..200 chars)`.
- `recipe_steps`: `recipe_id, position, body` (no `section`).
- Drop `collections`, `collection_items`.
- `recipe_cards` view: same as now minus the dropped columns (and `total_minutes`).
- RPC `search_recipes(q text, kind text, page_size int, page int)` (no `tag`;
  `kind` null = both); ingredient match on `line`. `recipe_cards` exposes `kind`.
- New RPC `search_people(q text)` → `id, username, display_name, avatar_path,
  recipe_count` (published recipes only), max 10 rows, matches display name or
  username (case-insensitive, contains). Authenticated only.
- `save_recipe_content(target_id uuid, ingredients jsonb, steps jsonb)`:
  ingredients = `[{"line": "..."}]`, steps = `[{"body": "..."}]`.
- `fork_recipe(source_id)` copies the new columns, including `kind`.
- All changes in a new migration; never edit the applied ones.

## Scaler contract (app/lib/ui/format.dart)

```dart
/// Rescales the leading amount of a free-text ingredient line.
/// Returns [line] unchanged when there is no leading number,
/// or when baseServings == servings.
String scaleIngredientLine(String line, int baseServings, int servings);
```

Recognised leading amounts: `3`, `1.5`, `1,5` (keeps the user's decimal
separator), `1/2`, `1 1/2`, `½ ¼ ¾ ⅓ ⅔`, ranges `2-3` / `2–3` (both ends).
Output rounding: values ≥ 50 to the nearest 5; ≥ 10 to whole numbers; below 10
common fractions (¼ ⅓ ½ ⅔ ¾ written as `1/4` etc. if the input used ASCII
fractions, else decimals with one place max), never below the smallest
sensible value (no "0"). The rest of the line is kept byte-for-byte.

## Visual design ("the recipe card")

The subject is a family's handwritten recipe notebook / index cards. One bold
element: **ruled index-card paper** for the recipe itself; everything else quiet.

- Colors: paper `#FBFAF6` (page), card `#FFFEFB`, rule-blue `#C9D6E8`
  (ruled lines), margin-red `#D9A3A3` (one margin/top line on the recipe card
  only), ink `#24365E` (blue-black fountain-pen ink: titles, links, primary
  buttons), graphite `#2E2E33` (body text), pencil `#6B6B70` (secondary text).
  No terracotta, no gradients, no shadows, no cream.
- Type: **Kalam** (handwriting) for recipe titles and the app name only;
  **Literata** for everything else (body 16–17 px, line-height ~1.55). Via the
  `google_fonts` package. Sentence case everywhere; no all-caps labels.
- Layout: single centred column, max ~680 px, left-aligned text. Lists are
  separated by thin rules, not boxed into cards. Ingredient lines sit on ruled
  lines. Steps are numbered (they are a sequence).
- Components: flat. App bar same color as the page, no elevation. Buttons:
  ink-filled primary, ink-outlined secondary, small radius (4). Inputs:
  underline style (like writing on a line), not outlined boxes.
- Motion: none beyond Flutter defaults for navigation.
- Mobile: same column, full width with 16–20 px margins.

## Left to the builder

Exact spacing, empty-state copy (plain, imperative, EN + IT), icon choices.
