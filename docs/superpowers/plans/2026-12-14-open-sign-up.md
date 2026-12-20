# Opening the cookbook to everyone: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make the cookbook safe to open to anyone. Names never come from emails, strangers' posts can be reported and hidden in one tap, the EU basics are in place, and a last step flips the switch.

**Architecture:** Postgres is the authority. Every rule is a migration with RLS, triggers and RPCs, tested in `supabase/tests/rls_test.sql`. The Flutter app adds screens and maps errors to friendly text. Moderation goes through two token-checked RPCs that a signed-out page of the web app (`/moderate`) calls. There's no new Edge Function.

**Tech Stack:** Postgres 17 (Supabase free plan), Flutter (go_router, supabase_flutter, google_fonts), Deno for `translate-recipe`.

**Spec:** `docs/superpowers/specs/2026-12-14-open-sign-up-design.md`. Read it first. This plan argues from it.

## Global Constraints

- **Old APKs keep working.** Never rename or drop a column, view, RPC or table the app uses today. `recipe_reports` inserts, `profiles.username`, `recipe_cards.author_username` and the `search_people` / `list_people` return columns stay, with the same types. Only add.
- **No usage tracking.** No table or column records what people do. Counting existing rows (`created_at`) is fine.
- **The database is the authority.** Clients can't set moderation or bookkeeping columns (`hidden_at`, `hidden_reason`, `email_confirmed`; `name_chosen` only from false to true). A trigger enforces this whenever `current_user = 'authenticated'`.
- **Errors the app understands:** `raise exception using message = 'daily_limit', errcode = 'P0001', detail = '<recipes|comments|reports>'`, next to the existing `banned_word`.
- **Hide reasons:** exactly `offensive`, `spam`, `illegal`, `other`.
- **Placeholder name:** exactly `Cook`.
- **Daily limits** (rolling 24 hours, per author): 20 recipes, 50 comments, 20 reports.
- **Moderation tokens:** random, one per report, valid 30 days after the report.
- **New text** goes in all four `.arb` files (it, en, es, fr). It's gender-neutral: it `*`, es `-e`, fr `·`, French uses *tu*. Run `flutter gen-l10n` in `app/` after each `.arb` change (the generated files aren't in git). `test/l10n_test.dart` checks that every language has the same keys.
- **Privacy contact:** controller **Stefano Scola**, contact `ricettario.cookbook.app@gmail.com`.
- **New migrations** go in `supabase/migrations/`, named `20261220000001_…` upward (renumbered after merging develop), one per task that needs one.
- **RLS tests:** append new sections to `supabase/tests/rls_test.sql` just before `-- Anonymous ---`, and anonymous checks inside that section. Run them as in "Running the database tests" below.
- **App checks:** `cd app && flutter analyze && flutter test` must pass at the end of every task. Baseline: 563 tests passing.

### Running the database tests

```bash
docker run -d --rm --name cookbook-rls-pg -e POSTGRES_PASSWORD=pg -p 127.0.0.1:54399:5432 postgres:16
PGHOST=127.0.0.1 PGPORT=54399 PGUSER=postgres PGPASSWORD=pg ./supabase/tests/run_local_tests.sh
docker stop cookbook-rls-pg
```

Expected: the script exits 0, and the last output line is `ALL RLS TESTS PASSED`. If Docker isn't running, use the Homebrew `postgresql@17` throwaway cluster on port 54399 (`initdb` with `LC_ALL=C`, then `pg_ctl … start`), with the same env vars.

## Review Focus

1. **An old APK reports a recipe.** An insert into `recipe_reports` must still create a moderation report and send the email with links. *Test in Task 3.*
2. **A member edits their own row through the API** to clear `hidden_at`, set `hidden_reason`, set `email_confirmed`, or set `name_chosen` back to false. The change is silently ignored. *Tests in Tasks 1 and 3.*
3. **An email scanner opens the moderation link, or the token is junk, expired or already used.** Opening a link changes nothing. A bad token gives a clear "link no longer valid" error, never a 500 or a partial change. *Tests in Task 3 (SQL) and Task 6 (page).*
4. **A hidden recipe leaks through a side door:** its ingredients, steps, comments, saved translations, `comment_count` / `fork_count` / `recipe_count`, search, "cooks like me", the forks list, or `translate-recipe`. Others see none of it, and the author sees all of it. *Tests in Tasks 2 and 7.*
5. **Deleting an account that has forks by others, follows, reports and comments.** The delete succeeds, everything of theirs goes, and other people's forks survive with `parent_recipe_id` set to null. *Test in Task 10.*

---

## Part 1: Names

### Task 1: Random usernames, chosen names, confirmed accounts (database)

**Files:**
- Create: `supabase/migrations/20261220000001_private_names.sql`
- Test: `supabase/tests/rls_test.sql` (update the sections at lines 60–69, 150–170, 284–300 and 807–866, and add a new section)

