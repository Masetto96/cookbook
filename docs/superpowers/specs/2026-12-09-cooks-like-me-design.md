# Tags: on recipes, in search, on profiles, and for suggesting cooks

Date: 2026-12-11 · Status: draft, for Stefano's review
Branch: `feature/taste-tags` (worktree `../cookbook-taste-tags`)
Builds on: "Find people" on the Friends title line (develop, 1e772dc), which
opens `/people`.
Replaces the 2026-12-09 draft of this file, which used AI embeddings.

## Why

Three wishes share one mechanism:

- **Search by category.** "Show me something vegetarian."
- **A richer profile.** Say what kind of cook you are.
- **Find people who cook like you.** The cookbook should open to the public
  later; a newcomer will follow nobody and face strangers. "Find people"
  today is an alphabetical list.

One fixed list of tags serves all three. A veggie lover sees the people with
the most vegetarian recipes.

## Goals

1. **Recipes have tags** from a fixed list, ticked by the author in the
   editor and shown on the recipe page.
2. **Search filters by tag.** On the Search tab, tapping a tag shows only the
   recipes that carry it. It combines with the words typed and with
   All / Savoury / Sweet.
3. **Profiles have tags** from the same list, worded as tastes, plus a few
   profile-only ones. They're picked in my page's editor and shown on my page
   to everyone.
4. **`/people` opens on "Cooks you might like"**: up to 10 people I don't
   follow, ranked by how many of their recipes carry my tags, each with the
   reason ("5 vegetarian, 2 spicy recipes"). Everyone else stays on the same
   screen, alphabetical, as today.

## Non-goals

- AI of any kind: no embeddings, no AI tagging of imported recipes. (The
  import functions could tick tags in the draft later.)
- Free-text tags. (Recipes had them until the "simplify" migration; a fixed
  list avoids the mess.)
- Tagging existing recipes for their authors. They start untagged until
  edited, so filters and suggestions are thin at first. Accepted.
- Recommending recipes; suggestions anywhere but `/people`.

## Anti-goals

- **Leaking private data.** Whom I follow and what I saved stay private. The
  ranking uses only my own tags and follows, and other people's recipes and
  profile tags, which every member can see anyway.
- A tag list so long that ticking becomes a chore.

## Approaches

- **One list, two wordings, some tags profile-only (chosen by Stefano).**
  Each connected tag has a recipe label and a profile label over the same
  key, so a profile matches recipes with no mapping table.
- Two unrelated lists (recipe categories, profile personality): matching
  would need a hand-kept mapping, or only compare profile with profile.
  Dropped.
- AI embeddings of recipe text (the earlier draft): matches dishes by meaning
  across languages, but adds an edge function, a vector extension and a
  backfill for a cookbook with a handful of members. Dropped as overkill.
  It can replace the sorting inside `suggest_cooks` later without changing
  the screen.
- Matching on dish drawings: Stefano didn't like it. Dropped.

## Decisions

### The list

Keys are stored; labels are translated in the app (it/en/es/fr).

| Key | On a recipe | On a profile |
|---|---|---|
| `vegetarian` | Vegetarian | Vegetables |
| `vegan` | Vegan | Vegan |
| `gluten_free` | Gluten-free | Gluten-free |
| `fish` | Fish | Fish |
| `meat` | Meat | Meat |
| `spicy` | Spicy | Spicy |
| `quick` | Quick | Quick dinners |
| `slow` | Slow | Slow cooking |
| `baking` | Baking | Bread & baking |
| `sweet_tooth` | – | Sweets |
| `crowd` | – | Big tables |
| `learning` | – | Learning |

Plain words, as jotted in a notebook: the heading does the framing, not the
tag (Stefano, 2026-12-11: the first list, "Veggie lover", "Likes it hot",
sounded machine-written).

Nine connected, three profile-only.

### Database (one migration)

