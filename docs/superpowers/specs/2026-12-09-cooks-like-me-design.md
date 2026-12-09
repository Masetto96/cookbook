# Cooks like me: suggesting people to follow

Date: 2026-12-09 · Status: draft, for Stefano's review (builder-checked)
Branch: `feature/taste-tags` (worktree `../cookbook-taste-tags`)
Builds on: "Find people" on the Friends title line (develop, 1e772dc), which
opens `/people`.

## Why

The cookbook should open to the public later. A newcomer will then meet
strangers, follow nobody, and see an empty Friends tab. "Find people" today is
an alphabetical list of everyone: fine among family, useless among strangers.

Stefano wants it to **discover people who cook like you, to get ideas:
similar, but not the same.** That makes it a small recommender. It suggests
cooks whose food is close to yours, and favours those who also cook things you
don't.

## Goals

1. `/people` opens on **"Cooks you might like"**: a ranked list of up to 10
   people I don't follow yet. Each has a follow button and **why**:
   - "you both cook: *their recipe closest to mine*"
   - "new to you: *their recipe furthest from mine*"
   - or, when only tags are known, "you both: *spicy, veggie-heavy*"
2. **Taste comes from three layers, combined as a cascade.** Stefano asked for
   all three.
   1. **Taste tags** on my page: a fixed list of 8, translated into the 4 UI
      languages, picked in my page's editor, shown on my page to everyone.
   2. **"Tap what you'd cook"**: shown on `/people` when I have no taste yet.
      About 9 varied recipes; the ones I tap become **saved recipes**
      (favorites). I can skip it.
   3. **My real cooking**: my recipes plus my saved recipes. This
      takes over as soon as it exists and keeps learning.
   - Fallback when nothing is known (skipped, no tags): the most active cooks.
3. Similarity works **across languages** (it/en/es/fr/de/el recipes): a
   shakshuka and uova in purgatorio are near.
4. Everyone else stays one look away, on the same screen: the alphabetical
   list with follow buttons, as today.

## Non-goals

- Recommending **recipes** (only people) in this round.
- Suggestions anywhere but `/people` (no feed cards, no notifications).
- Ingredient-level reasons ("you both use chickpeas"). Possible later.
- Tuning by click feedback, A/B tests, "not interested" buttons.

## Anti-goals

- **Leaking private data.** Whom I follow and what I saved are private (see
  the follows migration). A candidate is described **only by their
  recipes and their public tags**, never their favorites or follows. My
  favorites shape only **my own** suggestions.
- **Lookalikes only.** A list of people who cook exactly what I cook defeats
  the point ("similar but not the same").
- **Suggestions that break when the AI is down.** Without fingerprints the
  screen still works (tags, then the most active cooks).
- Sending anything but recipe text to the AI provider (no names, no emails).

## Approaches (Stefano picked A)

- **A. Meaning-based fingerprints (embeddings) — chosen.** Each
  recipe's title, description and ingredient lines go through a multilingual
  embedding model (DeepInfra, already used by the import features; the
  `DEEPINFRA_API_KEY` secret is set in production). The vectors are stored in
  Postgres with pgvector, and the ranking is SQL. Works across languages; the
  reasons fall out of recipe-to-recipe distances.
- B. AI-normalised ingredient names + weighted overlap. Very explainable, but
  misses dish-level similarity and drifts ("parmesan" vs "parmigiano").
  Dropped for now; could add reasons later.
- C. Plain text/trigram matching, no AI. Can't match across languages. Dropped.

## Decisions

There are no drafts: since `20261208000006_no_drafts.sql`, every saved recipe
is visible to all members. Below, "a recipe" means any recipe, and "recent"
uses `recipes.created_at`.

### Fingerprints

- **Model:** `BAAI/bge-m3` on DeepInfra's OpenAI-compatible
  `POST /v1/openai/embeddings`: multilingual, 1024 dimensions, about $0.01
  per 1M tokens. Cosine similarity.
- **Only DeepInfra.** Groq has no embeddings. Without `DEEPINFRA_API_KEY`
  the function answers `503 not_configured` and the app shows the fallbacks.
