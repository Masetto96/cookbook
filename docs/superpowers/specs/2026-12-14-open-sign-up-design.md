# Opening the cookbook to everyone

Date: 2026-12-14 · Status: approved by Stefano in conversation (2026-12-14)
Branch: `feature/open-sign-up`

## Why

Today only people on the invite list (`private.allowed_emails`) can join. Stefano
wants anyone to be able to sign up. He doesn't expect much traffic, so this
work is about being **safe** when strangers can join, not about handling
load. His worries, in his words: strangers posting bad stuff (so it must be
moderated), compliance with EU rules, and "other things".

It started from a smaller problem: usernames are made from the part of the
email before the @, so showing them gave away part of people's emails. The
profile no longer shows the username (commit 7511fb9 on develop), but it can
still be found through search and in the data the app receives.

## Goals

The work comes in four parts, built in this order on one branch. Part 4, the
switch that lets anyone in, comes last, so everything else is in place on the
day the doors open. Parts 1–3 are useful even before then.

1. **Names that don't leak the email.** No username or display name is ever
   made from the email again. Existing members get new usernames too.
2. **Moderation after the fact.** Anyone can report a recipe, a comment or a
   profile. Stefano hides a post with one tap from the report email. The
   author sees why. One account can't flood the app.
3. **EU basics.** A privacy page and a rules page, a line at sign-up
   accepting them, a "Delete my account" button, and no visitor data sent
   to Google for fonts.
4. **Opening up.** Anyone can create an account.

## Non-goals

- **Checking posts before they appear**, by Stefano or by an AI. He chose
  to moderate after the fact (see Approaches).
- **Per-account limits on the paid AI features** (voice, import, translation).
  Counting use per account is usage tracking, which Stefano has decided
  against for now. A monthly spending cap at each provider bounds the cost
  instead (dashboard step, below).
- **Private recipes or profiles.** Stefano decided that everything stays
  visible to everyone.
- **Banning people.** For now, Stefano deletes a bad account in the Supabase
  dashboard (Authentication → Users).
- **More than one moderator.** Stefano is the only one.
- **A "Download my data" button.** People ask by email, and Stefano sends it
  (see part 3).
- **Moving email away from Gmail.** That happens when there's a domain.
- **Play Store or App Store.** The APK and the web app stay as they are.
- **A captcha.** Stefano decided against one for now. Supabase asks for a
  captcha at every sign-in, which would lock out older APKs and break the
  invite welcome emails. The project-wide hourly cap on sign-in emails is
  the bot protection instead. Add a captcha later only if bots show up.

## Anti-goals (failure even if it works)

- **Any part of someone's email visible to another member**: in a name, a
  username, search results, or data the app receives.
- **A moderation link that acts when merely opened.** Email apps and spam
  scanners open links by themselves, so a link must never hide a post
  without a deliberate tap.
- **Deleting when Stefano meant to hide.** Hiding is always undoable.
- **Locking out current members.** Members on older APKs, and members who
  are already signed in, keep working (see Constraints).
- **Collecting new data about people**, such as usage counts or analytics.

## Constraints

- **Supabase free plan:** no Pro-only features.
- **No usage tracking:** no new tables or columns that record what people
  do. Counting rows that already exist (for example, recipes created today)
  is fine.
- **The database is the authority**, as with the word filter: rules are
  enforced in Postgres (RLS, triggers). The app maps errors to friendly
  messages.
- **Four languages** (it, en, es, fr). All new text is gender-neutral: it
  `*`, es `-e`, fr `·`, and French uses *tu*. Run `flutter gen-l10n` after
  editing `.arb` files (the generated files are not in git).
- **Old APKs keep running.** Android members install from GitHub Releases
  and may not update for a while. Existing tables, columns, views and RPCs
  that the current app uses must keep working. In particular,
  `recipe_reports` inserts, `author_username` in recipe data and `username`
  in profiles stay, with new values. New columns are added, never renamed.
- **Edge Functions are deployed by hand** (`supabase functions deploy`).
  This design adds none (moderation goes through the database), so only
  `translate-recipe` needs redeploying after its small change.
- **Resend's test sender only reaches `notify_email`**, which is Stefano. So
  the app can't email members; anything that tells the author something
  is shown in the app.
- **RLS tests** run in a plain `postgres:16` container
  (`supabase/tests/rls_test.sql`), not in the local Supabase database.

## Approaches

### When stranger content gets checked (the main choice)

- **A. After it's up (chosen).** Reports on everything, plus a one-tap hide
  in the report email. It's the least work and suits low traffic and one
  moderator. The cost: bad content stays visible until someone reports it
  and Stefano acts. The word filter and the daily limits shrink that gap.
