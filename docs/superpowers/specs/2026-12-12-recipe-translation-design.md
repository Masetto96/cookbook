# Recipe translation

Design. Two pieces: a Translate button on the recipe page (DeepL), and
imported recipes arriving in metric units.

## Why

The cookbook has become mixed-language. A recipe may be in English because
its author chose to write it that way (an Italian writing in English, say),
and members who don't read English can't cook from it. Today only the tags
cross languages (keys stored, labels translated in the app); everything the
cook wrote stays in the language it was written in. Recipe translation was
listed as "a separate project later" in the four-languages design
(2026-12-07); this is that project.

Success: a member opens a recipe written in a language they don't read,
taps once, and reads it in their app language, with quantities they can
cook from.

## Goals

- On a recipe in another language, a **Translate** button, worded in the
  reader's language (*"Traduci in italiano"*). One tap translates the
  recipe in place, into the reader's app language (it, en, es, fr).
- Translated: description, ingredient lines, steps, and the "what I
  changed" note on a variation (`fork_note`).
- Not translated: the title (the dish keeps one name everywhere, including
  the recipe list), tags (already in the reader's language), comments,
  names.
- After translating, a line under the header: *"Tradotto dall'inglese ·
  mostra l'originale"*; the link goes back to the author's words.
- A recipe you translated opens translated next time (on that device),
  until you choose the original.
- Translations are saved and shared: the first reader waits for DeepL,
  every later reader in that language gets it at once.
- When the author edits the recipe, the saved translation no longer
  counts; the next tap translates the new text.
- Recipes imported from a link arrive in metric: cups, ounces, pounds,
  °F become g, ml, °C, with the original in brackets
  (*"120 g (1 cup) flour"*, *"180 °C (350 °F)"*).

## Non-goals

- Translating comments.
- Translating titles, in the list or on the recipe.
- Translating ahead of time (on save, into every language).
- German and Greek (the database accepts them, the app doesn't offer them).
- Converting units of recipes already in the cookbook, or of recipes
  typed in by hand.
- Sharing "opens translated" across a member's devices.

## Anti-goals

- **An AI translating.** Stefano chose DeepL over the language model the
  import functions use: translation must not go through an LLM.
- A translation that disagrees with the current original (stale after an
  edit).
- A translation that loses or changes a quantity, time or temperature, or
  drops a step.
- The DeepL key reaching the app.
- Running up a bill: the free plan only. When its monthly quota
  (500,000 characters) runs out, translation stops until next month; it
  never moves to paid.

## Constraints

- DeepL API Free: 500,000 characters/month, `api-free.deepl.com`. DeepL's
  free terms allow it to keep submitted text for a while to improve its
  translator; Stefano accepted that for recipes (2026-12-12). Stefano
  signs up (whether a card is asked for is unconfirmed).
- Supabase free plan (no Pro features).
- The recipe language is not stored (the column was dropped on purpose,
  `20261204000003_simplify.sql`); this design doesn't bring it back.
- Members can read every recipe (`recipes: members can read`, `using
  (true)`).
- UI strings in it/en/es/fr, all four (`l10n_test`), inclusive wording:
  gender-neutral, French uses *tu*.
- Servings scaling (`scaleIngredientLine`) works on the numbers in an
  ingredient line; it must keep working on translated lines.

## Approaches

- **A. Translate on the first tap, save it, share it** (chosen). A
  `translate-recipe` edge function holds the DeepL key, keeps one saved
  translation per recipe and language, and only calls DeepL when there is
  none or it's stale. One wait per recipe per language; quota spent once.
- B. Translate on every tap, save nothing. No table, but every reader
  waits every time and every tap spends quota. Little saved in exchange.
- C. Translate every recipe into all four languages on save. Instant, but
  translates recipes into languages nobody reads them in, retranslates
  three times on every edit, needs a backfill. Overkill for a handful of
  members.
- Dropped: the phone's own translator (ML Kit on-device). Free and
  offline, but no web build.
- Translator: DeepL, not the LLM already wired up for voice and link
  imports (Stefano's choice; see Anti-goals). That's possible because unit
  conversion moved to import time (Stefano's idea): translation is words
  only.

## The design

### Translate button (app)

- **When it shows:** the app guesses the recipe's language from its text
  (description, ingredients, steps) with a small detector in the app,
  limited to it/en/es/fr. The button shows when the guess isn't the app
  language. When the detector can't tell, the button shows (DeepL detects
  the source itself; see below).
- **On tap:** the button shows it's working; the app calls
  `translate-recipe` with the recipe id and the app language; the
  description, ingredients, steps and `fork_note` are swapped for the
  translation in place. The title, author, tags, utensils, servings line,
  variations and comments stay as they are.
- **The line:** under the header, *"Tradotto dall'inglese · mostra
  l'originale"* (source language from the function's answer, named in the
  reader's language). "Show the original" swaps back and shows the button
  again.
- **Remembering:** recipe ids the reader left translated are kept on the
  device (`shared_preferences`); such a recipe opens and fetches its
  translation without a tap. "Show the original" removes it.
- **Already in your language:** if DeepL says the source *is* the reader's
  language (the detector guessed wrong), no translation is shown and a
  short pencil note says the recipe is already in their language.
- **Make it my way and Copy recipe** (Stefano's choice): they use what the
  reader is looking at. On a translated page, the editor for a new version
  starts from the translated description, ingredients and steps (the
  title stays the original), and the copied text is the translated
  recipe. After "show the original", both use the original, as today.
  The editor currently reloads the source recipe by id (`forkOf`), so the
  translated texts have to be handed to it.
- **Failures:** quota used up, DeepL or network down: a short pencil note
  ("Translation isn't available right now, try again later"), the original
  stays. Nothing else on the page changes.

### `translate-recipe` function

- Input: `recipe_id`, `language` (`it|en|es|fr`; anything else rejected).
  Signed-in members only (members can read every recipe).
- Reads the recipe's description, `fork_note`, ingredient lines and step
  bodies, and computes a fingerprint of that text (a hash).
- If `recipe_translations` has a row for (recipe, language) with the same
  fingerprint, returns it.
- Otherwise sends the texts to DeepL in one request (one text per field,
  per ingredient line, per step, so lines and steps come back one for
  one), target language as below, `formality: prefer_less` (so *tu* in
  it/es/fr). Saves the result with the fingerprint and DeepL's detected
  source language (replacing an older row), and returns it.
- **Source language** (call made in the design, revised after review):
  the saved translation is shared by every member, so the function never
  trusts the app for it. The first request sends every text without a
  `source_lang`; DeepL detects each text, and the language holding most
  of the characters is the recipe's. If that isn't one of the four, the
  answer is "not available" and nothing is saved. Lines DeepL detected as
  another language (typically short ones: "2 eggs", "sale q.b.") are sent
  again in one more request with `source_lang` set to the recipe's
  language, and those results are used. The app still sends its
  detector's guess; the function uses it only to answer "same language"
  straight away when the guess equals the target (no DeepL call, nothing
  saved), and otherwise ignores it.
- If the source equals the target, answers "same language" and saves a
  "same language" row for that fingerprint (no translated fields), so
  later taps don't spend quota again.
- **Numbers check, at run time** (call made in the design): for each line
  (description, ingredient, step, note) the function compares the numbers
  in the original and in DeepL's version, after normalising "1,5"/"1.5",
  "½"/"1/2" and spacing; order may change. A line that fails keeps its
  original text in the saved translation. The rest of the recipe stays
  translated; the quota is spent once and the result is saved like any
  other, so the check runs once per recipe and language.
- Returns: the translated fields, the source language, and whether it came
  from the saved copy.
- The key is a function secret (`DEEPL_API_KEY`), like the other functions'
  keys.

### `recipe_translations` table

- One row per (recipe, language): source fingerprint, source language,
  translated description, `fork_note`, ingredient lines, step bodies,
  created at. Deleted with the recipe.
- Members can read; only the function writes (service role); no insert,
  update or delete policy for members.

### Import in metric

- `link-recipe`'s `SYSTEM_PROMPT` (recipes found online): instead of
  "quantities and units as written", convert cups, fl oz, oz, lb, sticks
  of butter and °F to g, ml and °C, original in brackets; leave metric
  units and "q.b."-style amounts as they are. Keep every other rule.
- `FAMILY_PROMPT` (a family member's own document) keeps the writer's
  words, units included.
- The person importing reviews the draft in the editor before saving, as
  today.
- **Servings scaling and the brackets** (call made in the design):
  `scaleIngredientLine` scales only the leading amount, so "120 g (1 cup)
  flour" at double servings would read "240 g (1 cup)". When the servings
  differ from the recipe's, a bracketed amount right after the leading
  amount is hidden (on the page and in the copied text); at the recipe's
  own servings it shows. The import prompt writes the original exactly as
  "<metric> (<original>) <ingredient>" so it can be found.

## Left to the builder

- The detector: a word-list check over the four languages written for
  this app, or a pure-Dart package that also runs on web. Either is fine
  if it is tested on real recipes from the cookbook in each language.
- English target: `EN-GB` or `EN-US` (DeepL needs one).
- The fingerprint's exact recipe, the table's column types and naming.
- How "same language" and failures are worded, in the four languages.
- If it is cheap, marking the recipe text's language for screen readers,
  so the original is read with the right voice.
- Tests: the function's parsing, fingerprint and caching (Deno); the table's
  policies (RLS tests); the button showing or not, translate and back, the
  remembered state, Make it my way and Copy recipe from a translated and
  from an original page (widget tests); the numbers check (Deno, with DeepL's
  usual rewrites: decimal commas, fractions, moved numbers); the bracket
  hiding when scaling; the import prompt converting a recipe in cups
  (fixture).