**Interfaces:**
- Produces: `profiles.name_chosen boolean not null default false` and `profiles.email_confirmed boolean not null default false`. The app reads `name_chosen`. People RPCs filter on `email_confirmed`.
- Produces: `search_people(q)` and `list_people()` with the same signatures and columns as today. They match the display name only, and list confirmed accounts only. `suggest_cooks()` also lists confirmed accounts only.

- [ ] **Step 1: Update the existing tests to the new rules, and add new ones.**
  - In the user insert at line 60, add `email_confirmed_at` = `now()` for a, b and c, so the existing people tests still see them.
  - Replace the two username assertions (lines 66–69):
    ```sql
    select t.ok((select username ~ '^cook_[a-z0-9]{6}$' and display_name = 'Alice' and name_chosen
                   from public.profiles where id = '00000000-0000-0000-0000-00000000000a'),
                'random username; a sign-up name counts as chosen');
    select t.ok((select display_name = 'Cook' and not name_chosen and username not like '%alice%'
                   from public.profiles where id = '00000000-0000-0000-0000-00000000000c'),
                'no name given: placeholder, asked later, nothing from the email');
    ```
  - Rewrite the `search_people` assertions at lines 150–170 to match on display name. For example, `search_people('ALI')` finds Alice and not user c. A query matching only a username returns 0 rows.
  - The word-filter fallbacks (lines 284–300) and the invite-list names (807–866) now expect `Cook` where they expected an email prefix. A name from the invite list still gives `name_chosen = true`.
  - Add a section `-- Private names ---`:
    ```sql
    -- as superuser: an unconfirmed sign-up
    insert into auth.users (id, email, raw_user_meta_data) values
      ('00000000-0000-0000-0000-0000000000b1', 'gina@example.com', '{"display_name":"Gina"}');
    -- as alice (set role authenticated; t.login(alice)):
    select t.ok((select count(*) = 0 from public.list_people() where id = '00000000-0000-0000-0000-0000000000b1')
                and (select count(*) = 0 from public.search_people('gina')), 'unconfirmed: not listed or found');
    -- as superuser: confirming flips email_confirmed
    update auth.users set email_confirmed_at = now() where id = '00000000-0000-0000-0000-0000000000b1';
    select t.ok((select email_confirmed from public.profiles where id = '00000000-0000-0000-0000-0000000000b1'),
                'confirming shows them');
    -- as alice: she cannot unset name_chosen or email_confirmed on herself
    update public.profiles set name_chosen = false, email_confirmed = false where id = '00000000-0000-0000-0000-00000000000a';
    select t.ok((select name_chosen and email_confirmed from public.profiles where id = '00000000-0000-0000-0000-00000000000a'),
                'bookkeeping columns ignored');
    -- as user c: keeping 'Cook' on purpose, sent with name_chosen = true, counts as chosen
    update public.profiles set display_name = 'Cook', name_chosen = true where id = '00000000-0000-0000-0000-00000000000c';
    select t.ok((select name_chosen from public.profiles where id = '00000000-0000-0000-0000-00000000000c'),
                'keeping the placeholder on purpose');
    -- (and a separate user whose display_name changes without name_chosen sent ends up chosen: an old APK editing the name)
    ```
  - Add a test for the existing-member migration rule. In a `do` block, call `private.mark_unchosen_names()` (defined in Step 3) after inserting a confirmed user whose `display_name` is `Mario.Rossi` and whose email is `mario.rossi@example.com`. Assert `name_chosen = false`. A user named `Nonna Pina` with email `pina@example.com` stays `true`.

- [ ] **Step 2: Run the tests and see them fail.** Run the command in "Running the database tests". Expected: `FAIL: random username; a sign-up name counts as chosen`.