- **B. Newcomers wait once.** A new account's posts stay hidden until
  Stefano approves the person. That's the strongest guarantee, but every new
  person waits, and it adds an approval flow. Not chosen.
- **C. AI check before posting.** It catches more than a word list, but it
  costs money per post, sometimes blocks fine posts, and sends everyone's
  text to an outside AI service. Not chosen.

### How the work is shipped

All four parts go on one branch (`feature/open-sign-up`), as Stefano asked,
with part 4 last. Separate branches per part were possible, but that's not
what he asked for. The builder may still merge parts 1–3 to `develop` early
if Stefano agrees.

## Design

### Part 1: Names

- **New usernames are random**, for example `cook_` followed by 6 random
  characters from `[a-z0-9]`, retried until unique. `handle_new_user` no
  longer reads `split_part(new.email, '@', 1)` or
  `raw_user_meta_data ->> 'username'` for anything.
- **New display names** come from sign-up metadata or from the invite-list
  name (kept, so names Stefano has already entered still work). Otherwise
  the person gets a neutral placeholder and is asked for a name.
- **Asking for a name:** a new column `profiles.name_chosen boolean`. When
  it's false, the app shows a "What should we call you?" step right after
  sign-in, before anything else (and before the password offer). Saving a
  name sets it to true. The word filter applies as usual.
  *My call:* the placeholder is "Cook" in the person's language, if the
  `display_name` column allows that. The builder picks the mechanism.
- **Existing members:** a migration gives every existing profile a new
  random username. A member whose display name still matches their email
  prefix gets `name_chosen = false`, so they're asked once. Everyone else
  gets `true`. "Matches" means equal once both are lowercased and stripped
  to letters and digits, which also catches names that an earlier
  migration set from the username.
  *My call:* their names stay until they choose a new one. Only friends
  can see the app before opening day, so there's no hurry. As part of part
  4, any name still unchosen on opening day is replaced with the
  placeholder, so no email prefix is visible once strangers can join. The
  name step accepts whatever the person types, including their old name if
  they choose it deliberately.
- **Accounts that never confirmed their email** (someone typed an address
  but never entered the code) don't appear in people lists, in search or
  under "cooks like me".
  *My call:* filter on `auth.users.email_confirmed_at is not null` in
  those RPCs. Whether to clean such accounts up later is the builder's
  call.
- **Search** no longer matches on username: the `search_people` RPC and the
  client filter in `recipe_list.dart` (`foldForFilter('${p.displayName}
  ${p.username}')`) match the display name only. Random usernames are
  meaningless to search for anyway.
- **Admin emails** keep `Name (@username, email)`. Only Stefano sees them.

### Part 2: Moderation

**What can be reported:** recipes (as today), comments and profiles. A
profile report is about the person's name or bio. The report box offers
reasons: offensive, spam, illegal, other. A free-text note is optional.
*My call:* a new reports table (or tables) covers comments and profiles,
and `recipe_reports` keeps working for old APKs. The builder chooses the
shape.

**The report email** (to `notify_email`, as today) shows the reported text,
who reported it and why, who wrote it, and two buttons: **Hide it** and
**It's fine**.

- Each button is a link to a page **in the web app**,
  `<app_url>/#/moderate?t=<token>&a=hide|keep` (the web app routes after
  the `#`, because GitHub Pages only serves real files). `app_url` is the
  GitHub Pages address, with or without a trailing slash, kept in a new
  Vault secret. The token is random, one per report, and
  valid for 30 days. The page can be opened signed out. It shows the
  reported text and a confirm button.
  On the free plan, Supabase Edge Functions can't serve HTML pages (they
  send it as plain text without a paid custom domain), so the page lives in
  the app. The page calls two database functions that anyone holding a
  valid token may call (`moderation_report(token)` and
  `moderate(token, action, reason)`), so no Edge Function is needed.
- **Opening the link only shows the page.** The action happens when
  Stefano taps confirm. This matters because email scanners open links on
  their own (see Anti-goals).
  *My call:* the token is enough, with no sign-in. It only works for that
  report, and it expires.
- **Hide it** sets `hidden_at` and `hidden_reason` on the post and closes
  the report. **It's fine** closes the report and changes nothing else.
- **The reason** (offensive, spam, illegal, other) is picked by Stefano on
  the page, pre-set to the reporter's reason. Reports from old APKs have
  no reason, so it starts at "other".
  *My call.*
- The confirmation page also offers **Show it again** for a hidden post, so
  a hide can be undone from the same email.

**What hidden means:**

- **A hidden recipe or comment** is visible only to its author, and doesn't
  appear in lists, search, "cooks like me" or counts for anyone else. RLS
  and the views enforce this, not the app. That includes saved
  translations (`recipe_translations`) and the `translate-recipe` function,
  which reads recipes with the service key and must skip hidden ones.
