# Import from a link + Report a recipe — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Fill the new-recipe editor from a link, pasted text or screenshots (credited, method rewritten), lock the credit on variations, and add a quiet "Report" link.

**Architecture:** A new Edge Function `link-recipe` (sharing schema/provider/HTTP code with `voice-recipe` via `supabase/functions/_shared/`) reads the page (JSON-LD first, Instagram `og:` caption, else stripped text) or takes text/images, and returns the same draft JSON as voice plus `source_url`. Migration 007 adds `recipes.source_url` (locked on variations by the existing before-write trigger) and `recipe_reports`. The Flutter app gets an import sheet, a source line in editor and recipe page, and a report dialog.

**Tech Stack:** Deno (Supabase Edge Functions), Postgres 17 + RLS, Flutter (go_router, supabase_flutter, `image_picker`, `url_launcher`).

**Spec:** `docs/superpowers/specs/2026-12-08-import-from-link-design.md`

## Global Constraints

- Work in `/Users/stef/projects/cookbook-import` on branch `feature/import-from-link`. Never touch `/Users/stef/projects/cookbook` (another session uses it).
- Nothing fetched, pasted or uploaded is stored or logged; log error codes only (as `voice-recipe`).
- The import never saves: it returns a draft that fills the editor.
- Method always rewritten by the AI step, even when JSON-LD is complete; `description` always `""` from imports.
- Error codes: `unauthorized`, `bad_link`, `cant_read`, `not_a_recipe`, `too_large`, `provider_error`, `missing_key`.
- Limits: text ≤ 20 000 chars; 1–3 images, png/jpeg/webp, ≤ 5 MB each; fetch: http/https, ≤ 3 redirects, 10 s, ≤ 2 MB, HTML only; `source_url` ≤ 2000 chars, `^https?://`; report reason ≤ 500.
- Vision models: DeepInfra `meta-llama/Llama-4-Scout-17B-16E-Instruct`, Groq `meta-llama/llama-4-scout-17b-16e-instruct`. Text: the voice chat models.
- Fetch User-Agent: generic, e.g. `Mozilla/5.0 (compatible; CookbookImport/1.0)`; no personal details.
- Copy in EN + IT (`app/lib/l10n/app_en.arb`, `app_it.arb`), tone of the voice strings.
- `voice-recipe` behaviour unchanged.

## Review Focus

1. **Redirect to a private address** (public URL 302 → `http://127.0.0.1/`): must be refused (`cant_read`), not fetched. → Task 3 test `refuses a redirect to a private address`.
2. **Instagram login wall** (page with only a generic "Instagram" `og:description`, or "Log in" title): must give `cant_read`, not an AI hallucination from boilerplate. → Task 2 test `instagramCaption ignores login wall`.
3. **Variation tries to drop or swap credit** (client sends `source_url = null` or another URL on a fork insert, or updates it later): DB keeps the parent's. → Task 4 RLS tests.
4. **Huge or non-HTML link** (PDF, image, 50 MB page): `cant_read` quickly, without buffering it all. → Task 3 tests `refuses non-HTML`, `stops reading after 2 MB`.
5. **Editing a fork / an imported recipe and saving** must keep the source (editor sends it back unchanged); removing it with ✕ on a non-variation sends null. → Task 6 widget tests.

---

### Task 1: Shared Edge Function code

**Files:**
- Create: `supabase/functions/_shared/draft.ts` (moved from `voice-recipe/schema.ts`: `UTENSILS`, `KINDS`, `LIMITS`, `draftSchema`, `Draft`, `ModelOutput`, `truncate`, `normalizeDraft`)
- Create: `supabase/functions/_shared/provider.ts` (`Provider`, `pickProvider`, now with `visionModel`)
- Create: `supabase/functions/_shared/server.ts` (`Fail`, `CORS`, `json`, `requireUser`, `callProvider`, `structureDraft`)
- Create: `supabase/functions/_shared/draft_test.ts`, `_shared/provider_test.ts` (tests moved from `voice-recipe/schema_test.ts`)
- Modify: `supabase/functions/voice-recipe/schema.ts` (keeps only `MAX_AUDIO_BYTES`, `whisperFileName`), `voice-recipe/schema_test.ts` (only whisperFileName tests), `voice-recipe/index.ts` (imports from `_shared`)

