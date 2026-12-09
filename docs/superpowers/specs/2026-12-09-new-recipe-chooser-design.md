# "New recipe" asks how first

Date: 2026-12-09 · Status: draft, approach and mockup approved by Stefano in conversation
Branch: `feature/new-recipe-chooser` (proposed)
Builds on: 2026-12-08-import-from-link-design.md, 2026-12-08-import-from-pdf-design.md,
2026-12-07-notebook-voice-moderation-design.md (voice).

## Why

Six ways to add a recipe exist, but "+ New recipe" opens a blank editor with
only two buttons: "Record by voice" and "From a link"
(`recipe_editor_screen.dart`, `_startActions`). Paste the text, screenshots and
PDF are inside the "From a link" sheet, where someone holding their mum's PDF
has no reason to look. A first page that asks "How do you want to add it?"
makes every way visible, and suits a family cookbook better than a blank form.

## Goals

- "+ New recipe" (`/new`) opens a **chooser page** with six rows, in this
  order: From a link · Add screenshots · Paste the text · Upload a PDF ·
  Record by voice · Write it myself. Web and mobile, day and night.
- **Each row goes straight to its action:** no sheet with more buttons in
  between.
- **"Write it myself" is one tap** to the blank editor, set a line apart from
  the imports.
- **Every import ends in the editor, filled in**, with the same snackbar as
  today. Nothing is saved until Save, as now.
- **Credit isn't lost:** pasted text and screenshots keep an optional link to
  the original, as the link sheet allows today.

## Non-goals

- **"Take a photo"** of a handwritten card or a cookbook page. Photos would go
  through the screenshot path, which rewrites the method. A family card needs
  the writer's words kept, as PDFs do, so that's a server decision for later.
- Any change to the `link-recipe` or `voice-recipe` functions, their limits or
  their prompts.
- Warning about unsaved changes when leaving the editor (there is none today).
- "Share to app" from other apps.

## Anti-goals

- Typing a recipe yourself becoming slower than one extra tap.
- An import that saves without the person checking it.
- Pasted text or screenshots losing the "Adapted from…" credit because the link
  field is gone.

## Approaches

- **A chooser page at `/new`** (chosen). It asks first, as Stefano described,
  fits the notebook look and works the same on web and mobile. Cost: one extra
  tap for typing.
- A pop-up over the blank editor when `/new` opens: less work, but it
  interrupts on arrival, and closing it is an unclear way to say "I'll type it".
- All six buttons at the top of the editor: no extra tap, but it's today's
  screen with more buttons and doesn't ask "how" first.

## Design

Mockup: `new-recipe-chooser.html` (shown in conversation, 2026-12-09).

### The chooser page

```
  New recipe
  How do you want to add it?          (pencil)

  (🔗) From a link
       A blog, a recipe site, Instagram
  (🖼) Add screenshots
       Up to 3, e.g. a caption
  (📋) Paste the text
       Copied from anywhere
  (📄) Upload a PDF
       One someone typed up
  (🎤) Record by voice
       Tell it out loud, up to 3 minutes

  (✏) Write it myself                 (one empty line above, dashed circle)
       Start with a blank page
```

- On the ruled paper, using `PageScroll` / `OnRules`. Each row is two rules
  tall: the name in bold, then a pencil hint. The whole row is tappable, with
  an icon in a circle on the left. If a translated hint doesn't fit, it wraps
  onto the next rule rather than being cut off.
- **Phone:** one page.
- **Wide (`NotebookLayout.isWide`):** rows on the left page. On the right page,
  three pencil notes, each with an empty line between them:
  "Whichever you pick, the recipe lands on the page for you to check. Nothing
  is saved until you press Save." · "Recipes from the web keep their
  ingredients, get the method in our own words, and link back to where they
  came from." · "Your voice, screenshots and files are never kept: they're
  read, then thrown away."
- The "+ New recipe" tab is selected, as it is today.

### What each row does

The existing sheets stay bottom sheets (max 560 wide, root navigator) on every
platform.

| Row | Opens | Then |
|---|---|---|
| From a link | the link sheet, link field focused | as today; on `cant_read` / `not_a_recipe` / `no_text` it offers paste and screenshots right there and keeps the link as the source. The PDF button leaves this sheet. |
| Add screenshots | the image picker straight away (up to 3, existing `pickScreenshots`) | if cancelled: back on the chooser, nothing opens. Otherwise a sheet: "3 screenshots", optional "Where did you find it? (optional)" link field, "Read them". |
| Paste the text | a sheet with the text box focused | optional "Where did you find it?" link field under it, then "Read the text". |
| Upload a PDF | the file picker straight away (existing `pickPdf`, 10 MB check) | if cancelled: back on the chooser. Otherwise a sheet in its "Reading the recipe…" state. No link field (family document, no source). On `pdfCantRead` it offers "Add screenshots" right there. |
| Record by voice | the voice sheet, unchanged | as today. |
| Write it myself | the empty editor | — |

Errors, waiting states, credit and review notes, the limits and the
`linkRecipeClient` calls stay the same as in the link sheet today. When a link
is given with text or screenshots it is sent as `url`, so the source is
credited exactly as now.

### The editor

- A successful import, or "Write it myself", replaces the chooser with the
  editor. Imports fill it through the existing `_fillFromDraft`, with the same
  snackbars ("Filled in from the link…", "Filled in…", "Written down from your
  recording…").
- **Back from the editor of a new recipe returns to the chooser** (phone back
  gesture, the margin back arrow, the browser back button). A filled draft is
  lost on back, as it is today when leaving the editor.
- The "Record by voice" / "From a link" buttons and the `editorStartNote`
  above the new-recipe form are removed.
- **Unchanged:** editing a recipe (`/recipe/:id/edit`) and "Make it my way"
  (`/new?from=<id>`) go straight to the editor, with no chooser.

### Words

New strings, in EN · IT · FR · ES (`l10n_test` checks all four): the question,
"Write it myself", the six hints, "Where did you find it? (optional)",
"Read them" plus a count of the chosen screenshots, and the three right-page
notes. Row names reuse the existing strings where the words match ("From a
link", "Paste the text", "Add screenshots", "Upload a PDF", "Record by voice").
Strings no longer used are deleted (`editorStartNote`, and
`editorVoiceButton` / `editorLinkButton` if nothing else uses them).

## Left to the builder

- **How the chooser and the editor share `/new`:** for example `/new` for the
  chooser and a pushed `/new/write` for the editor, with the draft passed as
  route `extra`. That gives back-to-chooser and browser back for free.
  `NotebookShell.tabFor` must then count the editor's path as the New recipe
  tab too.
- **How the link sheet splits into modes** (link / text / screenshots / PDF).
  The suggestion is one sheet with a starting mode, so `_send`,
  `_problemFor`, the errors and `_attempt` stay in one place.
- Exact icons (Material outlined icons that match today's sheet buttons).
- Tests: the chooser rows open the right thing; cancelling a picker stays on
  the chooser; an import lands in a filled editor; back returns to the chooser;
  edit and fork skip the chooser; screenshots and paste send `url` when it's
  given. Update `recipe_screens_test` and `link_recipe_sheet_test`, which use
  today's editor buttons.
