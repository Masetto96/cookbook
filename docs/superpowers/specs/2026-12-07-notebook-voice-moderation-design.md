# Notebook layout, drawn avatars, utensils, word filter, voice recipes

Date: 2026-12-07 · Status: approved by Stefano in conversation ("while the other agents do the work")
Builds on: 2026-12-04-simple-cookbook-design.md (paper look, Kalam + Literata, colours).

## Why

The app should feel like a family's notebook cookbook: navigation like the
bookmark tabs of a notebook, recipes laid out like a notebook page. Profiles
get drawn, cooking-themed avatars instead of photos. A simple word filter keeps
vulgar content out. Recording a recipe by voice makes adding recipes easy for
people who would never type one.

## Decisions

1. **Notebook feel.** Ruled lines and margin drawn in code (no background
   photo). Optional: a tiny repeating paper-grain tile (≤ 20 KB) if it helps.
2. **Bookmark-tab navigation** replaces the bottom bar. Wide screens: a column
   of coloured paper bookmark tabs on the left edge of the notebook; the active
   tab sits flush with the page. Tabs: logo (no name yet: the app name is
   TBD, keep it in one l10n key), Recipes, Search, Favorites, + New recipe,
   Me (profile, with avatar), "What is this?" (short note about the cookbook).
   Phones: tabs fold behind a bookmark ribbon at the top that opens them.
3. **Recipe page like a notebook spread.** Wide: ingredients (with servings
   scaler) in a side column, method beside it, utensils listed with the
   ingredients. Phone: stacked, ingredients first.
4. **Drawn avatars, no photos.** 5 cooking-themed drawings in the ink style
   (wooden spoon, whisk, moka pot, lemon, garlic), each user picks one + a
   colour from ~6 ink colours. Photo upload for avatars is removed.
5. **Logo:** a drawn notebook with a wooden spoon as bookmark. Mark only, no
   wordmark (name comes later).
6. **Utensils (work in progress, keep simple).** A recipe can list utensils
   from a fixed set, shown with simple icons on the recipe page and picked as
   toggle chips in the editor. Set (key → IT / EN):
   `oven` forno/oven, `stove` fornelli/stove, `pot` pentola/pot,
   `pan` padella/pan, `baking_tin` teglia/baking tin, `mixer` planetaria o
   sbattitore/mixer, `blender` frullatore/blender, `whisk` frusta/whisk,
   `rolling_pin` mattarello/rolling pin, `scale` bilancia/scale.
   Icons: Material icons where one fits, else a simple glyph; refine later.
7. **Word filter (deterministic).** A fixed list of vulgar words (Italian +
   English). If any text contains one, saving is refused and the message names
   the word. Applies to recipes (manual and voice: title, description, fork
   note, ingredient lines, steps), comments, profile display name and bio.
   Enforced in the database (cannot be bypassed); the app shows a friendly
   message. Matching: case-insensitive, accents removed, simple leetspeak
   folded (0→o 1→i 3→e 4→a @→a $→s), whole words only. Food words that double
   as slurs/vulgarities (finocchio, fava, fico, passera, …) are NOT on the list.
   The list itself is not readable by clients.
8. **Voice recipes.** "Record" button in the new-recipe screen with a visible
   note: "Your voice is not saved". Up to 2:00 (timer, auto-stop). Audio goes
   to a Supabase Edge Function, which forwards it to Groq Whisper
   (whisper-large-v3-turbo) for the transcript, then to Groq
   `openai/gpt-oss-120b` with a strict JSON schema to get
   `{title, kind, servings, ingredients[], steps[], description, utensils[]}`.
   Nothing is written to disk or storage at any point; Groq zero-retention is
   switched on in the Groq console. **The result never publishes directly: it
   fills the normal editor, where the user reviews and changes anything, then
   saves or publishes as usual** (so the word filter applies too).
   Errors (too long, no speech, Groq down) are shown in plain words.

## Approaches considered

- Word filter in the app only (instant, but bypassable) vs in the database only
  (safe, single list) vs both. **Chosen: database is the authority**; the app
  maps the database error to a friendly message. One list, no duplication.
