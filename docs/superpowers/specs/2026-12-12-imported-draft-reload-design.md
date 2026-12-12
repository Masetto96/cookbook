# Keep an imported recipe through a reload (web)

## Why

On the web, a recipe imported by voice or from a link reaches the editor only
as go_router's `extra` on `/new/write`. go_router drops an `extra` it can't
store when the browser restores history (back/forward) or reloads the page, so
the editor opens empty and the import is lost without a word. Re-importing a
voice recipe means recording again and paying for another transcription. The
route also casts `s.extra as ImportedDraft?`, which throws on any other type.

## Goals

- After a reload or back/forward on the web, the editor opens filled with the
  import again.
- `/new/write` never throws on a missing or wrong-type `extra`.

## Non-goals

- Keeping edits made after the import (the browser's "Leave site?" question,
  already raised by `guardPageUnload`, warns about those).
- Any change people can see in the phone app.

## Approaches

1. **Copy in the tab's session storage (chosen).** Survives reload and
   back/forward; cleared with the tab. Needs a JSON form of the draft and a
   small web/stub store.
2. **Accept the loss and say so.** Back to the New recipe page with a note.
   Cheapest, but a voice recipe must be recorded again. Not chosen.
3. **go_router `extraCodec`.** Fixes back/forward only: on reload go_router
   starts from the bare URL with no history state. Dropped.

## Design

- `RecipeDraft.toJson()` (keys `fromJson` reads, so it round-trips) and an
  `ImportedDraft` JSON form that adds `byVoice`.
- An import store with one slot, `{id, draft}`: `save(id, draft)`,
  `load(id)` (the draft only if the id matches), `clear()`. Web: the tab's
  `sessionStorage`. Elsewhere: memory only, which also lets the VM tests act
  out a reload. Conditional export, like `ui/leaving/page_unload.dart`.
- `NewRecipeScreen._write` with an import: makes a short random id, saves the
  copy, pushes `/new/write?import=<id>` with the draft as `extra`. A blank
  "write it yourself" still pushes plain `/new/write`.
- Route `/new/write`: `extra is ImportedDraft` wins; otherwise the stored
  copy for `?import=`; otherwise a blank editor. With `?import=` and no copy
  (an old link in a new tab), redirect to `/new`. No new user-facing text.
- Saving the new recipe clears the store. A newer import replaces it; closing
  the tab removes it.

## Tests

Widget tests through `pumpNotebook` (`test/shell_test.dart`) and the fake
repository:

- `/new/write` with no `extra`: blank editor, no exception.
- `/new/write` with a wrong-type `extra`: blank editor, no exception.
- Reload: a stored copy, `/new/write?import=<id>` with no `extra`: the editor
  is filled with the import.
- `?import=` with no stored copy: lands on the New recipe page.
- `ImportedDraft` survives JSON and back.

A real browser reload is checked by hand in Chrome.