- [ ] **Step 3: Write the migration** `20261220000001_private_names.sql`:
  - Add the columns `name_chosen` and `email_confirmed`. Backfill `email_confirmed` from `auth.users.email_confirmed_at is not null`.
  - `private.random_username() returns text`: `'cook_'` followed by 6 characters from `[a-z0-9]`, retried until no profile has it. It must satisfy the existing check `^[a-z0-9_]{3,30}$`.
  - `public.handle_new_user()` (replace it). Username: `private.random_username()`. Display name: the trimmed sign-up `display_name` metadata, else the trimmed invite-list name, else `Cook`. Run each through `find_banned_word` as today, falling back to `Cook`. Set `name_chosen` to true only when the name came from metadata or the invite list. Set `email_confirmed = (new.email_confirmed_at is not null)`. Never read `split_part(new.email, …)` or `raw_user_meta_data ->> 'username'`.
  - `private.sync_email_confirmed()`: a trigger `after update of email_confirmed_at on auth.users` that copies `email_confirmed_at is not null` into the profile.
  - `public.profiles_guard()`: a `before update` trigger on `profiles`. When `current_user = 'authenticated'`:
    - `new.email_confirmed := old.email_confirmed`
    - `new.name_chosen := old.name_chosen or new.name_chosen or new.display_name is distinct from old.display_name`

    Leave the existing `profiles_before_write` alone, and name this trigger so it runs after it alphabetically.
  - `private.mark_unchosen_names()`: set `name_chosen = false` where `regexp_replace(lower(display_name), '[^a-z0-9]', '', 'g')` equals the same normalisation of `split_part(u.email, '@', 1)` or of the old `username`. Everyone else gets true. Call it once in this migration, *before* the usernames are replaced.
  - Then give every existing profile `username = private.random_username()`.
  - `search_people(q)`: the same signature and columns. Match `display_name` only, and add `and p.email_confirmed`. Do the same for `list_people()` and `suggest_cooks()`: copy the latest definitions (`20261208000006_no_drafts.sql` and `20261211000012_tags.sql`) and add the filter.
  - Grants and revokes as on the functions they replace. `private.*` gets `revoke all … from public, anon, authenticated`.

- [ ] **Step 4: Run the tests and see them pass.** Expected: `ALL RLS TESTS PASSED`.

- [ ] **Step 5: Commit.**
  ```bash
  git add supabase/migrations/20261220000001_private_names.sql supabase/tests/rls_test.sql
  git commit -m "Names: random usernames, chosen display names, hide unconfirmed accounts"
  ```

### Task 2: "What should we call you?" (app)

**Files:**
- Create: `app/lib/ui/name_screen.dart`
- Modify: `app/lib/data/models.dart` (`Profile`), `app/lib/data/repository.dart` (`updateMyProfile`), `app/lib/ui/recipe_list.dart:278-285`, `app/lib/router.dart`, `app/lib/app.dart:40-50`, `app/lib/l10n/app_*.arb`
- Test: `app/test/name_screen_test.dart`, `app/test/friends_search_test.dart`

**Interfaces:**
- Consumes: `profiles.name_chosen` (Task 1).
- Produces:
  - `Profile.nameChosen` (`bool`; `true` when the column is missing, for safety)
  - `Repository.updateMyProfile({…, bool? nameChosen})`
  - route `/name?next=<path>`
  - `Future<void> askForNameIfNeeded(GoRouter router)` in `name_screen.dart`

- [ ] **Step 1: Write the failing tests** in `name_screen_test.dart`. Use `FakeRepository` and the router helpers the other screen tests use.
  - `asks for a name when nameChosen is false`: with `myProfile` set to a profile with `nameChosen: false`, `askForNameIfNeeded` goes to `/name`.
  - `does not ask when nameChosen is true`: the location is unchanged.
  - `saving sends the trimmed name with nameChosen true`: typing `"  Pina "` and tapping save makes the fake record `updateMyProfile(displayName: 'Pina', nameChosen: true)`, and the screen goes to `next` (or `/`).
  - `empty name is refused`: the save button is disabled, or shows `l.nameRequired`.
  - `banned word is shown`: when the fake throws a `banned_word` PostgrestException, the text from `errorMessage` appears.

  In `friends_search_test.dart`, add `filter ignores usernames`: a person with `displayName: 'Pina'` and `username: 'cook_abc123'` is not found by `abc`.

- [ ] **Step 2: Run the tests and see them fail.** `cd app && flutter test test/name_screen_test.dart test/friends_search_test.dart`. Expected: compile errors (`nameChosen`, `askForNameIfNeeded` undefined).

- [ ] **Step 3: Implement.**
  - `Profile`: add `nameChosen`, read from `m['name_chosen'] as bool? ?? true`.
  - `updateMyProfile`: add `if (nameChosen != null) 'name_chosen': nameChosen`.
  - `recipe_list.dart`: filter on `foldForFilter(p.displayName)` only.
  - `NameScreen`: one `RuledField` (60 characters max) prefilled with the current name unless it's `Cook`, plus a save button. On success it calls `reloadMyProfile()`, then `offerPasswordIfNeeded(router, const SupabasePasswordAccount())` after navigating to `next`.
  - Route `/name` inside the shell, like `/password`.
  - `app.dart`: on sign-in, `await reloadMyProfile()`, then `askForNameIfNeeded(router)`. Only if no name is needed, call `offerPasswordIfNeeded`.
  - New strings:
    - `nameTitle`: en "What should we call you?"
    - `nameIntro`: en "Your name is shown next to your recipes and comments. You can change it later."
    - `nameRequired`: en "Write a name."

    Translate them into it, es and fr under the Global Constraints rules.

- [ ] **Step 4: Run the tests and see them pass.** `flutter analyze && flutter test`. Expected: all pass.