- **What gets embedded** (every recipe): `title`, then `description`, then the ingredient
  lines, one per line, in position order. Built by **one SQL function**
  (`private.recipe_embedding_text(recipe_id)`) so the text and its hash can't
  disagree. Steps are left out: they're long and add little about *what* is
  cooked.
- **Storage:** `private.recipe_embeddings (recipe_id pk → recipes on delete
  cascade, embedding extensions.vector(1024), source_hash text, model text,
  embedded_at timestamptz)`. This is in the private schema, so it's not
  exposed to the API, and only SQL functions read it.
- **Staleness:** a recipe needs (re)embedding when it has no row, or its `source_hash` ≠ `md5(recipe_embedding_text(id))`, or `model`
  differs. A view or function `private.recipes_to_embed(limit)` lists them.
- **Who embeds (self-healing, no DB webhook):** a new edge function
  **`embed-recipes`**.
  - It checks the caller is signed in (`requireUser`), takes up to 20 recipes
    from `private.recipes_to_embed`, makes one batched embeddings call, and
    upserts the results with the service role.
  - It returns `{embedded: n, remaining: bool}`.
  - The app calls it fire-and-forget **after every recipe save** and **when
    `/people` opens**.
  - So existing recipes get backfilled as people use the app, and a failed
    call is retried on the next one. A one-off backfill is just calling it
    until `remaining` is false.
  - *Builder-check call:* running that backfill once is a **deploy step**
    (README, next to the migrations), not optional. Until it has run, taste
    suggestions are thin and the list is topped up from the lower tiers (see
    Ranking).
  - The function never takes recipe text from the caller: it reads it from the
    database, so a member can't put arbitrary text into another recipe's
    fingerprint.

### Taste tags

- `profiles.taste_tags text[] not null default '{}'`, checked to be a subset
  of the fixed keys:
  `veggie, cheese, spicy, sweet_tooth, quick, slow, fish, baking`
  (EN labels: Veggie-heavy, Cheese lover, Spicy, Sweet tooth, Quick
  weeknights, Slow cooking, Fish & seafood, Baking).
  - These are **keys**, translated in the app. The database never stores a
    label.
- They're edited in my page's editor as toggles, and shown on anyone's page
  under the bio, as small words. Nothing shows when there are none.

### "Tap what you'd cook"

- **When it shows** (*builder-check call*): on `/people` when I have
  **written nothing and saved nothing at all**, whether or not anything has a
  fingerprint yet, **and** I haven't skipped it on this device (a
  `SharedPreferences` flag).
  - This way a member with recipes is never pushed through it on deploy day,
    or while DeepInfra is down. Ticks become real favorites, so it must only
    show to genuine newcomers.
  - `suggest_cooks` doesn't decide this. The app asks one small RPC,
    `my_taste_state()`, which returns `{recipes: int, saved: int}`.
- **What it offers:** 9 recipes by other people (fingerprints not needed): 6
  savoury and 3 sweet, each from a different author where possible, picked at
  random. One RPC: `taste_starters()`.
  - Fewer than 9 recipes in the cookbook: show what there is. None: skip
    straight to the suggestions.
- **What tapping does:**
  - Tapping toggles a tick.
  - "Show me cooks ›" saves the ticked ones with the existing `setFavorite`,
    then loads the suggestions.
  - "Skip" sets the flag and shows the suggestions (tags or the fallback).

### Ranking: `public.suggest_cooks()` RPC

`security definer`, `search_path = ''`, for the calling user only
(`auth.uid()`), execute granted to `authenticated` only. It returns up to 10
rows: `id, username, display_name, avatar_key, avatar_color, recipe_count,
shared_tags text[], close_title text, close_recipe_id uuid, new_title text,
new_recipe_id uuid, basis text` (`'taste' | 'tags' | 'active'`).

- **My seed set S:** my recipes plus the recipes I saved (not my
  own), that have fingerprints. **My taste m** = the average of S.
- **Candidates:** everyone but me and the people I follow who has at least
  one recipe.