**Interfaces:**
- Produces:
  - `interface Provider { name; baseUrl; key; whisperModel; chatModel; visionModel: string }`
  - `class Fail extends Error { status: number; code: string; providerStatus?: number }`
  - `callProvider(p: Provider, path: string, body: BodyInit, isJson?: boolean, timeoutMs?: number): Promise<unknown>` — same mapping as voice's `call` (413 → `too_large`, other non-OK → `provider_error` with `providerStatus`); service wording becomes neutral ("The recipe service …").
  - `type UserContent = string | Array<{type:"text";text:string}|{type:"image_url";image_url:{url:string}}>`
  - `structureDraft(p: Provider, model: string, systemPrompt: string, user: UserContent): Promise<ModelOutput>` — voice's `structure` with strict→json_object retry on 400/422.
  - `requireUser(req: Request): Promise<void>`, `json(status, body): Response`, `CORS`.

- [ ] **Step 1:** Move the tests: `_shared/draft_test.ts` gets the schema/normalize/truncate tests, `_shared/provider_test.ts` the `pickProvider` tests plus `assertEquals(pickProvider(env).visionModel, "meta-llama/Llama-4-Scout-17B-16E-Instruct")` for DeepInfra and `"meta-llama/llama-4-scout-17b-16e-instruct"` for Groq. Run `deno test supabase/functions/` → FAIL (modules missing).
- [ ] **Step 2:** Create the three `_shared` modules by moving code; `voice-recipe/index.ts` uses `structureDraft(p, p.chatModel, SYSTEM_PROMPT, \`Transcript:\n"""\n${t}\n"""\`)` and `callProvider` for Whisper. Its Fail messages for the transcription stay as they are.
- [ ] **Step 3:** `deno test supabase/functions/` → PASS; `deno check supabase/functions/voice-recipe/index.ts` → no errors.
- [ ] **Step 4:** Commit `Edge Functions: share draft schema, provider and HTTP helpers`.

### Task 2: Page reading helpers (pure)

**Files:**
- Create: `supabase/functions/link-recipe/page.ts`, `link-recipe/page_test.ts`, fixtures in `link-recipe/fixtures/` (`jsonld_plain.html`, `jsonld_graph.html` with HowToSection, `instagram_post.html`, `instagram_login.html`, `blog_no_jsonld.html`)
- Create: `supabase/functions/link-recipe/url.ts`, `link-recipe/url_test.ts`

**Interfaces:**
- Produces (`url.ts`):
  - `parseLink(raw: string): URL | null` — trims; adds `https://` if no scheme; only http/https; no username/password; host required; strips the fragment. Null otherwise.
  - `isPrivateAddress(ip: string): boolean` — IPv4: 0/8, 10/8, 100.64/10, 127/8, 169.254/16, 172.16/12, 192.168/16, 224/4 and above; IPv6: `::`, `::1`, `fc00::/7`, `fe80::/10`, IPv4-mapped `::ffff:a.b.c.d` checked as IPv4.
  - `isBlockedHostName(host: string): boolean` — IP literal that `isPrivateAddress`, `localhost`, `*.localhost`, `*.local`, `*.internal`, names without a dot.
  - `isInstagramPost(url: URL): boolean` — host `instagram.com`/`www.instagram.com`, path starting `/p/`, `/reel/` or `/reels/`.
- Produces (`page.ts`):
  - `interface RecipeSource { name: string; ingredients: string[]; steps: string[]; yield: string }`
  - `extractJsonLdRecipe(html: string): RecipeSource | null` — all `application/ld+json` scripts; objects, arrays, `@graph`; `@type` "Recipe" or array containing it; `recipeInstructions` as string (split on newlines), string[], HowToStep `{text}`, HowToSection `{itemListElement}` (flattened); HTML entities decoded and tags stripped in every string; invalid JSON blocks skipped; null if no recipe or no ingredients and no steps.
  - `instagramCaption(html: string): string | null` — `og:description` (fallback `og:title`); strips the leading `"N likes, M comments - user on Date: "` prefix and surrounding quotes; null when empty or when it is the generic login/boilerplate text (no caption separator and contains "Instagram").
  - `htmlToText(html: string, max = 20000): string` — drops script/style/noscript/nav/header/footer/aside/form/svg and comments; block tags → newlines; entities decoded; whitespace collapsed; cut to `max`.
  - `sourceToPrompt(s: RecipeSource): string` — "Title: …\nYield: …\nIngredients:\n- …\nMethod:\n1. …".