- [ ] **Step 5: Commit.** `git commit -m "Ask new members for their name; search people by name only"`

---

## Part 2: Moderation

### Task 3: Hidden posts, reports, moderation RPCs, daily limits (database)

**Files:**
- Create: `supabase/migrations/20261220000002_moderation.sql`
- Test: `supabase/tests/rls_test.sql` (new sections `-- Moderation ---` and `-- Daily limits ---`, and anonymous checks)

**Interfaces:**
- Consumes: `profiles_guard()` (Task 1). Extend it here.
- Produces, for Tasks 4–7:
  - Columns:
    - `recipes.hidden_at timestamptz`, `recipes.hidden_reason text`
    - `comments.hidden_at`, `comments.hidden_reason`
    - `profiles.hidden_reason text`
    - `recipe_cards.hidden_reason`, added as the view's **last** column
  - Table `public.reports`:
    - `id uuid pk`
    - `kind text check (kind in ('recipe','comment','profile'))`
    - `target_id uuid not null`
    - `reporter_id uuid default auth.uid() references profiles on delete cascade`
    - `reason text check (reason in ('offensive','spam','illegal','other'))`
    - `note text check (char_length(note) <= 500)`
    - `token uuid not null default gen_random_uuid()`
    - `created_at timestamptz default now()`
    - `resolved_at timestamptz`
    - `unique (kind, target_id, reporter_id)`
    - Grant only `insert (kind, target_id, reason, note)` to authenticated. There's no select policy.
  - `public.moderation_report(t uuid) returns table (kind text, excerpt text, author_name text, reason text, note text, hidden boolean, resolved boolean)`. It's `security definer`, executable by **anon and authenticated**, and read-only. It raises `message = 'bad_token'` for an unknown token, or one older than 30 days.
  - `public.moderate(t uuid, action text, hide_reason text default null) returns void`. It's `security definer`, executable by anon and authenticated. The actions:
    - `hide` sets `hidden_at = now()` and `hidden_reason = hide_reason`, which is required and must be one of the four reasons.
    - `keep` closes the report and changes nothing else.
    - `unhide` clears the hide.

    `hide` and `keep` set `resolved_at`. A bad token raises `bad_token`, and a bad action or reason raises `bad_request`.
  - Error `daily_limit`, with detail `recipes|comments|reports`.

- [ ] **Step 1: Write the failing tests.**
  - **Old app path:** as bob, `insert into public.recipe_reports (recipe_id, reason)` on alice's recipe. Assert 1 row in `public.reports` with `kind = 'recipe'` and `reason = 'other'`, the note copied from the old free text, and 1 new row in `net.sent` whose body text contains `/moderate?t=`.
  - **New path:** bob reports a comment and a profile with `reason = 'spam'`. Assert one email each. A duplicate report fails with a `unique_violation`.
  - **Reporting yourself:** reporting your own recipe, comment or profile fails.
  - **Scanner safety:** `moderation_report(token)` twice changes nothing (same `hidden_at`, `resolved_at`).
  - **Hide a recipe:** `moderate(token, 'hide', 'offensive')`. As bob: `select … from recipes`, `recipe_cards`, `recipe_ingredients`, `recipe_steps`, `comments`, `recipe_translations` for that recipe → 0 rows each. `search_recipes`, `following_recipes` and the `recipe_count` in `list_people` all exclude it. As alice: she still sees it, and `recipe_cards.hidden_reason = 'offensive'`.
  - **Undo:** `moderate(token, 'unhide')` → bob sees it again.
  - **Hide a profile:** others read `display_name = 'Cook'` and `bio is null`. `private.hidden_profiles` holds the originals. `unhide` restores them. The owner saving a new display name clears `hidden_reason` and deletes the `hidden_profiles` row.
  - **The guard:** as alice, `update recipes set hidden_at = null, hidden_reason = null` on her hidden recipe → still hidden. An insert with `hidden_at = now()` is stored as null. The same for comments and for `profiles.hidden_reason`.
  - **Bad tokens:** `t.fails` for a random uuid. A report with `created_at` set to 31 days ago gives `bad_token`. A bad action or reason gives `bad_request`.
  - **Anonymous:** can call `moderation_report` and `moderate` (the token is the key), and still can't select from `reports`.
  - **Daily limits:** as a fresh confirmed member, insert 20 recipes → ok. The 21st fails with `message = 'daily_limit'` and `detail = 'recipes'`. Use a helper `t.limited(stmt, detail, msg)` modelled on `t.banned`. Comments: 50 ok, the 51st limited. Reports: 20, then limited. Rows older than 24 hours (back-dated with `update … set created_at`, as superuser) don't count.

- [ ] **Step 2: Run the tests and see them fail.** Expected: `FAIL` at the first new assertion.

