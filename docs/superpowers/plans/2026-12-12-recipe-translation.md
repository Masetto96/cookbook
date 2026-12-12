# Recipe Translation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Translate button on recipes written in another language (DeepL, saved and shared per recipe and language), and recipes imported from a link arriving in metric units.

**Architecture:** A new `translate-recipe` edge function holds the DeepL key, reads the recipe, and returns a saved translation from `recipe_translations` when its source fingerprint still matches, otherwise calls DeepL, checks every line's numbers, saves and returns. The app guesses a recipe's language with a small word-list detector, shows the button when it differs from the app language, and swaps the description, ingredients, steps and fork note in place. Unit conversion happens at import time in `link-recipe`'s prompt.

**Tech Stack:** Flutter (Dart), Supabase Postgres + RLS, Deno edge functions, DeepL API Free (`/v2/translate`).

**Spec:** `docs/superpowers/specs/2026-12-12-recipe-translation-design.md`

## Global Constraints

- Translation never goes through an LLM: DeepL only (`DEEPL_API_KEY` function secret; never in the app).
- DeepL API Free only. A key ending in `:fx` uses `https://api-free.deepl.com`, otherwise `https://api.deepl.com`. HTTP 456 (quota) is an "unavailable" answer, never a retry loop.
- Target languages `it|en|es|fr` only. English target is `EN-GB`. `formality: "prefer_less"` on every request.
- Translated: description, ingredient lines, steps, `fork_note`. Never: title, tags, comments, names, utensils.
- A translated line whose numbers differ from the original keeps the original line.
- `recipe_translations`: members read, nobody but the service role writes. Deleted with the recipe.
- Every new UI string in `app_en.arb`, `app_it.arb`, `app_es.arb`, `app_fr.arb` (`l10n_test`); gender-neutral wording; French addresses the user as *tu*. Run `flutter gen-l10n` in `app/` after editing `.arb` files.
- Nothing from the recipe text is logged by the function (error codes only), like the other functions.
- Supabase free plan: no Pro-only features.
- Never `supabase db push` from `develop`.

## Review Focus

- A recipe with more than 50 ingredient lines and steps together: DeepL takes at most 50 texts per request; the function must split and keep the order. (Test in Task 4.)
- A recipe with no description or no fork note: empty fields are not sent and come back `null`, and the line-to-line mapping still holds. (Test in Task 4.)
- The author edits a recipe after it was translated: the saved row's fingerprint no longer matches, the function translates again and replaces the row. (Test in Task 5.)
- A reader left a recipe translated, then changed the app language: the recipe opens translated into the new language. (Test in Task 8.)
- Servings changed on a translated page: the translated lines scale, and a bracketed original after the amount is hidden. (Test in Task 8.)

---

### Task 1: Recipes imported from the web arrive in metric

**Files:**
- Modify: `supabase/functions/link-recipe/prompt.ts` (the `ingredients:` rule of `SYSTEM_PROMPT` only)
- Create: `supabase/functions/link-recipe/prompt_test.ts`

**Interfaces:**
- Produces: imported ingredient lines in the form `<metric> (<original>) <ingredient>`, e.g. `120 g (1 cup) flour`; Task 2 hides that bracket when scaling.

- [ ] **Step 1: Write the failing test**

```ts
import { assert, assertStringIncludes } from "jsr:@std/assert";
import { FAMILY_PROMPT, SYSTEM_PROMPT } from "./prompt.ts";

Deno.test("web imports convert imperial units to metric, original in brackets", () => {
  for (const unit of ["cup", "oz", "lb", "°F", "stick"]) assertStringIncludes(SYSTEM_PROMPT, unit);
  assertStringIncludes(SYSTEM_PROMPT, "120 g (1 cup)");
  assertStringIncludes(SYSTEM_PROMPT, "180 °C (350 °F)");
  assert(!SYSTEM_PROMPT.includes("quantities and units as written"));
});

Deno.test("a family document keeps the writer's units", () => {
  assertStringIncludes(FAMILY_PROMPT, "with quantities and units");
  assert(!FAMILY_PROMPT.includes("120 g (1 cup)"));
});
```

(Use the assert import the other `*_test.ts` files use, if it differs.)

- [ ] **Step 2: Run it to make sure it fails**