- **If S is non-empty (`basis = 'taste'`)**, for a candidate p with
  fingerprinted recipes R:
  - `sim = 1 − cos_distance(m, avg(R))`
  - for each r in R, `near(r) = max over s in S of cos_sim(r, s)`
  - `novelty = 1 − avg(near(r))`
  - **`score = 0.7·sim + 0.3·novelty + 0.05·|shared tags|`**
  - `close` = the r with the highest `near(r)`; `new` = the r with the
    lowest `near(r)`. When R has one recipe, `new` is null.
  - *Builder-check call:* p's recipes whose `parent_recipe_id` is in S
    (their "Make it my way" of something I wrote or saved) are **left out of R
    entirely**: out of `sim`, `novelty`, `close` and `new`. They're the
    clearest case of "the same", and counting them would push lookalikes up.
    A candidate left with no R drops out of this tier.
- **Tags tier (`basis = 'tags'`):** people with at least one shared tag, by
  number of shared tags, then recipes in the last 90 days.
- **Active tier (`basis = 'active'`):** by recipes in the last 90 days, then
  total.
- **Topping up** (*builder-check call*): the tiers are filled **in order,
  taste → tags → active, until there are 10 rows**. Nobody appears twice: a
  person keeps their highest tier. Each row carries its own `basis`, so one
  list can mix reason lines.
  - This keeps the list useful during the backfill, when DeepInfra is down, or
    when nobody shares my tags.
  - The taste tier needs S non-empty; the tags tier needs me to have tags.
- The weights are a starting point. They live as constants at the top of the
  function, with a comment.

### Screen: `/people`

- **Spread:** left page "Cooks you might like" (or the starter picks), right
  page "Everyone": the existing alphabetical list with follow buttons. People
  I follow are in it too, with the hug drawn. That replaces today's
  "Friends / Other cooks" split, since the Friends tab already lists whom I
  follow.
- **Phone:** suggestions, then Everyone, in one scroll.
- **Each suggestion:** two rows tall. The usual `PersonRow` (drawing, name,
  dotted leader, count, follow button), then one pencil line with the reason:
  - `basis = 'taste'`: "you both cook: X · new to you: Y", where X and Y open
    their recipes
  - `basis = 'tags'`: "you both: spicy, veggie-heavy"
  - `basis = 'active'`: no reason line
- Following someone from the suggestions keeps them visible, with the hug,
  until the screen reloads (it doesn't jump away under my finger).
- Empty (nobody else has recipes): the pencil note "Nobody to suggest yet.",
  with Everyone below as usual.

### Privacy and security

- `suggest_cooks` and `taste_starters` are `security definer` because the
  fingerprints are private. They read only:
  - my own favorites, my own follows and my own tags (via `auth.uid()`)
  - other people's recipes (all visible to members anyway) and public tags
- No function takes a user id as an argument.
- `embed-recipes` uses the service role server-side only. The client never
  sees fingerprints.

## Testing

- **SQL (`supabase/tests/rls_test.sql`)**, on a plain local Postgres:
  - `authenticated` can't read `private.recipe_embeddings`
  - `suggest_cooks` never returns me or people I follow
  - it uses another member's recipes but never their favorites
  - the cascade and top-up: taste → tags → active, no duplicates, 10 at
    most
  - p's forks of my recipes are left out of the ranking and the reasons
  - taste tags outside the fixed keys are refused
  - Tests insert hand-made vectors (e.g. 3 meaningful dimensions, zero-padded
    to 1024) so the rankings are predictable.
  - The local runner needs pgvector: `brew install pgvector`, noted in the
    script's header. CI, if any, likewise.
- **Edge function (Deno tests next to the existing ones):** building the
  batch, mapping provider failures to `Fail`, `not_configured` without
  DeepInfra, never embedding text taken from the request.
- **Flutter widget tests (`FakeRepository`):**
  - the starter picks appear only without taste and before skipping; ticked
    ones are saved as favorites
  - suggestions show the reason line for each basis
  - following from a suggestion keeps the row
  - tags in the profile editor and on the page
  - the 4 languages have every new string (the existing `l10n_test`)

## Left to the builder

- Exact SQL shape of the ranking (CTEs, `lateral`), as long as it returns the
  columns above. With at most a few thousand recipes, no ANN index is needed:
  a sequential scan is fine.
- Wording of the new strings in it/es/fr (EN given above), following the
  existing tone.
- How the reason line truncates on a phone: one line, ellipsis.
- The tag toggles' look in the editor, reusing the notebook's existing
  word/chip styles.
