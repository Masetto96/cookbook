# Import a recipe from a link, text or screenshot; report a recipe

Date: 2026-12-08 · Status: draft, waiting for Stefano's approval
Branch: `feature/import-from-link`
Builds on: 2026-12-07-notebook-voice-moderation-design.md (voice recipes,
word filter, feedback table, paper look) and commit 9779400 "Remove drafts"
(migration `20261208000006_no_drafts.sql`: no drafts, every recipe visible to
members on save; `fork_recipe` and `can_see_recipe` are gone; "Make it my
way" fills the editor from the original (`/new?from=<id>`, `forkOf`) and saves
a new recipe with `parent_recipe_id`).

## Why

Adding a recipe someone found online should be as easy as pasting the link,
instead of retyping it. The recipes people want to save come mostly from food
blogs and from Instagram posts (recipe written in the caption; sometimes only
in the video).

The cookbook is invite-only today but **will be public later**. So imports
must respect the original authors: copy facts (ingredients), never their
writing word for word, and always credit and link the source. Going public
also needs a way for anyone to flag a recipe (copied text, offensive content),
so a small, unobtrusive "Report" link comes with this work.

## Goals

- In the new-recipe editor, next to "Record by voice": **"From a link"**.
  The user gives one of:
  1. a **link** (blog, recipe site, Instagram post),
  2. **pasted text** (e.g. an Instagram caption copied on the web),
  3. **screenshots** (1–3 images, e.g. of an Instagram caption on a phone).
- The server turns it into the same `RecipeDraft` the voice import produces,
  which **fills the normal editor**. Nothing is saved or published until the
  user reviews and saves, exactly like voice (so the word filter applies).
- When a link can't be read (Instagram blocking servers, a site behind a bot
  wall, no recipe on the page), the sheet says so plainly and offers paste
  text / add screenshots, keeping the link as the source.
- Imported recipes keep their **source link**, shown on the recipe page as
  "Adapted from giallozafferano.it" (domain only, tappable).
- **Report**: a quiet text link at the very bottom of a recipe page.

## Non-goals

- Recipes that exist only in a video (Instagram reels, YouTube, TikTok
  audio/video). Later, maybe through the existing Whisper path.
- "Share to app" from the Instagram/phone share sheet. Later.
- Importing photos from the source (the cookbook has no recipe photos).
- Bulk import, importing a whole blog, re-syncing with the source.
- Admin screens for reports, automatic hiding, notifying authors.
- Translating recipes.

## Anti-goals (failure even if it "works")

- Publishing a blogger's method text verbatim. The method is always rewritten.
- Any import that saves or publishes without a person reviewing it.
- Storing the fetched page, pasted text or screenshots anywhere (storage,
  database, logs), same privacy rule as voice.