Run: `deno test --allow-read supabase/functions/link-recipe/prompt_test.ts`
Expected: FAIL on the first test.

- [ ] **Step 3: Change the `ingredients:` rule in `SYSTEM_PROMPT`**

The new rule says: copy ingredients faithfully, one per item, digits; convert cups, fl oz, oz, lb, sticks of butter and °F to g (solids), ml (liquids) and °C, writing the metric amount and unit first and the original in brackets right after the unit: `"120 g (1 cup) flour"`, `"180 °C (350 °F)"`; leave metric amounts, spoons, pieces and "q.b."-style amounts exactly as written. The steps rule also converts temperatures the same way. Every other rule and `FAMILY_PROMPT` stay unchanged.

- [ ] **Step 4: Run the tests**

Run: `deno test --allow-read supabase/functions/`
Expected: PASS, nothing else broken.

- [ ] **Step 5: Try one real import (manual, if a provider key is at hand)**

Serve the function locally and import an American recipe in cups; check the draft shows `g (… cup)` lines. Skip without a key and say so in the commit message.

- [ ] **Step 6: Commit**

```bash
git add supabase/functions/link-recipe/prompt.ts supabase/functions/link-recipe/prompt_test.ts
git commit -m "Link import: cups, ounces and °F arrive in metric, original in brackets"
```

---

### Task 2: Scaling hides the bracketed original

**Files:**
- Modify: `app/lib/ui/format.dart` (`scaleIngredientLine`)
- Test: `app/test/format_test.dart`, `app/test/recipe_as_text_test.dart`

**Interfaces:**
- Consumes: the `<metric> (<original>) <rest>` form from Task 1.
- Produces: unchanged signature `String scaleIngredientLine(String line, int baseServings, int servings)`.

- [ ] **Step 1: Write the failing tests** (in `format_test.dart`)

```dart
test('a bracketed original right after the amount is hidden when scaling', () {
  expect(scaleIngredientLine('120 g (1 cup) flour', 4, 8), '240 g flour');
  expect(scaleIngredientLine('250 ml (1 cup) milk', 2, 1), '125 ml milk');
});
test('at the recipe\'s own servings the bracket stays', () {
  expect(scaleIngredientLine('120 g (1 cup) flour', 4, 4), '120 g (1 cup) flour');
});
test('brackets without an amount, or later in the line, are kept', () {
  expect(scaleIngredientLine('2 eggs (large)', 4, 8), '4 eggs (large)');
  expect(scaleIngredientLine('200 g ceci (secchi)', 4, 8), '400 g ceci (secchi)');
});
```

In `recipe_as_text_test.dart`: a recipe with ingredient `120 g (1 cup) flour` and base servings 4, copied at 8, contains `- 240 g flour`.

- [ ] **Step 2: Run them to make sure they fail**

Run: `cd app && flutter test test/format_test.dart test/recipe_as_text_test.dart`
Expected: FAIL (`240 g (1 cup) flour`).

- [ ] **Step 3: Implement**

After the leading amount and its unit word (the run of non-space characters right after the amount), if the next text is a space and a `(`…`)` group whose first character is a digit or a fraction glyph, remove that group and the space before it, only when `baseServings != servings`. The rest of the line stays byte-for-byte. Update the doc comment.

- [ ] **Step 4: Run the tests**

