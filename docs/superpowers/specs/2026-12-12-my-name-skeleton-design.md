# A skeleton while my name loads

Date: 2026-12-12 · Status: draft, for Stefano's review

## Why

When the app starts it doesn't have my profile yet. Until the profile
arrives, my own tab and my page title say "My recipes" (with a book icon on
a phone). A moment later they change to my drawing and my name. The swap
reads as a flicker.

## Goals

1. While my profile is loading, my tab (side tab on a spread, bottom tab on
   a phone) and my page title show a **skeleton**: a faint circle where the
   drawing goes and a faint bar where the name goes, about the same size, so
   nothing jumps when the real ones arrive.
2. If the profile **can't be loaded** (offline, server error), they fall back
   to "My recipes" as today, so the skeleton never stays up forever.
3. A name made of **only spaces** is refused by the database, so "no name"
   can't happen.

## Non-goals

- A shimmer or pulse animation. It would look out of place on notebook
  paper (my call).
- Retrying a failed profile load. That works the same as today.
- Skeletons anywhere else in the app.

## Anti-goals

- **Screen readers hearing nothing.** While loading, the tab and title are
  still announced as "My recipes".
- **A skeleton that never goes away.** See goal 2.

## Approaches

- **Track "failed" next to `myProfile` (chosen).** Add a
  `myProfileFailed` notifier in `session.dart`, set when `reloadMyProfile`
  fails and cleared when it succeeds or I sign out. A missing profile that
  hasn't failed means it's still loading. The ~15 existing uses of
  `myProfile` don't change.
- Replace `myProfile` with a three-state value (loading, loaded, failed).
  Cleaner, but every use and every test that sets `myProfile.value` would
  have to change. Dropped.
- Assume a missing profile always means loading. The skeleton would stay up
  forever when the fetch fails. Dropped.

## Decisions

- **No name is already impossible**, so it needs no new fallback. At
  sign-up, `handle_new_user` uses the sign-up name, then the invite-list
  name, then the part of the email before the @, then the username. The
  editor refuses an empty name. The only gap is a name of only spaces, which
  `char_length(display_name) between 1 and 60` lets through.
- **Database (one migration):** the profiles check trims before counting,
  as `allowed_emails.name` already does. Any existing name of only spaces
  becomes the username first. `handle_new_user` treats a sign-up name of
  only spaces as missing and goes on to the next source.
- **`NameSkeleton` widget:** a circle the size of the drawing and a rounded
  bar about one short name wide. Both use the colour the text would have,
  at low opacity, so the skeleton works on a coloured tab, on an open tab
  and on the page, by day and by night.
- **Where:** the side tab (drawing 26), the bottom tab (drawing 22) and the
  My recipes page title (drawing 40). Each shows the skeleton when
  `myProfile` is null and `myProfileFailed` is false, my drawing and my name
  when the profile is loaded, and "My recipes" when the load failed.
- `myRecipesTitle` stays as the fallback for the failed case and for a
  stored name that is somehow still blank.

## Testing

- Flutter (`FakeRepository` gets a way to hold back or fail `profile()`):
  - While loading: no "My recipes" text, the skeleton shows, and screen
    readers still hear "My recipes" (wide and phone).
  - Loaded: the drawing and the name (existing tests).
  - Failed: "My recipes" with the book icon on a phone.
  - Large text and touch targets still pass.
- SQL (`rls_test.sql`): updating my name to spaces only is refused; a
  sign-up whose name is only spaces gets the email prefix.

## Left to the builder

- The bar's exact width and the opacity, within "faint".
- Where `NameSkeleton` lives (`lib/ui/widgets/`).
- The migration number: the next free one when built. The recipes-tab plan
  has already reserved `20261212000014`.