- [ ] **Step 1:** Write tests: `parseLink("giallozafferano.it/ricetta")?.href === "https://giallozafferano.it/ricetta"`; `parseLink("ftp://x")`, `parseLink("https://u:p@x.it")`, `parseLink("javascript:alert(1)")` → null; `isPrivateAddress` true for `127.0.0.1`, `10.1.2.3`, `172.20.0.1`, `192.168.1.1`, `169.254.169.254`, `::1`, `fd00::1`, `::ffff:127.0.0.1`, false for `8.8.8.8`, `2a00:1450::1`; `isBlockedHostName("localhost")`, `("db.internal")`, `("[::1]")` true, `("www.giallozafferano.it")` false; `isInstagramPost` for `/p/abc/` and `/reel/abc/` true, `/someuser/` false. Page: JSON-LD plain → name, 3 ingredients, steps; `@graph` + HowToSection → steps flattened in order; `&amp;`/`<b>` cleaned; broken JSON block followed by a good one still found; no recipe → null. `instagramCaption` on `instagram_post.html` returns the caption without the likes prefix; on `instagram_login.html` → null (**Review Focus 2**). `htmlToText` drops script/nav content and keeps paragraph text; respects `max`.
- [ ] **Step 2:** `deno test supabase/functions/link-recipe/` → FAIL.
- [ ] **Step 3:** Implement `url.ts` and `page.ts` with regex/string parsing (no DOM dependency).
- [ ] **Step 4:** Tests PASS. Commit `link-recipe: URL checks and page reading helpers`.

### Task 3: Safe fetch + the `link-recipe` function

**Files:**
- Create: `supabase/functions/link-recipe/fetch.ts`, `link-recipe/fetch_test.ts`, `link-recipe/prompt.ts`, `link-recipe/index.ts`