Run: `cd app && flutter test`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add app/lib/ui/format.dart app/test/format_test.dart app/test/recipe_as_text_test.dart
git commit -m "Scaling: the original amount in brackets hides when servings change"
```

---

### Task 3: The `recipe_translations` table

**Files:**
- Create: `supabase/migrations/20261212000001_recipe_translations.sql`
- Modify: `supabase/tests/rls_test.sql` (new section at the end, before cleanup)

**Interfaces:**
- Produces: table `public.recipe_translations`:
  - `recipe_id uuid not null references public.recipes(id) on delete cascade`
  - `language text not null check (language in ('it','en','es','fr'))`
  - `source_fingerprint text not null`
  - `source_language text not null check (source_language in ('it','en','es','fr'))`
  - `same_language boolean not null default false`
  - `description text`, `fork_note text`
  - `ingredients text[] not null default '{}'`, `steps text[] not null default '{}'`
  - `created_at timestamptz not null default now()`
  - `primary key (recipe_id, language)`
  - RLS on; one policy `"recipe_translations: members can read"` `for select to authenticated using (true)`; no write policies.

- [ ] **Step 1: Write the failing RLS tests** (follow the file's `t.ok` / `t.fails` / `t.affects_none` style, using an existing recipe id such as `10000000-0000-0000-0000-000000000002`)

- as admin (`reset role`): insert a row for that recipe in `it` → `t.ok(true, 'service role saves a translation')`
- as a member (`set role authenticated`, `t.login(...)`): `t.ok((select count(*) = 1 from public.recipe_translations), 'members read translations')`
- `t.fails($$insert into public.recipe_translations (recipe_id, language, source_fingerprint, source_language) values (…, 'en', 'x', 'it')$$, 'members cannot add translations')`
- `t.affects_none($$update public.recipe_translations set description = 'x'$$, 'members cannot change translations')`
- `t.affects_none($$delete from public.recipe_translations$$, 'members cannot delete translations')`
- as admin: `t.fails($$insert … language 'de' …$$, 'only the four languages')`
- as admin: delete a recipe that has a translation, then `t.ok((select count(*) = 0 from public.recipe_translations where recipe_id = …), 'translations go with the recipe')` (use a recipe the later sections don't need, or insert a throwaway one).

- [ ] **Step 2: Run them to make sure they fail**

Run (see memory note: plain Postgres container):
```bash
docker run -d --rm --name cookbook-rls-pg -e POSTGRES_PASSWORD=pg -p 127.0.0.1:54399:5432 postgres:16
PGHOST=127.0.0.1 PGPORT=54399 PGUSER=postgres PGPASSWORD=pg ./supabase/tests/run_local_tests.sh
```
Expected: FAIL, relation `public.recipe_translations` does not exist.

- [ ] **Step 3: Write the migration** as specified in Interfaces, with a header comment saying what the table is for and that only `translate-recipe` (service role) writes it.

- [ ] **Step 4: Run the tests**

Same command. Expected: every `ok - …` line, exit 0. Then `docker stop cookbook-rls-pg`.

- [ ] **Step 5: Commit**

```bash
git add supabase/migrations/20261212000001_recipe_translations.sql supabase/tests/rls_test.sql
git commit -m "recipe_translations: saved translations, members read, the function writes"
```

---

### Task 4: `translate-recipe` helpers: numbers, texts, DeepL

**Files:**
- Create: `supabase/functions/translate-recipe/numbers.ts`, `numbers_test.ts`
- Create: `supabase/functions/translate-recipe/texts.ts`, `texts_test.ts`
- Create: `supabase/functions/translate-recipe/deepl.ts`, `deepl_test.ts`

**Interfaces:**
- Produces (`texts.ts`):
  - `export const LANGUAGES = ["it", "en", "es", "fr"] as const; export type Lang = typeof LANGUAGES[number];`
  - `export function parseLang(v: unknown): Lang | null` (trim, lowercase)
  - `export interface SourceTexts { description: string | null; fork_note: string | null; ingredients: string[]; steps: string[] }`
  - `export async function fingerprint(s: SourceTexts): Promise<string>`: SHA-256 hex of `JSON.stringify([s.description ?? "", s.fork_note ?? "", s.ingredients, s.steps])`
  - `export function flatten(s: SourceTexts): string[]`: the non-empty (after trim) description, fork note, then every ingredient, then every step
  - `export function unflatten(s: SourceTexts, translated: string[]): SourceTexts`: puts `translated` back in the same places (empty fields stay `null`); for each line, if `!sameNumbers(original, translated)` keeps the original
  - `export function majorityLanguage(texts: string[], detected: string[]): Lang | null`: the detected language (lowercased, `EN-GB`→`en`) holding most characters of `texts`; `null` if it isn't one of the four
- Produces (`numbers.ts`):
  - `export function numbersOf(text: string): string[]`: sorted list of the numbers in `text`, normalised: `½ ¼ ¾ ⅓ ⅔` → `1/2` etc. (a glyph glued to a digit, `1½`, counts as two numbers `1` and `1/2`), decimal comma → dot (`1,5` → `1.5`), `1/2` stays `1/2`
  - `export function sameNumbers(a: string, b: string): boolean`
- Produces (`deepl.ts`):
  - `export function deeplUrl(key: string): string` → `https://api-free.deepl.com/v2/translate` for keys ending `:fx`, else `https://api.deepl.com/v2/translate`
  - `export function deeplTarget(lang: Lang): string` → `EN-GB` for `en`, else uppercase
  - `export interface Translated { text: string; detected: string }`
  - `export async function translateTexts(key: string, texts: string[], target: Lang, source: Lang | null, fetchFn: typeof fetch = fetch): Promise<Translated[]>`: requests of at most 50 texts, in order, JSON body `{ text, target_lang, formality: "prefer_less", source_lang? }` (`source_lang` uppercase, `EN` for English), header `Authorization: DeepL-Auth-Key <key>`. 456 → `Fail(503, "quota_exceeded", …)`; any other failure or unreadable body → `Fail(502, "translator_error", …)` without echoing the body (reuse `Fail` from `../_shared/server.ts`). Empty `texts` → `[]`, no request.