- **The author sees the post marked** "Hidden by the moderator: offensive"
  (the reason in their language), with a line saying they can write to the
  contact address if they think it's a mistake. This is the EU Digital
  Services Act's "statement of reasons" and redress route.
- **A hidden profile:** others see the placeholder name and no bio. The
  person sees a note asking them to change their name or bio. Because
  `profiles` is readable column by column (old APKs read it directly), a
  hide has to replace the name and bio in the table and keep the
  originals aside, so "Show it again" can restore them.
  *My call:* saving a new name or bio clears the hide. The word filter
  still applies, and if the new text is bad, it can be reported again.

**Daily limits:** a trigger refuses the insert when the author already
has 20 recipes, 50 comments, 20 reports or 10 feedback messages created in
the last 24 hours (each report and feedback message is an email to Stefano,
so one account can't use up the email quota). It counts existing rows, so
it's not tracking. The app shows a friendly
message, the same way it handles `banned_word`. *My call* on the numbers.

**Word filter:** French and Spanish words are already in the list
(`20261208000009_word_filter_es_fr.sql`), so nothing to do here.

### Part 3: EU basics

- **Privacy page** (in the app, in four languages). It names **Stefano
  Scola** as responsible, with the cookbook Gmail as the contact, and says:
  - what is kept: email, name, bio, recipes, comments, follows, favorites,
    sign-in sessions. Voice and screenshots are processed and thrown away.
  - who helps, and why: Supabase (storage, EU region), Groq or DeepInfra
    (voice and imports, US), DeepL (translations, Germany), Google Gmail
    (sign-in codes), Resend (admin emails, US), GitHub (hosting the web app
    and the APK).
  - how long data is kept: until the person deletes their account.
  - the rights to see, correct, delete and download your data, by writing
    to the contact address.
  - that everything posted is visible to all members.
- **Rules page**: minimum age 16, no offensive or illegal content, that
  the moderator may hide posts and why, and how to report or contact.
- **Both pages** can be reached from the login screen (before sign-in) and
  from the About page. The sign-up line reads "By joining you accept the
  rules and the privacy page", with links.
- **Delete my account:** a button (in the profile editor or on the About
  page; the builder chooses where) with a clear confirmation. It calls a
  `security definer` RPC that deletes the caller's `auth.users` row. The
  existing `on delete cascade` foreign keys remove everything of theirs.
  Forks other people made keep living (`parent_recipe_id` is set to null).
  The app then signs out.
- **Fonts built in:** bundle the font files the app uses as assets and set
  `GoogleFonts.config.allowRuntimeFetching = false`, so no visitor's IP
  address goes to Google.
- **Data requests:** add a read-only SQL snippet
  (`supabase/snippets/export_member.sql`) that gathers one member's data
  by email, so Stefano can answer a request quickly.
- **No cookie banner:** the app only keeps the sign-in session. That stays
  true only while there is no tracking.

### Part 4: Opening up

- **The gate:** turn off the "Before User Created" hook in the dashboard
  (Authentication → Hooks). Keep the function and the invite list, because
  `handle_new_user` still reads names from it. Update the
  production-email-setup notes and the README: the hook is no longer the
  gate, and the email rate limit is the remaining protection.
- **No captcha** (see Non-goals). Invite-list welcome emails keep
  working as they do today.
- **Rate limits:** check production's `email_sent` per hour and keep it
  low (around 30). It's project-wide, so it's the ceiling on how many
  emails a bot can make Gmail send. The worst case is that a bot uses up an
  hour's emails and a real person waits for their code.
- **Names on opening day:** replace any display name still unchosen with
  the placeholder (see part 1).

### Steps for Stefano (dashboards and people, no code)

1. Set monthly spending caps at Groq or DeepInfra and at DeepL.
2. Check the hourly email limit in Supabase Auth → Rate Limits.
3. Before part 4, tell current members their recipes will become visible
   to everyone, so they can tidy up or delete things first.
4. Add a Vault secret `app_url` (the GitHub Pages address, for example
   `https://masetto96.github.io/cookbook`), and redeploy `translate-recipe`
   after the merge.
5. On opening day, turn off the "Before User Created" hook, after the
   names migration from part 4 has run.

## Left to the builder

- The exact SQL shape: reports table(s), `hidden_at` columns, how the views
  filter hidden rows, and the limit triggers.
- Where "Delete my account" sits, and how the name step fits the router
  (`router.dart` redirects).
- The look of the moderation page (notebook style, like the other pages).
- Splitting the work into commits and PRs, and whether parts 1–3 merge to
  `develop` before part 4.
- Tests: RLS tests for hidden rows, limits, account deletion and reports;
  widget tests for the name step, the report box and the hidden-post note.