- [ ] **Step 3: Write the migration.**
  - Add the columns.
  - `private.keep_moderation_columns()`: a `before insert or update` trigger on `recipes` and `comments`. When `current_user = 'authenticated'`, it copies `old.hidden_at` and `old.hidden_reason`, or sets them to null on insert.
  - Extend `profiles_guard()`:
    - keep `hidden_reason` from the client;
    - when the owner changes `display_name` or `bio` while `old.hidden_reason is not null`, clear `hidden_reason` and delete `private.hidden_profiles` for that id.
  - Policies (drop and re-create):
    - `"recipes: members can read"` → `using (hidden_at is null or author_id = (select auth.uid()))`
    - `"comments: read if recipe visible"` → also `and (hidden_at is null or author_id = (select auth.uid()))`
    - `"recipe_translations: members can read"` → `using (exists (select 1 from public.recipes r where r.id = recipe_id))`

    Ingredients, steps and cooked_it already follow `recipes` through `exists`.
  - `recipe_cards`: `create or replace view` with the exact column list from `20261211000012_tags.sql` plus `r.hidden_reason` last.
  - `private.hidden_profiles (id uuid pk references profiles on delete cascade, display_name text, bio text)`, with no grants.
  - `public.reports`, plus a trigger `after insert on public.recipe_reports` that inserts the matching `reports` row (`kind = 'recipe'`, `reason = 'other'`, `note = new.reason`). Drop the old `recipe_report_email` trigger.
  - `private.report_email()`: `after insert on public.reports`. It sends through `private.email_admin`:
    - the excerpt: the recipe title plus 300 characters of the description, the comment body, or the profile's name and bio;
    - `member_line` for the reporter and the author;
    - the reason and note;
    - the two links `<app_url>/moderate?t=<token>&a=hide` and `…&a=keep`.

    `app_url` comes from `vault.decrypted_secrets` (name `app_url`). Without it, the email still goes out, with the token printed instead.
  - `public.moderation_report` and `public.moderate`, as in Interfaces. A token is valid when `created_at > now() - interval '30 days'`.
  - `private.daily_limit()`: one function, `before insert` on `recipes`, `comments` and `reports`. It counts the caller's rows with `created_at > now() - interval '24 hours'` (by `author_id`, `author_id`, `reporter_id`), compares against 20 / 50 / 20, and raises `daily_limit` with the table's detail.

- [ ] **Step 4: Run the tests and see them pass.** Expected: `ALL RLS TESTS PASSED`.

- [ ] **Step 5: Commit.** `git commit -m "Moderation: reports on everything, hide/unhide by token, daily limits"`

### Task 4: Report recipes, comments and profiles (app)