- Voice provider: Groq (free, no card, no training, zero-retention toggle) vs
  DeepInfra (≈1–2 cents/month, card needed) vs Gemini (free tier trains on
  data and isn't allowed for EEA apps) vs in-browser speech (Chrome sends audio
  to Google; unreliable). **Chosen: Groq**, DeepInfra as fallback.
- Avatars as bundled SVG assets (crisp, tiny) vs PNGs. **Chosen: SVG** via
  `flutter_svg`; colour applied at render time.

## Contracts

### Database (new migration 20261207000004_notebook.sql)
- `profiles`: drop `avatar_path`; add `avatar_key text not null default 'spoon'
  check (avatar_key in ('spoon','whisk','moka','lemon','garlic'))`,
  `avatar_color text not null default 'ink' check (avatar_color in
  ('ink','tomato','basil','saffron','plum','olive'))`.
- `recipe_cards` view and `search_people`: replace `author_avatar_path` /
  `avatar_path` with `author_avatar_key, author_avatar_color` /
  `avatar_key, avatar_color`.
- `recipes`: add `utensils text[] not null default '{}'`, every element in the
  set above (check constraint), no duplicates (normalise in the existing
  before-write trigger).
- `fork_recipe` copies `utensils`.
- Word filter: private table of words (RLS on, no policies, no grants), a
  function `public.find_banned_word(t text) returns text` (null if clean),
  triggers on recipes, recipe_ingredients, recipe_steps, comments, profiles
  that raise `errcode = 'P0001'`, message `banned_word`, `detail` = the word.
- Tests in supabase/tests/rls_test.sql, run locally with Postgres 17.

### App
- `Profile`, `PersonResult`, `RecipeCard`: avatar key + colour instead of path;
  `RecipeCard.utensils` (List<String>). `saveRecipe(..., utensils)`.
- Avatar widget: `CookAvatar(avatarKey, colorKey, size)` in
  `lib/ui/widgets/cook_avatar.dart`; `AvatarPicker` (choose drawing + colour).
  Assets in `assets/avatars/*.svg`, logo in `assets/logo.svg`.
- Voice: `lib/ui/voice/voice_recipe_sheet.dart` exposes
  `Future<RecipeDraft?> showVoiceRecipeSheet(BuildContext)`; `RecipeDraft`
  (title, kind, servings, ingredient lines, steps, description, utensils) in
  `lib/data/recipe_draft.dart`. The editor gets a "Record by voice" action that fills
  its fields from the draft.
- Edge Function `supabase/functions/voice-recipe/index.ts`: requires a logged-in
  user, accepts audio ≤ 2:10 / ≤ 10 MB, reads `GROQ_API_KEY` from function
  secrets, returns the draft JSON. No storage writes, no logging of audio or
  transcript.

## Non-goals
- App name (Stefano will provide it). AI moderation. Reporting/admin tools.
- Storing transcripts. Voice editing of existing recipes.

## Left to the builders
Exact tab colours (from the existing palette family), drawing details, icon
choices for utensils, copy wording (EN + IT), recording format per platform.

## Round 2 (same day, approved by Stefano: "go with 1A")

Feedback on the first build: likes the paper feel; dislikes the font, the blue
cloth background, and that the menu/layout still feels like an app rather than
a notebook with bookmarks. Chosen from a specimen page (fonts 1, layout A):