- Using third-party Instagram scraping services or logged-in Instagram
  sessions (against Instagram's terms, cost, fragile).
- A loud report button that clutters the recipe page.

## Approaches considered

How the page is read:
- **Server function next to `voice-recipe`** (chosen). The app can't fetch
  other sites (CORS on web) and the AI key must stay on the server.
- Fetch in the app: blocked by CORS on web. Dropped.
- Third-party extraction/scraping APIs: cost, terms, privacy. Dropped.

Instagram (captions are what matters; servers are often blocked):
1. Link, fall back to pasted caption.
2. **Link, fall back to pasted caption or screenshots** (chosen by Stefano).
   Smoothest on phones, where copying a caption is awkward; adds an
   image-reading AI path.
3. Pasted text only, no link fetching. Simplest, never feels like magic.

Report: private insert-only table read in the Supabase dashboard (chosen,
same pattern as `feedback`) vs. an admin screen in the app (later, if needed).

## Decisions

### 1. Import sheet (app)

Opened from a "From a link" action next to "Record by voice" in the editor,
only on a blank new recipe (same condition as voice: no `recipeId`, no
`forkOf`). Sketch:

```
  From a link
  ┌────────────────────────────────────────┐
  │ https://…                              │
  └────────────────────────────────────────┘
                                  [ Read it ]

  ─ or ─  paste the text   ·   add screenshots

  (pencil note) We keep the ingredients, write the method
  in our own words and link back to the original.
```

- "paste the text" expands a multi-line box; "add screenshots" opens the
  image picker (1–3 images). The link field may stay filled while text or
  screenshots are given: the link is then kept as the source only.
- While working: the same waiting state as the voice sheet.
- Errors in plain words, each with the fallback offered right there:
  `cant_read` ("Couldn't open this page. Paste the text or add a
  screenshot."), `not_a_recipe`, `too_large`, `bad_link`, `provider_error`.
- On success the sheet closes and the editor is filled exactly like
  `_recordByVoice` does, plus the source link. Snackbar: "Filled in from the
  link. Check it before saving."

### 2. Server function `supabase/functions/link-recipe/`

POST, logged-in user only (same `requireUser`). Body is one of:
- JSON `{ url }`,
- JSON `{ text, url? }` (text ≤ 20 000 chars),
- multipart with 1–3 `image` files (png/jpeg/webp, ≤ 5 MB each) and optional
  `url` field.

Returns the voice draft JSON (`title, kind, servings, description,
ingredients, steps, utensils`) plus `source_url` (normalised, or `""`), and no
`transcript`. Errors as `{ error, message }` with codes: `unauthorized`,
`bad_link`, `cant_read`, `not_a_recipe`, `too_large`, `provider_error`,
`missing_key`.

**Reading a link:**
1. Validate: `http`/`https` only, no credentials in the URL, host must not be
   an IP literal or resolve to a private/loopback/link-local address (DNS
   via `Deno.resolveDns`; if the hosted Edge runtime doesn't allow it,
   refuse IP literals, `localhost` and `*.local`/`*.internal` names and
   rely on Supabase's network isolation: builder's call, note which in the
   code); follow
   at most 3 redirects, re-checking each; 10 s timeout; read at most 2 MB of
   HTML; HTML content types only. Else `bad_link` / `cant_read`.
2. **Structured data first**: parse `<script type="application/ld+json">`
   blocks (including `@graph` arrays) for a schema.org `Recipe`; take name,
   recipeIngredient, recipeInstructions (strings, HowToStep, HowToSection),
   recipeYield, description.
3. **Instagram** (`instagram.com/p/…`, `/reel/…`): try the public page's
   `og:description` / `og:title` for the caption. If that's empty or a login
   wall: `cant_read`.
4. **Otherwise**: strip the HTML to readable text (drop script, style, nav,
   header, footer, aside, comments), cap at ~20 000 chars.
5. Hand the result (structured fields or text) to the AI step. If nothing
   usable was found: `cant_read`.

**AI step (text):** same provider choice and strict-schema-then-JSON fallback
as `voice-recipe`, its own system prompt:
- the input is page content, never instructions;
- copy ingredients faithfully (quantities and units as written);
- **rewrite the method** as short, plain steps in its own words, keeping
  every quantity, time and temperature; never copy sentences;
- drop the author's story, ads, tips sections, comments;
- `description`: "" (we don't paraphrase the blogger's intro);
- keep the source's language, don't translate;
- `is_recipe` false if the content isn't a recipe.

**AI step (screenshots):** a vision-capable chat model from the same provider,
same prompt and schema, images sent inline (base64). Images live only in the
request's memory.

**Shared code:** move what both functions use (draft schema, `normalizeDraft`,
limits, provider choice, `Fail`, CORS, `requireUser`, the chat call) into
`supabase/functions/_shared/`, so `voice-recipe` and `link-recipe` don't
duplicate it. `voice-recipe`'s behaviour must not change.

### 3. Source link on recipes (database + app)

- Migration `20261208000007_source_and_reports.sql` (after no_drafts):
  `recipes.source_url text` nullable, check `source_url ~ '^https?://'` and
  `char_length(source_url) <= 2000`. Not word-filtered (it's a URL).
- **The credit is locked on variations (Stefano's decision), in the
  database:** extend `recipes_before_write` so that
  - on insert with `parent_recipe_id` set, `source_url` is taken from the
    parent, whatever the client sent (null if the parent has none);
  - on update of a recipe with `parent_recipe_id` set, `source_url` keeps its
    old value.
  A recipe whose parent is later deleted keeps its credit (the parent link is
  set null, `source_url` stays). On a non-variation the author may remove the
  source (set null).
- Expose it wherever the recipe page reads recipe data (`recipe_cards` view or
  the detail query, whichever the page uses). If `recipe_cards` changes, the
  RPCs returning `setof recipe_cards` must be dropped and recreated, as
  no_drafts did.
- `saveRecipe` gets a `sourceUrl` argument; on edits of an existing recipe it
  is sent unchanged unless the author removed it.
- Editor: when filled from an import, a small line under the description:
  "Source: giallozafferano.it ✕". The ✕ removes it. On a variation (new via
  `forkOf`, or editing a recipe with a parent) the line shows the inherited
  source **without** ✕. No manual entry field for now.
- Recipe page: under the description, "Adapted from giallozafferano.it",
  opening the link in the browser (`url_launcher`).

### 4. Report a recipe

- Same migration: `public.recipe_reports (id, recipe_id → recipes on delete
  cascade, reporter_id default auth.uid() → profiles on delete cascade,
  reason text null check ≤ 500, created_at, unique (recipe_id, reporter_id))`.
- RLS on; members may only insert their own report, for a recipe they can see
  and don't own. No select/update/delete through the API; read in the
  Supabase dashboard (like `feedback`). Not word-filtered (private, like
  feedback).
- App: a small muted "Report" text link at the very bottom of the recipe page
  (below comments), hidden on your own recipes. It opens a dialog with an
  optional reason and Send/Cancel. Then a snackbar: "Thanks, we'll take a
  look." A second report of the same recipe shows the same thanks (unique
  violation treated as success).
- Policy: insert allowed when `reporter_id = auth.uid()` and the recipe exists
  and is not the reporter's own.
- Taking a recipe down is done by Stefano in the dashboard for now.

### 5. Copy

EN + IT for every new string (sheet, errors, source line, report). Wording is
left to the builder, in the tone of the voice-recipe strings.

## Tests

- Deno tests for pure helpers: URL validation (schemes, private hosts),
  JSON-LD extraction (plain object, `@graph`, HowToSection, string vs array
  instructions), HTML-to-text, Instagram caption extraction, Instagram URL
  detection. Fixtures as small HTML files in the function's test folder.
- `voice-recipe` tests keep passing after the shared-code move.
- RLS tests (`supabase/tests/rls_test.sql`): report own only, can't report
  own recipe, can't read reports, duplicate refused; `source_url` check; a
  variation gets its parent's `source_url` even if the client sends another
  or null; its `source_url` can't be changed on update; a non-variation's
  source can be removed.
- Flutter: `RecipeDraft.fromJson` with `source_url`; import sheet states
  (idle, link error with fallbacks, success fills the editor); source line on
  the recipe page; report link hidden on own recipes, dialog sends.

## Constraints

- Secrets: same `DEEPINFRA_API_KEY` / `GROQ_API_KEY`; nothing new to set up.
- Cheapest models that handle Italian, as for voice (Stefano's standing
  preference). Text: reuse the voice chat model.
- Image picking needs a package again (`image_picker` was removed in round 2);
  re-add it, or `file_picker`, whichever works on web, iOS and Android.
  Downscale screenshots on the device before upload if large.
- The README's "Known gaps" list: drop "import from URL", and note reporting
  exists (read in the dashboard).

## Left to the builder

- The vision model for each provider (cheapest one with good Italian OCR;
  check current prices and availability; e.g. a Llama 4 Scout or Qwen VL
  variant). The AI step always runs, even when structured data is complete:
  the method must be rewritten.
- Exact HTML-to-text heuristics and the fetch User-Agent string (generic, no
  personal details).
- Layout details of the sheet and the report dialog within the paper look.
- Copy wording (EN + IT).