- [ ] **Step 1: Write the failing tests**

`numbers_test.ts`:
```ts
Deno.test("numbers survive DeepL's usual rewrites", () => {
  assert(sameNumbers("1.5 kg flour", "1,5 kg di farina"));
  assert(sameNumbers("½ cup milk", "1/2 tazza di latte"));
  assert(sameNumbers("1½ cups", "1 1/2 tazze"));
  assert(sameNumbers("bake 20 min at 180 °C", "a 180 °C per 20 min"));
  assert(!sameNumbers("2 eggs", "3 uova"));
  assert(!sameNumbers("200 g, 2 eggs", "200 g di farina"));
  assert(sameNumbers("salt to taste", "sale q.b."));
});
```

`texts_test.ts`:
- `flatten` of `{description: null, fork_note: "", ingredients: ["2 eggs"], steps: ["Mix."]}` is `["2 eggs", "Mix."]`; `unflatten` of it with `["2 uova", "Mescola."]` gives `{description: null, fork_note: null, ingredients: ["2 uova"], steps: ["Mescola."]}`.
- `unflatten` keeps the original line when numbers differ: `["3 uova", "Mescola."]` → `ingredients: ["2 eggs"]`.
- with a description: flatten order is description, fork note, ingredients, steps.
- `fingerprint` is equal for equal texts and differs when one step changes.
- `majorityLanguage(["Mix the flour with the eggs and the milk.", "sale"], ["EN", "IT"])` is `"en"`; with `["DE"]` → `null`.
- `parseLang(" FR ")` → `"fr"`; `parseLang("de")` → `null`.

`deepl_test.ts` (fake `fetchFn` recording requests):
- `deeplUrl("abc:fx")` is the free URL; `deeplUrl("abc")` the Pro URL; `deeplTarget("en")` is `"EN-GB"`.
- 120 texts → 3 requests of 50, 50, 20, results in input order; each body has `formality: "prefer_less"`, `target_lang: "IT"`, header `DeepL-Auth-Key k:fx`.
- `source` `"en"` → body `source_lang: "EN"`; `null` → no `source_lang`.
- a 456 answer → rejects with `Fail` code `quota_exceeded`, status 503; a 500 answer → `translator_error`; `[]` → no request.

- [ ] **Step 2: Run them to make sure they fail**

Run: `deno test --allow-read supabase/functions/translate-recipe/`
Expected: FAIL, modules not found.

- [ ] **Step 3: Implement the three modules** as in Interfaces.

- [ ] **Step 4: Run the tests**