- **Palette** (Stefano's): Eggshell `#f4f1de` (paper), Twilight Indigo
  `#3d405b` (ink: text, titles), Burnt Peach `#e07a5f` (margin line, accents,
  never small text on paper: contrast too low), Muted Teal `#81b29a` (ruled
  lines at low alpha, tabs), Apricot Cream `#f2cc8f` (tabs, highlights).
  Replaces the colours of the first spec. No blue cloth anywhere.
- **Fonts:** titles in **Playwrite IT Moderna** (Italian school handwriting),
  everything else in **Nunito**. Replaces Kalam + Literata.
- **Layout A:** the open notebook lies on the table and fills the screen; no app
  bar, no bottom bar. Wide: a two-page spread with a soft spine shadow and a
  few page edges underneath. Coloured index tabs stick out of the **right fore
  edge**; the open section's tab is page-coloured and joins the page. Phone:
  one page, tabs as narrow strips along the right edge.
- **Dark mode ("night notebook"):** dark indigo paper `#2b2d3e` on a darker
  table, light ink `#ece6d2`, dim teal rules, muted peach margin, darker tabs.
  A sun/moon switch at the bottom of the tabs (and in the phone tabs). Follows
  the device setting until the user picks; the choice is remembered on the
  device.
- **No recipe photos.** Each recipe has a drawn icon (`recipes.icon`, nullable;
  null = `pot` for savoury, `cake` for sweet), 12 keys: pot, pasta, soup,
  bread, pizza, fish, meat, salad, cake, biscuits, tart, jar. SVGs in
  `assets/recipe_icons/`, single ink colour tinted at render time like the
  avatars. Shown next to titles in lists and on the recipe page; picked in the
  editor **by the user only** (the voice function does not suggest one). Photo upload, storage access and
  `image_picker` are removed.
- **Utensils keep their icons** on the recipe page (with the ingredients).
- **Voice provider: DeepInfra** (Stefano has credits) when `DEEPINFRA_API_KEY`
  is set, Groq as fallback; same models. Web records WAV 16 kHz mono.
- **Cheapest DeepInfra models** (Stefano: "use the cheapest models"): Whisper
  large-v3-turbo ($0.0002/min, already the cheapest multilingual tier) and
  `mistralai/Mistral-Nemo-Instruct-2407` ($0.029/$0.03 per 1M tokens; lists
  Italian). Tries strict json_schema, falls back to json_object on 400/422.
  Groq (free) keeps gpt-oss-120b.
- **Feedback (simple, to revisit later):** a form on the About page. Table
  `public.feedback (user_id, body 1..2000, created_at)`: members can only
  insert their own; nobody reads it through the API; read in the dashboard.
  No word filter (private).

## Round 3 (same day; Stefano: "just build it", skipping the specimen)

- **Following.** One-way, no approval, private: you see whom you follow,
  never who follows you. Table `public.follows (follower_id, followee_id,
  created_at)`, no self-follow; RPCs `following_recipes(kind, page_size,
  page)` and `list_people()` (everyone but me, recipe count, `following`).
  Migration `20261207000005_follows.sql`. Follow button on someone's page and
  in the Friends list: a drawing of two people apart ("Follow") who step
  together and hug, with a small peach heart, when you follow ("Following");
  they let go when you stop (Stefano's request). Instant without animations.
- **Tabs, top to bottom:** Search, Friends, Recipes, Favorites, + New recipe,
  Me, What is this?
  - Friends: the people I follow; everyone else below / on the right page.
  - Recipes: the latest recipes of the people I follow only (savoury left,
    sweet right). Following nobody: a note pointing to Friends.
  - Search with nothing typed lists the latest recipes from everyone.
- **Covers.** The app opens on the shut notebook (`/`): indigo cloth cover,
  darker spine, peach elastic band, pasted label with the logo, the name and
  "Recipes of friends and family", and "Pick a bookmark to open the notebook".
  Tapping a bookmark opens it (the book slides into place, tabs follow); the
  logo in the margin shuts it again. A link straight to a page skips the
  cover. "What is this?" (`/about`) is the back cover: the note and the
  feedback form on a ruled sheet pasted on it. Night versions of both.
- **Recipe page.** Ingredients and method in larger text (18 px on the 28 px
  rules), a blank line between steps. The description sits under the title.
  Actions are one row of small drawings with tooltips (favourite, made it,
  my version, edit, delete) plus "Made by N people". Variations and comments
  are folded under their heading, closed by default.

## Round 4 (2026-12-08): "Make it my way"

- Forking is now a labelled, outlined button first in the recipe's action row:
  "Make it my way" / "Rifalla a modo mio", with a drawn icon (a pencil
  writing on a dog-eared page, `assets/make_it_mine.svg`). A second tap
  while copying is ignored.
- "I made this" and the "Made by N people" line are gone from the app (the
  `cooked_it` table stays in the database, unused).
- Fixed: in the sample-data preview the fake fork returned an id with no
  recipe, so the editor showed an error.