**Files:**
- Create: `app/lib/ui/widgets/report_dialog.dart` (moved from `_ReportDialog` in `recipe_detail_screen.dart:1021-1065`)
- Modify:
  - `app/lib/data/repository.dart` (`report`, `dailyLimitOf`)
  - `app/lib/ui/widgets/dialogs.dart` (`errorMessage`)
  - `app/lib/ui/recipe_detail_screen.dart` (the recipe report and a per-comment report)
  - `app/lib/ui/profile_screen.dart` (the report link on other people's profiles)
  - the `.arb` files
- Test: `app/test/report_test.dart`

**Interfaces:**
- Consumes: `public.reports` and `daily_limit` (Task 3).
- Produces:
  - `enum ReportKind { recipe, comment, profile }`
  - `Future<void> Repository.report(ReportKind kind, String targetId, {required String reason, String? note})`. It inserts into `reports` and ignores `23505`, as `reportRecipe` does.
  - `String? dailyLimitOf(Object error)`
  - `Future<({String reason, String? note})?> showReportDialog(BuildContext context)`

  Keep `reportRecipe` as a thin wrapper or delete it. Its only caller moves to `report`.

- [ ] **Step 1: Write the failing tests.**
  - `report dialog offers four reasons and returns the choice`: pick "Spam", type a note, send → `(reason: 'spam', note: '…')`.
  - `report dialog needs a reason`: the send button is disabled until one is picked.
  - `comment by someone else has a report button; my own does not`.
  - `profile of someone else has a report link; my own page does not`.
  - `reporting sends kind and target`: the fake repository records `report(ReportKind.comment, 'c1', reason: 'offensive', note: null)`.
  - `daily limit message`: `errorMessage(l, PostgrestException(message: 'daily_limit', details: 'comments'))` equals `l.dailyLimitComments`. Do the same for recipes and reports.

- [ ] **Step 2: Run the tests and see them fail.** `flutter test test/report_test.dart`. Expected: compile errors.

- [ ] **Step 3: Implement.** New strings:
  - `reportReasonOffensive` / `Spam` / `Illegal` / `Other`
  - `reportComment`, `reportProfile`
  - `dailyLimitRecipes`: en "That's a lot of recipes for one day. Try again tomorrow."
  - `dailyLimitComments` and `dailyLimitReports`, in the same tone

  Reuse `reportTitle`, `reportIntro`, `reportSend` and `reportThanks`. Change `reportReasonHint` to an optional-note hint.

- [ ] **Step 4: Run the tests and see them pass.** `flutter analyze && flutter test`.

- [ ] **Step 5: Commit.** `git commit -m "Report comments and profiles too, with a reason"`

### Task 5: Show authors what was hidden and why (app)

**Files:**
- Modify:
  - `app/lib/data/models.dart` (`RecipeCard.hiddenReason`, `Comment.hiddenReason`, `Profile.hiddenReason`)
  - `app/lib/data/repository.dart` (the comment select adds `hidden_reason`)
  - `app/lib/ui/recipe_detail_screen.dart`, `app/lib/ui/profile_screen.dart`
  - the `.arb` files
- Create: `app/lib/ui/widgets/hidden_note.dart`
- Test: `app/test/hidden_note_test.dart`

**Interfaces:**
- Consumes: `recipe_cards.hidden_reason`, `comments.hidden_reason`, `profiles.hidden_reason` (Task 3).
- Produces: `class HiddenNote extends StatelessWidget { const HiddenNote({required String reason, required HiddenWhat what}) }`, with `enum HiddenWhat { recipe, comment, profile }`.

- [ ] **Step 1: Write the failing tests.**
  - `my hidden recipe shows the note with the reason`: a recipe detail with `hiddenReason: 'spam'` and me as the author shows `l.hiddenBy(l.reportReasonSpam)` and `l.hiddenAppeal`.
  - `my hidden comment shows the note under it`.
  - `my hidden profile asks me to change name or bio` (`l.hiddenProfile`).
  - `unknown reason falls back to other`.

- [ ] **Step 2: Run the tests and see them fail.**

- [ ] **Step 3: Implement.** Strings:
  - `hiddenBy`: en "Hidden by the moderator: {reason}"
  - `hiddenAppeal`: en "Only you can see this. If you think it's a mistake, write to ricettario.cookbook.app@gmail.com."
  - `hiddenProfile`: en "Your name or bio was hidden. Change them and others will see your profile again."

  Each reason uses the `reportReason*` strings. Show the note above the recipe title, under the comment body, and at the top of my own profile.

- [ ] **Step 4: Run the tests and see them pass.** `flutter analyze && flutter test`.

- [ ] **Step 5: Commit.** `git commit -m "Tell authors when something of theirs is hidden, and why"`

### Task 6: The moderation page (app)

**Files:**
- Create: `app/lib/ui/moderate_screen.dart`
- Modify: `app/lib/router.dart` (the `/moderate` route *outside* the shell, allowed while signed out), `app/lib/data/repository.dart`, the `.arb` files
- Test: `app/test/moderate_screen_test.dart`, `app/test/shell_test.dart` (the redirect)

**Interfaces:**
- Consumes: `moderation_report(t)` and `moderate(t, action, hide_reason)` (Task 3).
- Produces:
  - `Future<ModerationReport> Repository.moderationReport(String token)`
  - `Future<void> Repository.moderate(String token, String action, {String? reason})`
  - `class ModerationReport { kind, excerpt, authorName, reason, note, hidden, resolved }`
  - `bool isBadToken(Object error)`, true for `PostgrestException.message == 'bad_token'`

- [ ] **Step 1: Write the failing tests.**
  - `opening the page only reads`: pumping `/moderate?t=x&a=hide` calls `moderationReport('x')` and **not** `moderate`.
  - `hide needs a tap and sends the picked reason`: the reason defaults to the report's reason (or `other`). Tapping "Hide it" calls `moderate('x', 'hide', reason: 'offensive')`, then shows `l.moderateDone`.
  - `keep`: from `a=keep`, the button "It's fine" calls `moderate('x', 'keep')`.
  - `already hidden offers show again`: `hidden: true` → the button "Show it again" calls `moderate('x', 'unhide')`.
  - `bad token`: when `moderationReport` throws `bad_token`, the page shows `l.moderateBadLink`, with no buttons.
  - In `shell_test.dart`: `signed out, /moderate is not redirected to /login`.

- [ ] **Step 2: Run the tests and see them fail.**

- [ ] **Step 3: Implement.** Use the notebook page look (`PageScroll`, `Lines`, `SectionHeading`). The router's `redirect` returns `null` for `/moderate` (and later for `/privacy` and `/rules`) whatever the sign-in state. Strings: `moderateTitle`, `moderateHide`, `moderateKeep`, `moderateUnhide`, `moderateDone`, `moderateBadLink` (en "This link no longer works. It may be older than 30 days."). Only Stefano sees this page, but it still gets all four languages, to satisfy `l10n_test`.

- [ ] **Step 4: Run the tests and see them pass.** `flutter analyze && flutter test`.

- [ ] **Step 5: Commit.** `git commit -m "Moderation page: hide, keep or show again from the report email"`

### Task 7: Don't translate hidden recipes (Edge Function)

**Files:**
- Modify: `supabase/functions/translate-recipe/index.ts` (`loadRecipe`), `supabase/functions/translate-recipe/handler.ts` only if needed
- Test: `supabase/functions/translate-recipe/handler_test.ts`

- [ ] **Step 1: Write the failing test.** `loadRecipe returning null gives not_found`. A hidden recipe must behave as missing, and if that test already exists, extend it with a comment. The real check is the query, so add to the `index.ts` header comment that hidden recipes are skipped.

- [ ] **Step 2: Implement.** In `dbDeps.loadRecipe`, add `.is("hidden_at", null)` to the `recipes` select.

- [ ] **Step 3: Run the Deno tests.** `cd supabase/functions && deno test translate-recipe/`. Expected: ok.

- [ ] **Step 4: Commit.** `git commit -m "translate-recipe: hidden recipes are not translated"`

---

## Part 3: EU basics

### Task 8: Fonts inside the app

**Files:**
- Create: `app/assets/google_fonts/Caveat-Bold.ttf`, `Nunito-Regular.ttf`, `Nunito-Bold.ttf`, `Nunito-ExtraBold.ttf`, `Nunito-Italic.ttf`, and `OFL.txt` (the licence, from the same source)
- Modify: `app/pubspec.yaml` (`assets: - assets/google_fonts/`), `app/lib/main.dart` (`GoogleFonts.config.allowRuntimeFetching = false;` before `runApp`)
- Test: `app/test/fonts_test.dart`

- [ ] **Step 1: Write the failing test.** `every font the theme asks for is bundled`: for each of the five file names, `rootBundle.load('assets/google_fonts/<name>')` succeeds.

- [ ] **Step 2: Run it and see it fail.**

- [ ] **Step 3: Add the files.** Download the exact files `google_fonts` would fetch. Their URLs are in the package source (search `~/.pub-cache/hosted/pub.dev/google_fonts-*/lib/src/google_fonts_parts/` for `Caveat` w700 and `Nunito` w400/w700/w800/italic). Save them under the names above, which are the names `google_fonts` looks for in assets. If the theme loads any other weight (see `theme.dart:311-320`), add it too.

- [ ] **Step 4: Check by hand that nothing is fetched.** Run `flutter run -d chrome`, filter the DevTools Network tab by `gstatic`, and confirm there are no requests. Then run `flutter analyze && flutter test`.

- [ ] **Step 5: Commit.** `git commit -m "Fonts ship inside the app: no visitor IP goes to Google"`

### Task 9: Privacy page, rules page, the sign-up line

**Files:**
- Create: `app/lib/ui/legal_screens.dart` (`PrivacyScreen`, `RulesScreen`)
- Modify:
  - `app/lib/router.dart` (`/privacy` and `/rules`, outside the shell and reachable signed out, like `/moderate`)
  - `app/lib/ui/login_screen.dart` (the line under the form)
  - `app/lib/ui/about_screen.dart` (two links in `BackCoverLinks`, or under it)
  - the `.arb` files
- Test: `app/test/legal_test.dart`

- [ ] **Step 1: Write the failing tests.**
  - `login shows the accept line with two working links`: tapping "rules" goes to `/rules`, and tapping "privacy" goes to `/privacy`, while signed out.
  - `about page links to both`.
  - `privacy page names the controller and contact`: it finds the text `Stefano Scola` and `ricettario.cookbook.app@gmail.com`.
  - `rules page says 16`: it finds `l.rulesAge`.

- [ ] **Step 2: Run them and see them fail.**

- [ ] **Step 3: Write the pages.** The text goes in `.arb` as a few keys per section, in plain words, in all four languages:
  - `privacyWho`: controller and contact
  - `privacyWhat`: email, name, bio, recipes, comments, follows, favorites, sign-in sessions. Voice and screenshots are processed and thrown away.
  - `privacyHelpers`: Supabase (storage, EU), Groq or DeepInfra (voice and imports, US), DeepL (translations, Germany), Google Gmail (sign-in codes), Resend (admin emails, US), GitHub (the web app and the APK)
  - `privacyVisible`: everything you post is visible to all members
  - `privacyKeep`: until you delete your account
  - `privacyRights`: see, correct, delete and download your data, by writing to the contact address; complaints to your data protection authority
  - `privacyNoTracking`: no analytics, no cookies beyond staying signed in
  - `rulesAge`, `rulesContent`, `rulesModeration`, `rulesReport`, `rulesContact`
  - `loginAccept`: en "By joining you accept the {rules} and the {privacy} page." Build it with two tappable spans: `loginAcceptRules`, `loginAcceptPrivacy`.

- [ ] **Step 4: Run the tests and see them pass.** `flutter analyze && flutter test`.

- [ ] **Step 5: Commit.** `git commit -m "Privacy and rules pages, linked from sign-in and About"`

### Task 10: Delete my account

**Files:**
- Create: `supabase/migrations/20261214000020_delete_account.sql`
- Modify: `app/lib/data/repository.dart`, `app/lib/ui/profile_screen.dart` (at the bottom of `_ProfileEditor`), the `.arb` files
- Test: `supabase/tests/rls_test.sql` (`-- Delete account ---`), `app/test/delete_account_test.dart`

**Interfaces:**
- Produces: `public.delete_my_account() returns void`. It's `security definer` and granted to authenticated only. It runs `delete from auth.users where id = auth.uid()`, and raises when `auth.uid()` is null. On the app side: `Future<void> Repository.deleteMyAccount()`.

- [ ] **Step 1: Write the failing tests.**
  - **SQL:**
    - Set up a member h with a recipe, a comment on alice's recipe, a follow, a report, feedback, and a translation. Alice forks h's recipe.
    - As h, call `delete_my_account()`.
    - Assert: no `auth.users`, `profiles`, `recipes`, `comments`, `follows`, `reports` or `feedback` rows for h. Alice's fork exists with `parent_recipe_id is null`.
    - Anonymous `delete_my_account()` fails.
  - **App:**
    - `delete asks twice in plain words`: tapping "Delete my account" shows a confirm dialog with `l.deleteAccountConfirm`. Cancelling calls nothing.
    - `confirming deletes then signs out`: the fake records `deleteMyAccount()`, and the router ends at `/login`.

- [ ] **Step 2: Run them and see them fail.**

- [ ] **Step 3: Implement.** Strings:
  - `deleteAccount`
  - `deleteAccountConfirm`: en "This deletes your account, your recipes, comments and everything else of yours, for good. Recipes others made from yours stay theirs."
  - `deleteAccountDone`

  After the RPC, call `Supabase.instance.client.auth.signOut()`. If it fails because the user is already gone, ignore that.

- [ ] **Step 4: Run all the tests and see them pass.** Database script and `flutter analyze && flutter test`.

- [ ] **Step 5: Commit.** `git commit -m "Members can delete their account"`

### Task 11: Answering data requests

**Files:**
- Create: `supabase/snippets/export_member.sql`

- [ ] **Step 1: Write the snippet.** It's read-only and takes `\set email 'someone@example.com'`, or a placeholder line at the top for the dashboard editor. It returns one JSON document with:
  - the profile;
  - the auth email and the `created_at`/`last_sign_in_at` dates;
  - recipes with their ingredients and steps;
  - comments, follows (both ways), favorites, collections, cooked_it, feedback, and reports made.

  Header comment: what it's for (GDPR access and portability requests), and that it's read-only.

- [ ] **Step 2: Check it.** Run it against the test database, after the RLS tests with the drop step skipped, or after a copy of the setup inserts. Confirm it returns one row of valid JSON for `alice@example.com`.

- [ ] **Step 3: Commit.** `git commit -m "Snippet to answer a member's data request"`

---

## Part 4: Opening up

### Task 12: Opening day

**Files:**
- Create: `supabase/migrations/20261214000021_opening_day.sql`
- Modify:
  - `README.md` (the dashboard checklist: turn off the "Before User Created" hook; the Vault `app_url`; spending caps; the email rate limit near 30/hour; redeploy `translate-recipe`)
  - `supabase/migrations/20261208000011_invite_list.sql`: no change. Instead, add a header comment to the new migration saying the invite list now only supplies names.
- Test: `supabase/tests/rls_test.sql` (`-- Opening day ---`)

- [ ] **Step 1: Write the failing test.** A confirmed profile with `name_chosen = false` and `display_name = 'pina'` has `display_name = 'Cook'` after `private.replace_unchosen_names()`. A profile with `name_chosen = true` is untouched.

- [ ] **Step 2: Run it and see it fail.**

- [ ] **Step 3: Write the migration.** `private.replace_unchosen_names()`: `update profiles set display_name = 'Cook' where not name_chosen and display_name <> 'Cook'`. Call it once. This migration ships with the release that opens the doors.

- [ ] **Step 4: Run the tests and see them pass.** Expected: `ALL RLS TESTS PASSED`.

- [ ] **Step 5: Update the README checklist and commit.** `git commit -m "Opening day: no email-like names left; checklist for the switch"`

- [ ] **Step 6: Tell Stefano the steps only he can do,** as listed in the spec under "Steps for Stefano". Also say the production-email-setup memory needs updating once the hook is off: it's no longer the gate.