Run: `deno test --allow-read supabase/functions/`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add supabase/functions/translate-recipe/
git commit -m "translate-recipe: number check, recipe texts and DeepL calls"
```

---

### Task 5: `translate-recipe` function

**Files:**
- Create: `supabase/functions/translate-recipe/handler.ts`, `handler_test.ts`, `index.ts`
- Modify: `README.md` (functions section and the release note on deploying functions)

**Interfaces:**
- Consumes: everything Task 4 produces; `CORS`, `Fail`, `json`, `requireUser` from `../_shared/server.ts`.
- Produces (HTTP, POST JSON as a signed-in member): request `{ recipe_id: string, language: "it"|"en"|"es"|"fr", source_hint?: "it"|"en"|"es"|"fr" }`. Answers:
  - `200 { status: "translated", source_language, description, fork_note, ingredients, steps, cached: boolean }`
  - `200 { status: "same_language", source_language }`
  - errors `{ error, message }`: `400 bad_request` (missing/invalid id or language), `401 unauthorized`, `404 not_found`, `503 quota_exceeded`, `502 translator_error`, `500 missing_key` (no `DEEPL_API_KEY`).
- Produces (`handler.ts`):
  ```ts
  export interface SavedRow { source_fingerprint: string; source_language: Lang; same_language: boolean;
    description: string | null; fork_note: string | null; ingredients: string[]; steps: string[] }
  export interface Deps {
    loadRecipe(id: string): Promise<SourceTexts | null>;
    loadSaved(id: string, lang: Lang): Promise<SavedRow | null>;
    save(id: string, lang: Lang, row: SavedRow): Promise<void>; // upsert on (recipe_id, language)
    translate(texts: string[], target: Lang, source: Lang | null): Promise<Translated[]>;
  }
  export type Answer =
    | { status: "translated"; source_language: Lang; cached: boolean } & SourceTexts
    | { status: "same_language"; source_language: Lang };
  export async function handleTranslate(recipeId: string, lang: Lang, hint: Lang | null, deps: Deps): Promise<Answer>
  ```

- [ ] **Step 1: Write the failing tests** (`handler_test.ts`, in-memory fake `Deps` counting `translate` calls)

- no recipe → rejects with `Fail` `not_found` (404).
- first call translates, saves a row with the recipe's fingerprint, answers `cached: false`; second call with the same text answers `cached: true` and `translate` was called once.
- **edited after translation:** change one step in the fake recipe → the next call translates again and the saved row has the new fingerprint.
- `hint` `"en"` is passed to `translate` as the source; `source_language` is `"en"`.
- no hint, DeepL detects `IT` for most characters and target is `it` → `{status: "same_language", source_language: "it"}`, a row with `same_language: true` is saved; a second call doesn't call `translate`.
- a line whose numbers changed comes back as the original line.
- no hint and the majority language isn't one of the four (DeepL says `DE`) → rejects with `Fail` `translator_error` (502), nothing saved. (With a hint DeepL is told the source, so this can't happen.)

- [ ] **Step 2: Run them to make sure they fail**

Run: `deno test --allow-read supabase/functions/translate-recipe/handler_test.ts`
Expected: FAIL, module not found.

- [ ] **Step 3: Implement `handleTranslate`**, then `index.ts`:
  - `OPTIONS` → CORS; non-POST → 405, as `link-recipe`.
  - `requireUser(req)`; `DEEPL_API_KEY` missing → `Fail(500, "missing_key", …)`; body parsed with `parseLang` for `language` and `source_hint`; `recipe_id` must be a UUID string.
  - Deps use a Supabase client with `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY`: recipe from `recipes` (`description`, `fork_note`), `recipe_ingredients.line` and `recipe_steps.body` ordered by `position` ascending; saved row from / upsert into `recipe_translations`.
  - Errors logged as `translate-recipe: <code> (<status>)` only, like `link-recipe`.

- [ ] **Step 4: Run the tests**

Run: `deno test --allow-read supabase/functions/`
Expected: PASS.

- [ ] **Step 5: README**

In the functions section: `translate-recipe` translates with DeepL API Free (500,000 characters a month; when it runs out translation pauses until next month); `supabase functions deploy translate-recipe`; `supabase secrets set DEEPL_API_KEY=...`; recipe texts go to DeepL, whose free terms let it keep them for a while to improve its translator; translations are saved in `recipe_translations`. In "Branches and deploys", add `translate-recipe` to the list of functions to deploy by hand.

- [ ] **Step 6: Commit**

```bash
git add supabase/functions/translate-recipe/ README.md
git commit -m "translate-recipe: saved translations, DeepL only when the recipe changed"
```

---

### Task 6: The recipe-language detector (app)

**Files:**
- Create: `app/lib/data/recipe_language.dart`
- Test: `app/test/recipe_language_test.dart`

**Interfaces:**
- Produces:
  - `String? detectRecipeLanguage(String text)`: `'it'|'en'|'es'|'fr'`, or `null` when not confident.
  - `String recipeTextForDetection(RecipeDetail r)`: description, ingredient lines and step bodies joined with newlines (not the title).

- [ ] **Step 1: Write the failing tests**

- Each of the fake repository's Italian recipes (`r1`, `r2` ingredient and step text from `test/helpers/fake_repository.dart`) → `'it'`.
- One short real recipe per other language written into the test (ingredients + 2–3 steps each): English → `'en'`, Spanish → `'es'`, French → `'fr'`.
- `'2 eggs'` → `null` (too little text); `''` → `null`.
- A recipe half English, half Italian → `null`.

- [ ] **Step 2: Run them to make sure they fail**

Run: `cd app && flutter test test/recipe_language_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement**