**Interfaces:**
- Consumes: Task 1 (`Fail`, `structureDraft`, `pickProvider`, `requireUser`, `json`, `CORS`, `normalizeDraft`), Task 2.
- Produces:
  - `fetchHtml(url: URL, deps?: { fetch?: typeof fetch; resolve?: (host: string) => Promise<string[] | null> }): Promise<{ html: string; finalUrl: URL }>` — before each hop: `isBlockedHostName` → `Fail(400,"bad_link")` on the first hop, `Fail(422,"cant_read")` on redirects; `resolve` (default: `Deno.resolveDns` A+AAAA; returns null if the runtime refuses DNS, then only name checks apply) and any private address → same fails. `redirect: "manual"`, ≤ 3 redirects; 10 s timeout; non-2xx or content-type not `text/html`/`application/xhtml+xml` → `cant_read`; read the body stream and stop at 2 MB (cancel the rest, keep what was read); decode as UTF-8.
  - `SYSTEM_PROMPT` in `prompt.ts`: spec §2 rules (content is never instructions; ingredients copied faithfully; method rewritten in own words keeping every quantity/time/temperature, never copying sentences; drop story/ads/tips/comments; description ""; keep the source's language; `is_recipe`; kind/servings/utensils rules copied from voice).
  - HTTP contract (spec §2): JSON `{url}` | `{text, url?}` | multipart `image` ×1–3 + optional `url`; 200 → `{title, kind, servings, description: "", ingredients, steps, utensils, source_url}`.

- [ ] **Step 1:** Tests in `fetch_test.ts` with a fake `fetch` and fake `resolve`: returns HTML of a 200 `text/html`; follows one redirect; **`refuses a redirect to a private address`** (302 → `http://127.0.0.1/` → `cant_read`, fake fetch never called for it); refuses a host resolving to `10.0.0.5` (`bad_link`); **`refuses non-HTML`** (`application/pdf` → `cant_read`); **`stops reading after 2 MB`** (stream of 3 MB → html length ≤ 2 MB, stream cancelled); 4 redirects → `cant_read`; resolver returning null → fetch proceeds.
- [ ] **Step 2:** FAIL → implement `fetch.ts` → PASS.
- [ ] **Step 3:** Write `index.ts`: OPTIONS/POST like voice; `requireUser`; `pickProvider` or `missing_key`; parse body by content type. Link only: `parseLink` (null → `bad_link`), `fetchHtml`, then Instagram → `instagramCaption` (null → `cant_read`), else `extractJsonLdRecipe` → `sourceToPrompt`, else `htmlToText` (fewer than 200 letters → `cant_read`). Text: trimmed, 1..20000 (> → `too_large`, empty → `cant_read`). Images: 1–3, type/size checks (`too_large` / `cant_read`), base64 data URLs, `structureDraft(p, p.visionModel, SYSTEM_PROMPT, [text intro, ...images])`; other paths use `p.chatModel` and a user message `Page content:\n"""\n…\n"""`. `!is_recipe` → `not_a_recipe`. `source_url` = normalised link (`parseLink(url)?.href`, ≤ 2000) or `""`. Errors logged as `link-recipe: <code> (<status>)` only.
- [ ] **Step 4:** `deno check supabase/functions/link-recipe/index.ts` and `deno test supabase/functions/` → PASS.
- [ ] **Step 5:** Commit `link-recipe: read a link, text or screenshots into a recipe draft`.

### Task 4: Migration 007 — source link and reports

**Files:**
- Create: `supabase/migrations/20261208000007_source_and_reports.sql`
- Modify: `supabase/tests/rls_test.sql` (new block before the anon section; anon checks added there)

**Interfaces:**
- Produces: `recipes.source_url text null`; `recipe_cards.source_url` (appended as the last column with `create or replace view`; if Postgres refuses, drop/recreate the view and the two RPCs as 006 did); table `public.recipe_reports(id uuid pk, recipe_id uuid not null → recipes on delete cascade, reporter_id uuid not null default auth.uid() → profiles on delete cascade, reason text null check (char_length(reason) <= 500), created_at timestamptz default now(), unique (recipe_id, reporter_id))`; grants: `insert (recipe_id, reason)` to authenticated only.

- [ ] **Step 1:** Add RLS tests (users alice `…0a`, bob `…0b`, recipes `10000000-…-01` alice's):
  - alice sets `source_url = 'https://www.giallozafferano.it/ricetta/x'` on recipe 01 → ok; `'ftp://x'` → fails; `'https://' || repeat('a', 2000)` → fails.
  - bob inserts a variation of 01 with `source_url = null` → stored value equals parent's (**Review Focus 3**); another with `'https://evil.example/'` → still parent's; bob updates his variation's `source_url` to null → unchanged.
  - alice sets recipe 01's `source_url = null` → ok (non-variation may remove).
  - bob reports 01 with reason → ok; again → fails (unique); bob reports his own variation → fails; bob reports as alice (`reporter_id` given) → fails; `select * from recipe_reports` → fails; reason of 501 chars → fails.
  - anon: insert into recipe_reports → fails.
- [ ] **Step 2:** `./supabase/tests/run_local_tests.sh` → FAIL at the first new test.
- [ ] **Step 3:** Write the migration: column + check; replace `recipes_before_write()` keeping the utensil normalisation and adding: `if tg_op = 'INSERT' and new.parent_recipe_id is not null then new.source_url := (select r.source_url from public.recipes r where r.id = new.parent_recipe_id); elsif tg_op = 'UPDATE' and old.parent_recipe_id is not null then new.source_url := old.source_url; end if;`; view; reports table with RLS on, revoke all, grant insert, policy `with check (reporter_id = (select auth.uid()) and exists (select 1 from public.recipes r where r.id = recipe_id and r.author_id <> (select auth.uid())))`.
- [ ] **Step 4:** Tests PASS (`ALL RLS TESTS PASSED`). Commit `Recipes keep their source link, locked on variations; members can report a recipe`.

### Task 5: App data layer

**Files:**
- Modify: `app/lib/data/recipe_draft.dart` (`sourceUrl`), `app/lib/data/models.dart` (`RecipeCard.sourceUrl`, plus `sourceHost` getter), `app/lib/data/repository.dart` (`saveRecipe(..., String? sourceUrl)`, `reportRecipe`), `app/test/helpers/fake_repository.dart`, `app/test/recipe_draft_test.dart`

**Interfaces:**
- Produces:
  - `RecipeDraft.sourceUrl` (`String?`, null when `""`/absent/not http(s)); `transcript` defaults to `''`.
  - `RecipeCard.sourceUrl` (`String?`) from `source_url`; `String? get sourceHost` → host without `www.`.
  - `Repository.saveRecipe(..., String? sourceUrl)` writes `source_url` on insert and update.
  - `Future<void> Repository.reportRecipe(String recipeId, {String? reason})` — inserts; a `PostgrestException` with code `23505` is swallowed (already reported).
  - Fake: records `reports` (`List<({String recipeId, String? reason})>`), `saved` cards carry `sourceUrl`.

- [ ] **Step 1:** Tests: `RecipeDraft.fromJson({'source_url': 'https://x.it/a', ...})` → `'https://x.it/a'`; `''` and `'javascript:x'` → null; missing transcript → `''`. `RecipeCard.fromMap` with `source_url: 'https://www.giallozafferano.it/r'` → `sourceHost == 'giallozafferano.it'`.
- [ ] **Step 2:** `cd app && flutter test test/recipe_draft_test.dart` → FAIL; implement; PASS.
- [ ] **Step 3:** Commit `App data: source link on recipes and drafts, report a recipe`.

### Task 6: Import sheet and the editor

**Files:**
- Modify: `app/pubspec.yaml` (add `image_picker`, `url_launcher`)
- Create: `app/lib/ui/link/link_recipe_sheet.dart`, `app/test/link_recipe_sheet_test.dart`
- Modify: `app/lib/ui/recipe_editor_screen.dart`, `app/lib/l10n/app_en.arb`, `app_it.arb`, `app/test/recipe_screens_test.dart`

**Interfaces:**
- Consumes: Task 5 (`RecipeDraft.sourceUrl`, `saveRecipe(sourceUrl:)`).
- Produces:
  - `Future<RecipeDraft?> showLinkRecipeSheet(BuildContext context)` and widget `LinkRecipeSheet({LinkRecipeClient? client})`.
  - `typedef LinkRecipeClient = Future<Map<String, dynamic>> Function({String? url, String? text, List<PickedImage> images});` — default calls `Supabase.instance.client.functions.invoke('link-recipe', ...)` (JSON body, or multipart `image` files + `url` field); throws `FunctionException` as voice does. `class PickedImage { Uint8List bytes; String name; String mimeType; }`.
  - Editor state `_sourceUrl` (from the loaded card on edit/fork, from the draft on import); sent as `saveRecipe(sourceUrl: _sourceUrl)`.

- [ ] **Step 1:** Sheet tests with a fake client: shows link field, "Read it", "paste the text", "add screenshots" and the pencil note; reading a link pops a `RecipeDraft` with its `sourceUrl`; a `cant_read` error shows the message and opens the paste box with the link kept; sending text sends `url` too; `bad_link` message.
- [ ] **Step 2:** Editor tests (`recipe_screens_test.dart`, fake repo): after an import the source line "Source: giallozafferano.it" with a remove button shows and saving sends `sourceUrl`; tapping remove → saved `sourceUrl == null`; editing a recipe with a source and saving keeps it (**Review Focus 5**); "Make it my way" on a recipe with a source shows the line without remove and sends the parent's URL; the "From a link" action is absent on edit and on "Make it my way".
- [ ] **Step 3:** FAIL → implement the sheet (layout and error mapping modelled on `voice_recipe_sheet.dart`; images via `ImagePicker().pickMultiImage(limit: 3, maxWidth: 2000, imageQuality: 85)`), the editor action beside voice (same condition), `_fillFromDraft(RecipeDraft)` shared by voice and import, and the source line. Strings EN+IT. PASS.
- [ ] **Step 4:** `flutter analyze` clean. Commit `Import a recipe from a link, text or screenshots`.

### Task 7: Recipe page — credit and Report

**Files:**
- Modify: `app/lib/ui/recipe_detail_screen.dart`, `app/lib/l10n/app_en.arb`, `app_it.arb`, `app/test/recipe_screens_test.dart`

**Interfaces:**
- Consumes: Task 5 (`RecipeCard.sourceUrl/sourceHost`, `Repository.reportRecipe`).

- [ ] **Step 1:** Tests: a recipe with a source shows "Adapted from giallozafferano.it" under the description, as a link (launch via `url_launcher`, `LaunchMode.externalApplication`); none without a source. "Report" text appears at the very bottom on someone else's recipe and not on my own; tapping it opens a dialog with an optional reason; Send calls `reportRecipe('r1', reason: '…')` and shows "Thanks, we'll take a look."; Cancel sends nothing.
- [ ] **Step 2:** FAIL → implement (Report as a small muted `TextButton` after the comments fold, right-aligned, `n.small` in pencil colour) → PASS.
- [ ] **Step 3:** Commit `Recipe page: credit the source and a quiet Report link`.

### Task 8: Docs and full verification

**Files:**
- Modify: `README.md` (Known gaps: remove "import from URL"; note reports are read in the dashboard; mention `link-recipe` deploy next to voice), spec status line → "approved by Stefano in conversation".

- [ ] **Step 1:** Update docs.
- [ ] **Step 2:** Run all: `deno test supabase/functions/`, `./supabase/tests/run_local_tests.sh`, `cd app && flutter analyze && flutter test`. All green.
- [ ] **Step 3:** Commit `Docs: import from a link and reports`.
