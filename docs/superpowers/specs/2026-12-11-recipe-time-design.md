# Recipe time

## Why

So a reader knows how long a recipe takes. It's information only: no search or filter by time.

## What

- One optional **total time** per recipe, in minutes. Preparation and cooking are not
  split.
- **Editor:** a time field next to "For N people", entered as hours and minutes. Empty is
  allowed and means "not given".
- **Recipe page:** shown on the existing kind/servings line, in the reader's UI language:
  `Savoury · For 4 people · 1 h 30 min`. Nothing is shown when it's empty.
- **Copy as text:** the time is included when it is set.
- **Imports (link, text, screenshots, PDF, voice):** the model fills it in when the source
  states a time (it adds up prep and cook if they are given separately); otherwise it
  stays empty.
- **"Make it my way":** the variation starts with the original's time, like the other
  fields.
- Existing recipes have no time until someone edits them.
- Long waits (overnight rising, marinating) aren't modelled; writers mention them in the
  steps.

## Approaches

1. **Number of minutes** (chosen): consistent display in every UI language, simplest
   editor, and a time search stays possible later.
2. Free-text line ("2 h + overnight"): handles waits, but it stays in the writer's
   language and wording, so it can't be formatted consistently.
3. Number plus optional note: covers both cases, but adds a field for a rare case,
   against the app's "keep recipes simple" direction (spec 2026-12-04).

## Data

- New migration: `recipes.total_minutes integer null`, with a check that it is between
  1 and 10080 (one week).
- `recipe_cards` view: expose `total_minutes`.
- Import draft schema (`supabase/functions/_shared/draft.ts`) and prompts: an optional
  `total_minutes`. Values that aren't valid are dropped (treated as not given), not
  clamped.

## Left to the builder

- The exact editor control (two small number boxes, or a picker), styled like the
  servings row.
- The duration format per language (e.g. "45 min", "1 h 30 min", "2 h"). All four UI
  languages need it.
- README: change "servings, times, tags, language" in the MVP list to what's true now.
