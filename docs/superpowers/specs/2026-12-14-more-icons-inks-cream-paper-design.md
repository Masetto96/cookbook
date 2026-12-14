# More recipe icons, more inks, cream day paper

## Why

People pick near misses because the twelve recipe drawings don't cover what
they cook: a risotto and a chickpea stew filed under "soup", lentil köfte
under "biscuits", a focaccia under "pizza". Six inks is also a small choice
for both recipes and avatars. Separately, a user asked for a warmer look;
the day paper moves a little toward cream, the night stays as it is.

## What changes

**Recipe icons: 12 → 18.** New keys, appended after the current ones:
`rice`, `legumes`, `ovendish`, `greens`, `burger`, `saucepan`.

**Salad redrawn.** The `salad` key keeps its name; its drawing becomes the
"looking into the bowl" sketch (a bowl seen from slightly above, a leaf and
two tomatoes inside). Existing salad recipes simply show the new drawing.
The pasta drawing stays as it is.

**Avatar drawings: 13 → 14.** New key: `apple`.

**Inks: 6 → 12**, for recipes (`recipes.icon_color`) and avatars
(`profiles.avatar_color`) alike. New keys with day / night colours:

| key | day | night |
|---|---|---|
| berry | `#A1305A` | `#EE9BB8` |
| paprika | `#9F4E0F` | `#F0A868` |
| cocoa | `#70482E` | `#D9B093` |
| sea | `#1F6A7A` | `#8FCBD6` |
| blueberry | `#33609E` | `#9DBFF0` |
| lavender | `#5C4FA0` | `#B9B0EE` |

**Day paper: eggshell `#F4F1DE` → cream `#F6ECD6`**, and the table behind it
`#E8E2C6` → `#EADCBE`. The night notebook is not touched.

## Not in this change

- A pasta redraw: several options were tried, today's drawing was kept.
- Any change to the night notebook.
- The other sketched icons (polpette, curry, taco...). They can be added the
  same way later.

## Approach

One way fits: the same mechanism the current icons and inks use. Keys in the
database behind check constraints, one SVG per drawing tinted at render time,
names in the four .arb files. Alternatives considered and dropped:

- *Free colour picker (any hex).* Can't guarantee contrast on both papers,
  and old app versions couldn't fall back sensibly.
- *Dropping the database checks so lists live only in the app.* Loses the
  protection against junk values for no real gain.

## Details

- **Migration** (one file): drop and re-add `recipes_icon_check`,
  `recipes_icon_color_check` and the `profiles.avatar_color` check with the
  longer lists. Additive only: no existing row changes.
- **Drawings:** eight SVGs in the existing pen style (48 × 48, 2.5
  stroke, round caps, black, tinted in the app), redrawn cleanly from the
  approved sketches (in `2026-12-14-more-icons-sketches/` next to this file): six new ones in `assets/recipe_icons/`, a replacement
  `salad.svg` there, and `apple.svg` in `assets/avatars/`.
- **App lists:** `RecipeIcons.all`, `RecipeIconColors.all`, `avatarKeys`,
  `avatarColors`, `avatarColorsNight`; labels for every new icon, drawing and
  ink in en, it, es, fr (then `flutter gen-l10n`).
- **Pickers:** 18 icons and 12 inks must lay out cleanly in the existing
  pickers (icon menu, ink row, avatar picker) on a small phone. Comments and
  tests that say "twelve" are updated.
- **Contrast:** every ink keeps at least 5.0 on the cream paper. On cream,
  basil, saffron and paprika land just under (4.98, 4.86, 4.85), so their
  day colours are darkened just enough to reach 5.0: basil `#3A6E57`,
  saffron `#825E0F`, paprika `#9F4E0F`. The contrast notes in the code are
  recomputed.
- **Cream paper:** `Palette.eggshell` and `Palette.table` take the new
  values (names kept or renamed, builder's call). `PAPER` in
  `scripts/make_icons.py` follows, and the launcher icons are regenerated so
  the app icon matches the app. The web page's theme colour and manifest
  follow too. The sign-in emails keep their eggshell for now: they are set
  in the Supabase dashboard, not shipped with the app.
- **Old app versions:** draw an unknown icon as the pot and an unknown ink
  as plain ink, so nothing crashes, but they also save what they show:
  editing a recipe on an old build resets its drawing and ink, and changing
  one half of an avatar there resets the other. That can't be fixed in
  builds already installed. From this build on, a key the app doesn't know
  is kept (shown as the kind's drawing, in ink) until someone picks another.
  Ship the migration before the app build.

## Left to the builder

Exact strokes of the clean redraws, picker layout tweaks, label wording.