- `recipes.tags text[] not null default '{}'`, checked to be a subset of the
  nine connected keys; GIN index.
- `profiles.taste_tags text[] not null default '{}'`, checked to be a subset
  of all twelve.
- Both are deduplicated on write, like utensils.
- `search_recipes` gains `tag text default null`: when given, only recipes
  whose `tags` contain it. `tags` is appended to the `recipe_cards` view, so
  every list and the recipe page get them with the card.
- Existing RLS already covers both columns (authors write their recipes,
  members write their own profile).

### Ranking: `public.suggest_cooks()` RPC

`security invoker` (everything it reads is already visible to members),
`search_path = ''`, no arguments. It returns up to 10 rows: `id, username,
display_name, avatar_key, avatar_color, recipe_count, matches jsonb,
shared_tags text[]`.

- **Candidates:** everyone but me and the people I follow who has at least
  one recipe.
- For each candidate:
  - `matches` = for each of **my connected tags**, how many of their recipes
    carry it, most first, zeros left out: `[{"tag":"vegetarian","n":5}, …]`
  - `match_total` = the sum of those counts
  - `shared_tags` = their profile tags that are also mine
  - `recent` = their recipes in the last 90 days
- **Order by** `match_total` desc, then number of shared tags desc, then
  `recent` desc, then total recipes desc. Limit 10.

So a veggie lover sees the people with the most vegetarian recipes. While
recipes are still untagged, shared profile tags decide. With no tags of my
own, the list is the most active cooks.

### Screens

- **Recipe editor:** a row of the nine recipe tags as toggles, near
  savoury/sweet and utensils.
- **Recipe page:** its tags as small pencil words. Nothing when there are
  none.
- **Search tab:** under All / Savoury / Sweet, the nine tags as a row of
  words. One at a time; tapping the chosen one clears it. It works with an
  empty search too ("latest vegetarian from everyone").
- **My page's editor:** the twelve profile tags as toggles.
- **Anyone's page:** their tags under the bio, as small words.
- **`/people`:**
  - Spread: left page "Cooks you might like", right page "Everyone" (the
    existing alphabetical list with follow buttons; people I follow are in it
    with the hug drawn). That replaces today's "Friends / Other cooks" split,
    since the Friends tab already lists whom I follow.
  - Phone: suggestions, then Everyone, in one scroll.
  - Each suggestion: the usual `PersonRow`, then one pencil line with the
    reason:
    - `matches` not empty: the top two, in recipe wording: "5 vegetarian,
      2 spicy recipes"
    - else `shared_tags` not empty: in profile wording: "like you: Bread & baking,
      Sunday cook"
    - else nothing
  - When I have no tags: a pencil note above the list, "Pick your tastes on
    your page for suggestions that fit you", which opens `/me`.
  - Following someone from the suggestions keeps the row, with the hug, until
    the screen reloads.

## Testing

- **SQL (`supabase/tests/rls_test.sql`)**, on a plain local Postgres (no new
  extensions):
  - unknown tags are refused on recipes and on profiles; a profile-only key
    is refused on a recipe
  - `search_recipes` with a tag, alone and combined with words and kind
  - `suggest_cooks` never returns me or people I follow
  - the order: recipe matches first, then shared profile tags, then activity;
    10 at most; `matches` holds the right counts
- **Flutter widget tests (`FakeRepository`):**
  - tags in the recipe editor are saved, and show on the recipe page
  - the Search tag filter narrows the list and clears
  - profile tags in the editor and on the page
  - each kind of reason line on `/people`, and the note without tags
  - the 4 languages have every new string (the existing `l10n_test`)

## Left to the builder

- Wording in it/es/fr, following the existing tone and the inclusive-language
  rule (it `*`, es `-e`, fr `·`).
- The look of the toggles and tag words, reusing the notebook's existing
  word-choice styles; how long rows wrap or scroll on a phone.
- The exact SQL of the ranking, as long as it returns the columns above.
