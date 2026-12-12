# A Recipes tab for recipes, a Friends tab for people

Date: 2026-12-12 · Status: draft, for Stefano's review
Builds on: taste tags and `suggest_cooks` (`20261211000012_tags.sql`), the
Friends search (2026-12-11-friends-search-design.md).

## Why

Recipes are split across two tabs today: Favorites holds what I saved, and
Friends holds the people I follow above their latest recipes. Finding new
people sits behind a "Find people" link.

Stefano wants one place for recipes and one place for people:

- **Recipes** (it replaces Favorites): what I saved, and what my friends cook,
  ranked by the tastes on my profile when I want.
- **Friends**: the people I follow, and the cooks I might like, right there
  in place of the "Find people" button.

## Goals

1. The Favorites tab becomes **Recipes**, with two lists:
   - **Favorites**: the recipes I saved, with a Savoury / Sweet switch.
   - **From friends**: my friends' recipes, with a For you / Newest switch.
2. **For you** puts the recipes that match my profile's tastes first.
   **Newest** is plain date order.
3. **From friends is never empty** while the cookbook has any recipe other
   than mine: when there are no recipes from people I follow, it shows
   everyone's.
4. The Friends tab shows **people only**: the people I follow, then
   **Cooks you might like** (today's suggestions from `/people`). Friends'
   recipes leave this tab.

## Non-goals

- New ranking signals: only my profile's taste tags and the recipes' tags,
  as `suggest_cooks` already uses. No AI, no likes/views, no precomputed
  scores.
- A reason line on each recipe ("matches your vegetarian"). Possible later.
- An All / Savoury / Sweet filter on From friends (Stefano: one switch per
  list).
- Changing how favorites are stored or how a recipe is saved.

## Anti-goals

- **Leaking private data.** The ranking uses only my own tags and follows,
  and recipes every member can already see (same rule as `suggest_cooks`).
- **New recipes buried.** For you may lift older tagged recipes over newer
  untagged ones; that is why Newest is one tap away.
- **Breaking old app versions.** Installed APKs still call
  `following_recipes(kind, page_size, page)`; that call must keep working.

## Approaches

- **Rank in the database (chosen).** `following_recipes` gains a sort choice
  and does the ranking and the fallback in SQL. Paging (20 at a time, more as
  I scroll) keeps working.
- Sort in the app: it would have to load every friend's recipe before showing
  the first. That breaks paging and slows down as the cookbook grows. Dropped.
- A recommendation system (precomputed scores, AI matching): overkill for a
  cookbook this size, as the tags design already concluded. Dropped.

Layout, chosen by Stefano: on a spread (desktop, tablet) both lists side by
side; on a phone (app or phone browser) one list at a time behind a switch.
The app already picks the layout by screen width (`NotebookLayout.isWide`),
so a phone browser gets the phone layout with no extra work.

## Decisions

### Database (one new migration)

Replace `public.following_recipes` with:

```
following_recipes(kind text default null,
                  page_size integer default 20,
                  page integer default 0,
                  sort text default null)   -- null | 'newest' | 'for_you'
returns setof public.recipe_cards
```

- Drop the old three-argument function and create this one in the same
  migration. Old APKs name only the first three arguments, so PostgREST
  still finds it.
- **`sort` null means an old APK** (my call): exactly today's behaviour, my
  friends' recipes only, newest first, `kind` filter, **never the
  fallback**. Old APKs show these recipes on their Friends tab with no way
  to say they aren't from friends, so strangers' recipes must not appear
  there.
- **With `sort` given (the new app), which recipes:**
  - the recipes of the people I follow, when they have at least one;
  - otherwise, everyone's recipes except mine (the fallback: I follow nobody,
    or nobody I follow has written anything yet).
  - The new app always passes `kind` null, so the fallback test counts all
    of my friends' recipes.
- If the cookbook has no recipe but mine, the list is empty and shows a
  short pencil note (the only empty case).
- **Order:**
  - `newest`: `created_at desc`, as today.
  - `for_you`: the number of the recipe's `tags` that are in my profile's
    `taste_tags`, most first; then `created_at desc`. Profile-only tastes
    (sweet_tooth, crowd, learning) never match a recipe, as in
    `suggest_cooks`. With no tastes of my own, every score is 0 and For you
    equals Newest.
  - Both end with `id` as the last tiebreaker, so paging never repeats or
    skips a recipe.
  - Any other non-null `sort` value is treated as `newest`.
- Unchanged: `security invoker`, `search_path = ''`, page size capped at 50,
  execute for `authenticated` only.
- The app needs to know when the fallback is in use (to say so; see
  Screens). How it learns that is left to the builder (see the end).

### Recipes tab

- Replaces the Favorites tab: the same place in the tabs, the label
  **"Recipes"** in four languages (it "Ricette", es "Recetas", fr
  "Recettes"). No clash with my own tab: that one shows my drawing and my
  name, and reads "My recipes" only for a moment while my profile loads.
- Route `/recipes`. Today `/recipes` redirects to `/friends`; that redirect
  goes and `/recipes` becomes the real route. `/favorites` redirects to it,
  so old links and bookmarks still work.
