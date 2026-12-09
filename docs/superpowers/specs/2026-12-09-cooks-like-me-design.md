# Cooks like me: suggesting people to follow

Date: 2026-12-09 · Status: draft, for Stefano's review (builder-checked, then simplified)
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

1. `/people` opens on **"Cooks you might like"**: up to 10 people I don't
   follow yet, each with a follow button and one line saying **why**:
   - "you both cook: *X* · new to you: *Y*" (from our recipes), or
   - "you both: *spicy, veggie-heavy*" (from our tags)
2. **Taste comes from two sources.**
   1. **My real cooking**: my recipes plus my saved recipes.
   2. **Taste tags** on my page: a fixed list of 8, translated into the 4 UI
      languages, picked in my page's editor, shown on my page to everyone.
      This is what a newcomer with no recipes has to go on.
   - With neither, the list is the most active cooks.
3. Similarity works **across languages** (it/en/es/fr/de/el recipes): a
   shakshuka and uova in purgatorio are near.
4. Everyone else stays one look away, on the same screen: the alphabetical
   list with follow buttons, as today.

## Non-goals

- Recommending **recipes** (only people) in this round.
- Suggestions anywhere but `/people` (no feed cards, no notifications).
- Ingredient-level reasons ("you both use chickpeas"). Possible later.
- Tuning by click feedback, A/B tests, "not interested" buttons.
- A "tap what you'd cook" picker for newcomers (considered, dropped to keep
  this small; tags cover the cold start).
- A novelty term in the score, or special handling of "Make it my way"
  copies (considered, dropped: "similar but not the same" lives in the reason
  line instead).

## Anti-goals

- **Leaking private data.** Whom I follow and what I saved are private (see
  the follows migration). A candidate is described **only by their
  recipes and their public tags**, never their favorites or follows. My
  favorites shape only **my own** suggestions.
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
  cascade, embedding extensions.vector(1024), source_hash text, embedded_at
  timestamptz)`. This is in the private schema, so it's not
  exposed to the API, and only SQL functions read it.
- **Staleness:** a recipe needs (re)embedding when it has no row, or its
  `source_hash` ≠ `md5(recipe_embedding_text(id))`. A function
  `private.recipes_to_embed(limit)` lists them. (Changing the model later
  means emptying the table and running the backfill.)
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
  - Running that backfill once is a **deploy step** (README, next to the
    migrations). Until it has run, the list leans on tags and activity.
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

### Ranking: `public.suggest_cooks()` RPC

`security definer`, `search_path = ''`, for the calling user only
(`auth.uid()`), execute granted to `authenticated` only. It returns up to 10
rows: `id, username, display_name, avatar_key, avatar_color, recipe_count,
shared_tags text[], close_title text, new_title text`.

**One sorted list, no tiers.**

- **My taste m:** the average fingerprint of my recipes plus the recipes I
  saved. Null when I have none with a fingerprint.
- **Candidates:** everyone but me and the people I follow who has at least
  one recipe.
- For each candidate:
  - `sim` = cosine similarity between m and the average fingerprint of their
    recipes (null when either side has none)
  - `shared_tags` = their tags that are also mine
  - `recent` = their recipes in the last 90 days
- **Order by** `sim` desc (nulls last), then number of shared tags desc, then
  `recent` desc, then total recipes desc. Limit 10.
- **Reasons** (only when `sim` is not null):
  - `close_title` = their recipe nearest to m
  - `new_title` = their recipe furthest from m; null when they have only one
    fingerprinted recipe

So someone with recipes gets cooks like them first. A newcomer with only tags
gets people who share them. Someone with nothing gets the most active cooks.
When fingerprints are missing (backfill not run, DeepInfra down), the same
query still returns a useful list.

### Screen: `/people`

- **Spread:** left page "Cooks you might like", right
  page "Everyone": the existing alphabetical list with follow buttons. People
  I follow are in it too, with the hug drawn. That replaces today's
  "Friends / Other cooks" split, since the Friends tab already lists whom I
  follow.
- **Phone:** suggestions, then Everyone, in one scroll.
- **Each suggestion:** the usual `PersonRow` (drawing, name, dotted leader,
  count, follow button), then one pencil line with the reason, plain text:
  - `close_title` present: "you both cook: X · new to you: Y" (without the
    second half when `new_title` is null)
  - else shared tags present: "you both: spicy, veggie-heavy"
  - else no reason line
  - Tapping the row opens their page, as everywhere.
- Following someone from the suggestions keeps them visible, with the hug,
  until the screen reloads (it doesn't jump away under my finger).
- Empty (nobody else has recipes): the pencil note "Nobody to suggest yet.",
  with Everyone below as usual.

### Privacy and security

- `suggest_cooks` is `security definer` because the fingerprints are
  private. It reads only:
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
  - the order: similar cooks first, then shared tags, then activity; 10 at
    most; the right reason columns for each
  - taste tags outside the fixed keys are refused
  - Tests insert hand-made vectors (e.g. 3 meaningful dimensions, zero-padded
    to 1024) so the rankings are predictable.
  - The local runner needs pgvector: `brew install pgvector`, noted in the
    script's header. CI, if any, likewise.
- **Edge function (Deno tests next to the existing ones):** building the
  batch, mapping provider failures to `Fail`, `not_configured` without
  DeepInfra, never embedding text taken from the request.
- **Flutter widget tests (`FakeRepository`):**
  - suggestions show the right reason line (recipes, tags, none)
  - following from a suggestion keeps the row
  - tags in the profile editor and on the page
  - the 4 languages have every new string (the existing `l10n_test`)

## Left to the builder

- Exact SQL shape of the ranking, as long as it returns the columns above. With at most a few thousand recipes, no ANN index is needed:
  a sequential scan is fine.
- Wording of the new strings in it/es/fr (EN given above), following the
  existing tone.
- How the reason line truncates on a phone: one line, ellipsis.
- The tag toggles' look in the editor, reusing the notebook's existing
  word/chip styles.