Lowercase, split on non-letters (keep accented letters), count hits against a set of frequent words per language (articles, prepositions, conjunctions and common recipe verbs; avoid words shared between languages, such as `de`, `la`, `con`, `sale`). Confident when the best language has at least 4 hits and at least twice the hits of the runner-up; otherwise `null`. Pure Dart, no package.

- [ ] **Step 4: Run the tests**

Run: `cd app && flutter test`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add app/lib/data/recipe_language.dart app/test/recipe_language_test.dart
git commit -m "A recipe's language, guessed from its words"
```

---

### Task 7: Translation client, model and strings (app)

**Files:**
- Create: `app/lib/data/recipe_translation.dart`
- Modify: `app/lib/data/models.dart` (`RecipeCard.withTexts`)
- Modify: `app/lib/l10n/app_en.arb`, `app_it.arb`, `app_es.arb`, `app_fr.arb`
- Test: `app/test/recipe_translation_test.dart`

**Interfaces:**
- Produces (`recipe_translation.dart`):
  ```dart
  class RecipeTranslation {
    const RecipeTranslation({required this.sourceLanguage, this.description, this.forkNote,
        required this.ingredients, required this.steps});
    final String sourceLanguage; final String? description; final String? forkNote;
    final List<String> ingredients; final List<String> steps;
  }
  sealed class TranslationResult {}
  class Translated extends TranslationResult { Translated(this.translation); final RecipeTranslation translation; }
  class SameLanguage extends TranslationResult { SameLanguage(this.language); final String language; }
  class TranslationUnavailable implements Exception { const TranslationUnavailable(); }

  typedef TranslateRecipeClient = Future<Map<String, dynamic>> Function(
      {required String recipeId, required String language, String? sourceHint});
  TranslateRecipeClient translateRecipeClient = _invokeFunction; // replaced in tests

  /// Throws TranslationUnavailable on any failure or malformed answer.
  Future<TranslationResult> translateRecipe(String recipeId, String language, {String? sourceHint});

  /// [r] with the translated description, fork note, ingredients and steps; title and the rest unchanged.
  RecipeDetail applyTranslation(RecipeDetail r, RecipeTranslation t);

  /// Recipes this device opens translated (shared_preferences key 'translated_recipes').
  Future<bool> isRememberedTranslated(String recipeId);
  Future<void> rememberTranslated(String recipeId, bool translated);
  ```
- Produces (`models.dart`): `RecipeCard withTexts({required String? description, required String? forkNote})`, a copy with only those two changed.
- Produces (strings, exact copy):

| key | en | it | es | fr |
|---|---|---|---|---|
| `translateAction` | Translate into English | Traduci in italiano | Traducir al español | Traduire en français |
| `translating` | Translating… | Sto traducendo… | Traduciendo… | Traduction en cours… |
| `translatedFrom` (select `language`) | en{Translated from English} it{Translated from Italian} es{Translated from Spanish} fr{Translated from French} other{Translated} | en{Tradotta dall'inglese} it{Tradotta dall'italiano} es{Tradotta dallo spagnolo} fr{Tradotta dal francese} other{Tradotta} | en{Traducida del inglés} it{Traducida del italiano} es{Traducida del español} fr{Traducida del francés} other{Traducida} | en{Traduite de l'anglais} it{Traduite de l'italien} es{Traduite de l'espagnol} fr{Traduite du français} other{Traduite} |
| `showOriginal` | show the original | mostra l'originale | ver el original | voir l'original |
| `translationSameLanguage` | This recipe is already in English. | Questa ricetta è già in italiano. | Esta receta ya está en español. | Cette recette est déjà en français. |
| `translationUnavailable` | Translation isn't available right now. Try again later. | La traduzione non è disponibile ora. Riprova più tardi. | La traducción no está disponible ahora. Vuelve a intentarlo más tarde. | La traduction n'est pas disponible pour l'instant. Réessaie plus tard. |

`translatedFrom` gets `@translatedFrom` metadata with a `language` placeholder of type `String` in `app_en.arb`.

- [ ] **Step 1: Write the failing tests** (`recipe_translation_test.dart`, `translateRecipeClient` replaced by a fake)

- a `translated` answer becomes `Translated` with the four fields; `fork_note: null` stays null.
- a `same_language` answer becomes `SameLanguage('it')`.
- the fake throwing (any exception), or answering `{}` → `translateRecipe` throws `TranslationUnavailable`.
- the fake receives `recipeId`, `language` and `sourceHint` as passed.
- `applyTranslation` keeps title, author, tags, servings and replaces description, fork note, ingredient lines and step bodies.
- `rememberTranslated('r2', true)` then `isRememberedTranslated('r2')` is true; `false` removes it (`SharedPreferences.setMockInitialValues({})` in `setUp`).
- `lookupAppLocalizations(Locale('it')).translatedFrom('en')` is `Tradotta dall'inglese`.

