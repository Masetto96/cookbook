# My page without my recipes, and an editor on both pages

Date: 2026-12-12 · Status: draft, for Stefano's review

## Why

My recipes appear twice. The Stefy tab (My recipes) lists them, Savoury on
the left and Sweet on the right. Its "Your page and settings ›" line opens
my profile, which lists the same recipes again on the right page.

When I tap Edit profile, the whole editor goes onto the left page: drawing,
ink, name, about you, tastes, Save. The left page is crowded, Save is below
the fold, and the right page still shows recipes I can't use while editing.

## Goals

1. **My own page has no recipe list**, on a spread or a phone.
   - Spread: the left page has my drawing, name, @username, about me, tastes
     and Edit profile. The right page has my settings: Language, then Change
     / Set password and Sign out.
   - Phone: the same, one after the other (profile, then settings).
2. **Editing on a spread (option C):** the left page has the big avatar
   preview, then Name, About you, In the kitchen, then Save and Cancel. The
   right page has the drawing gallery and the inks, with bigger tiles. The
   preview on the left changes as I pick on the right. There is no hint
   line ("pick a drawing on the right"): Stefano asked for none.
3. **Editing on a phone (option C):** the avatar preview with a **Change
   drawing** button next to it, then Name, About you, tastes, Save and
   Cancel. Change drawing (or tapping the avatar) opens a sheet from the
   bottom with the preview, the drawings, the inks and a **Done** button.
   The twelve taste words alone take about eight rows, so the page is
   still longer than a phone: **Save and Cancel are pinned** at the foot
   of the page, above the tabs, with what went wrong (e.g. a missing name)
   just above them; the page scrolls under them (Stefano, after the first
   build). On a 1440×900 spread Save is on the page without scrolling.
4. While editing, the settings (language, password, sign out) are hidden,
   as today. They come back after Save or Cancel.

## Non-goals

- **Someone else's page doesn't change:** their profile on the left, their
  recipes on the right.
- No new drawings or inks, and no change to what is saved.
- No "Settings" heading on the right page: it starts with the existing
  Language heading (my call, so no new text to translate).

## Anti-goals

- **Picks lost between the sheet and the page.** What I choose in the sheet
  shows on the page straight away. Cancel on the page still throws away
  everything, the drawing included.
- **The two pages out of step.** On a spread, the left preview must update
  on every tap in the gallery.

## Approaches

- **C: words left, gallery right (chosen).** Save is under the fields I type
  in, the drawings get a page of their own, and on a phone they move into a
  sheet, so the page is short on both sizes.
- A: picture left, words right. This is the smallest change, but on a phone
  it is the same long page as today.
- B: editor left, live preview right. You see the result as you go, but the
  left page stays long and Save has to be pinned.
- D: editing right on my page, with the right page switching between
  settings and choices. It is the most notebook-like, but also the biggest
  change, and it keeps the settings visible while editing, which Stefano
  doesn't want.

The mockups are at
`/private/tmp/claude-501/s/120427355705/scratchpad/edit-profile-layouts.html`
(local, not committed).

## How

- `ProfileScreen` (`app/lib/ui/profile_screen.dart`):
  - On my own page, `_about` drops the settings. They move to a new list
    for the right page. The recipe list and its filter appear only on
    someone else's page, and my own page doesn't load my recipes.
  - While editing, `_ProfileEditor` gives two halves: the words (left or
    phone) and the gallery (right). The editor keeps the drawing and ink in
    its own state, so the preview and the gallery stay in step.
- `AvatarPicker` (`app/lib/ui/widgets/cook_avatar.dart`): it gets a way to
  leave out its preview (the left page draws the preview) and a size for the
  bigger tiles on the right page. In the phone sheet it keeps its preview.
  The editor passes in the current drawing and ink, so the sheet opens on
  what I already picked.
- New text in en, it, es, fr: **Change drawing** and **Done**. French uses
  *tu*.

## Left to the builder

- The exact tile size on the right page (it must stay at least 52 px to
  tap), and how the gallery lines up with the left page's rules.
- The sheet's height on small phones (it scrolls if it doesn't fit).
- Tests: my own page shows no recipes and shows settings; someone else's
  page still shows recipes; a pick in the gallery updates the preview; a
  pick in the phone sheet carries over to the page and is saved.