- `NotebookTab.favorites` becomes `NotebookTab.recipes`; `FavoritesScreen`
  becomes `RecipesScreen`.

**Spread (two pages):**

```
Left page                     Right page
Recipes                       From friends
Favorites                     [For you | Newest]
[Savoury | Sweet]               Dal · Ana
  Lasagne                       Chili · Marco
  Risotto                       …more as I scroll
```

- Left: the title, the "Favorites" heading, a Savoury / Sweet switch
  (**opens on Savoury**; Stefano), then only that kind. The "Find by name"
  filter stays, from `kFilterFrom` favorites as today, and filters within
  the chosen kind.
- Right: the "From friends" heading, the For you / Newest switch, then the
  recipes, loading more as I scroll.

**Phone:**

```
Recipes
[Favorites | From friends]
[For you | Newest]          ← or [Savoury | Sweet] under Favorites
  Dal · Ana
  …
```

- One list at a time behind a Favorites / From friends switch, **opening on
  From friends** (the part that changes from day to day).
- Under Favorites: Savoury / Sweet (opens on Savoury) and the name filter.
  Under From friends: For you / Newest.

**Both layouts:**

- For you / Newest **opens on For you** and is remembered on the device
  (`shared_preferences`, like the day/night choice). The other switches are
  not remembered.
- Switches reuse the look of the existing `KindChoice`.
- **Fallback note:** when From friends shows everyone's recipes, a pencil
  note above them, "You don't follow anyone with recipes yet, so here's what
  everyone is cooking", tapping through to the Friends tab.
- Empty Favorites: today's note (`noFavorites`). A kind with none: a short
  pencil note ("No sweet favorites yet").
- Reloads on `recipesChanged`, on `followsChanged`, and when my tastes change
  (`myProfile`). Pull to refresh on a phone, as today.

### Friends tab

```
Left page                     Right page
Friends                       Cooks you might like
[Search friends]              (Pick your tastes… ›)   ← only with no tastes
  Ana                           Marco      [Follow]
  Lúcia                           5 vegetarian, 2 spicy recipes
  …                             …
                                Everyone ›
```

- **Left page:** the title, the friend search (past 3 friends, as today), and
  every friend. The "Find people ›" link on the title line goes away.
- **Right page:** "Cooks you might like", built like the left page of
  `/people` today: the no-tastes note to `/me`, up to 10 suggestions with
  follow buttons and their reason line. Under them, **"Everyone ›"** opens
  `/people`.
- **Phone:** the title, the search, the first 3 friends and "See all N people
  ›" as today, then Cooks you might like and "Everyone ›".
- **Following nobody:** a pencil note ("Follow a few cooks to see their
  recipes under Recipes") replaces the friend rows. The suggestions
  sit right under it; no big Find people button.
- Following someone from a suggestion: they join the friend list at once; the
  suggestion stays where it is, hugging, until the tab reloads (as on
  `/people` today).
- Friends' recipes and the All / Savoury / Sweet switch leave this tab.

### `/people`

- Becomes **Everyone** only: the alphabetical list with follow buttons,
  people I follow included with the hug. The suggestions move to the Friends
  tab, so they are not shown twice.
- Reached from "Everyone ›" and from "See all N people ›".

## Testing

- **SQL** (`supabase/tests/rls_test.sql`, plain local Postgres, see the
  running-RLS-tests notes):
  - `newest` returns my friends' recipes newest first.
  - The old three-argument call still works, filters by kind, and never
    falls back: following people with no recipes, it returns nothing.
  - `for_you` puts more matching tags first, then newer; with no tastes it
    equals `newest`.
  - Following nobody, or only people with no recipes: everyone's recipes,
    never mine.
  - Paging through `for_you` with ties returns every recipe once.
- **Flutter widget tests** (`FakeRepository`):
  - Recipes, spread: Favorites opens on Savoury and switches to Sweet; From
    friends opens on For you and switches to Newest.
  - Recipes, phone: opens on From friends; switching to Favorites shows
    Savoury / Sweet.
  - For you / Newest is remembered.
  - The fallback note shows when the list is everyone's.
  - `/favorites` opens Recipes.
  - Friends: no recipes, suggestions with reasons, "Everyone ›" opens
    `/people`, the following-nobody note; `/people` without suggestions.
  - The four languages have every new string (`l10n_test`).

## Left to the builder

- **How the app learns the fallback is in use:** a cheap separate check
  (e.g. a small `follows_anyone_with_recipes()` RPC) or a column on the rows.
  `following_recipes` returns `setof recipe_cards`, so a column means
  changing its return type; pick what stays simplest.
- The exact SQL of the ranking, as long as it meets the rules above.
- Wording in en/it/es/fr, following the existing tone and the
  inclusive-language rule (it `*`, es `-e`, fr `·`; French uses tu). Old
  strings that no longer appear (friends' recipe empty notes, Find people
  link) can be removed.
- The Recipes tab icon (today `favorite_border`; something like an open book
  reads better).
- Sharing code between the Friends tab and `/people` for the suggestion rows
  (pulling `_suggested` and `_reason` out into a widget).