- [ ] **Step 2: Run them to make sure they fail**

Run: `cd app && flutter gen-l10n && flutter test test/recipe_translation_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement**, `_invokeFunction` like `link_recipe_sheet.dart`'s: `Supabase.instance.client.functions.invoke('translate-recipe', body: {'recipe_id': …, 'language': …, if (sourceHint != null) 'source_hint': sourceHint})`.

- [ ] **Step 4: Run the tests**

Run: `cd app && flutter gen-l10n && flutter analyze && flutter test`
Expected: PASS, including `l10n_test`.

- [ ] **Step 5: Commit**

```bash
git add app/lib/data/recipe_translation.dart app/lib/data/models.dart app/lib/l10n/*.arb app/test/recipe_translation_test.dart
git commit -m "Recipe translations in the app: the client, the model and the words"
```

---

### Task 8: The Translate button on the recipe page

**Files:**
- Modify: `app/lib/ui/recipe_detail_screen.dart`
- Modify: `app/test/shell_test.dart` (`pumpNotebook` gets `Locale locale = const Locale('en')`)
- Test: `app/test/recipe_translation_screen_test.dart`

**Interfaces:**
- Consumes: Task 6 `detectRecipeLanguage`, `recipeTextForDetection`; Task 7 everything; Task 2 scaling.
- Produces: state the Task 9 actions read: `RecipeTranslation? _translation` and a getter `RecipeDetail? get _shown` (the translated recipe when `_translation != null`, else the loaded one).

Behaviour (from the spec):
- Under `_Header`, a translate line, shown when the recipe has a description, ingredients or steps and `detectRecipeLanguage(...)` is not the app language (`Localizations.localeOf(context).languageCode`), including `null`:
  - idle: a `TextButton.icon` with `Icons.translate` and `l.translateAction`;
  - working: `l.translating`;
  - translated: `l.translatedFrom(source)` · a link `l.showOriginal`;
  - a pencil note under it for `l.translationSameLanguage` (and the button gone for this visit) or `l.translationUnavailable` (button stays).
- Tap: `translateRecipe(id, appLanguage, sourceHint: detected)`; `Translated` → show it, `rememberTranslated(id, true)`; `SameLanguage` → note, `rememberTranslated(id, false)`; `TranslationUnavailable` → note.
- "show the original": `_translation = null`, `rememberTranslated(id, false)`.
- On load, if `isRememberedTranslated(id)` and the button would show, translate without a tap.
- Description, ingredients (still through `scaleIngredientLine`), steps and the fork note render from `_shown`. Title, tags, utensils, servings line, variations and comments don't change.

- [ ] **Step 1: Write the failing widget tests** (fake repository; `translateRecipeClient` replaced; `pumpNotebook(tester, location: '/recipe/r2')`, app in English, `r2` is Italian)

- the button `Translate into English` shows on `r2`; with `locale: Locale('it')` it doesn't.
- tap → ingredient `200 g ceci secchi` replaced by the fake's `200 g dried chickpeas`; `Translated from Italian` and `show the original` show; the title `Pasta e ceci della nonna` is unchanged; the fake was called with `language: 'en'`, `sourceHint: 'it'`.
- `show the original` → Italian lines back, button back.
- **remembered:** after translating, pump the page again (new `pumpNotebook`, same `SharedPreferences`) → opens translated without a tap.
- **language changed:** remembered `r2`, pump with `locale: Locale('fr')` → the fake is called with `language: 'fr'` without a tap.
- **servings:** translated with an ingredient `120 g (1 cup) flour` at the recipe's servings, then `+` to double → `240 g flour`.
- fake answers `same_language` → `This recipe is already in English.` and no button.
- fake throws → `Translation isn't available right now. Try again later.`, the Italian lines stay, the button stays.

- [ ] **Step 2: Run them to make sure they fail**

Run: `cd app && flutter test test/recipe_translation_screen_test.dart`
Expected: FAIL.

- [ ] **Step 3: Implement** in `recipe_detail_screen.dart`, as a private `_TranslateLine` widget plus state in `_RecipeDetailScreenState`. The button and link are at least 48 tall (the existing touch-target tests apply); the working state is announced to screen readers (`Semantics(liveRegion: true)`).

- [ ] **Step 4: Run all app tests**

Run: `cd app && flutter analyze && flutter test`
Expected: PASS, including `touch_targets_test`, `screen_reader_test`, `large_text_test`.

- [ ] **Step 5: Commit**

```bash
git add app/lib/ui/recipe_detail_screen.dart app/test/shell_test.dart app/test/recipe_translation_screen_test.dart
git commit -m "Recipes in another language: a button to read them in yours"
```

---

### Task 9: Make it my way and Copy recipe use what you're reading

**Files:**
- Modify: `app/lib/ui/recipe_detail_screen.dart` (`_copy`, `_fork`)
- Modify: `app/lib/router.dart` (`/new?from=` passes `extra`)
- Modify: `app/lib/ui/recipe_editor_screen.dart` (new `translation` parameter)
- Test: `app/test/recipe_translation_screen_test.dart`

**Interfaces:**
- Consumes: Task 8's `_translation`, `_shown`; Task 7's `RecipeTranslation`.
- Produces: `RecipeEditorScreen({…, RecipeTranslation? translation})`: used only with `forkOf`; after the source loads, description, ingredients (one per line) and method (steps joined by a blank line) come from it; title and everything else from the source.

- [ ] **Step 1: Write the failing tests**

- translated `r2`, tap `Copy recipe` → clipboard has `dried chickpeas` and the Italian title, not `ceci secchi`.
- translated `r2`, tap `Make it my way` → the editor's ingredients field contains `200 g dried chickpeas`; title field `Pasta e ceci della nonna`.
- after `show the original`, both use the Italian text (`ceci secchi`).

- [ ] **Step 2: Run them to make sure they fail**

Run: `cd app && flutter test test/recipe_translation_screen_test.dart`
Expected: the three new tests FAIL.

- [ ] **Step 3: Implement**: `_copy` builds text from `_shown`; `_fork` is `context.push('/new?from=${widget.recipeId}', extra: _translation)`; the router passes `s.extra as RecipeTranslation?` to `RecipeEditorScreen(forkOf: from, translation: …)`. A reload of `/new?from=` without `extra` (web refresh) starts from the original, as today.

- [ ] **Step 4: Run all app tests**

Run: `cd app && flutter analyze && flutter test`
Expected: PASS, including `new_recipe_screen_test` and `leaving_test`.

- [ ] **Step 5: Commit**

```bash
git add app/lib/ui/recipe_detail_screen.dart app/lib/router.dart app/lib/ui/recipe_editor_screen.dart app/test/recipe_translation_screen_test.dart
git commit -m "Make it my way and Copy recipe start from the translation you're reading"
```

---

## After the tasks (Stefano, by hand)

- Sign up for DeepL API Free; `supabase secrets set DEEPL_API_KEY=...` (production project, only when releasing).
- On release: merge `develop` into `main` (applies the migration), then `supabase functions deploy translate-recipe` and `supabase functions deploy link-recipe`.

Not done, on purpose: marking the original text's language for screen readers (the spec's "if cheap"; the existing `Lines` widget has no place for it without a larger change).
