# Cookbook

A community cookbook for friends and family, planned to open to the public later.
Flutter app (Android, iOS, web) on top of Supabase (Postgres, auth, storage).

## What's in the MVP

- Login: an email with a one-tap link or a 6-digit code, then an optional password for
  next time (a code by email still works without one). Invite-only until opening day
- Profiles: name, a drawing (one of thirteen: a spoon, a lemon, a tomato...) in a chosen
  ink, bio, the person's recipes
- Recipes: ingredients one per line, steps, savoury or sweet, a drawn dish icon in a
  chosen ink, servings, utensils and an optional total time (preparation and cooking)
- Every recipe is visible to everyone in the cookbook as soon as it is saved
- "Recently added" list and search by title, description, ingredient or tag
- Serving scaler on the recipe page
- Favorites
- Comments (authors can remove comments on their own recipes)
- Forks: "Make it my way" starts a new recipe from someone else's, linked to the original,
  with a "what I changed" note; the original lists its variations
- UI in Italian, English, Spanish and French; recipes can be written in it/en/es/de/fr/el
- "+ New recipe" asks how: link, screenshots, text, PDF, voice, or writing it yourself.
  Each way ends in the editor, filled in; nothing is saved until Save.
- New recipes by voice, or from a link, pasted text or screenshots (a blog, a recipe
  site, an Instagram caption): ingredients are kept, the method is rewritten, and the
  recipe shows "Adapted from …" with a link. Variations keep that credit for good.
- New recipes from a PDF someone typed (a family recipe written in Word, say): one recipe
  per PDF, the writer's words kept, no source. Scanned PDFs have no text to read: send
  screenshots of them instead.
- "Report" at the bottom of someone else's recipe; reports are read in the Supabase
  dashboard (table `recipe_reports`)
- Tags, from one fixed list: on a recipe they say what kind of dish it is ("Vegetarian",
  "Quick"), ticked by its author; the Search tab filters by one. On a profile the same
  tags are worded as tastes ("Vegetables", "Quick dinners"), with a few for people
  only ("Big tables"). The database stores keys (`recipe_tag_keys()`,
  `taste_tag_keys()`); their names are in the app's translations.
- Following: one-way, no approval. The Friends tab shows the latest recipes of the
  people you follow. "Find people" suggests cooks you don't follow yet: those with the
  most recipes carrying your tastes first, then those who share them, then the most
  active; and lists everyone in the cookbook to follow. Whom you follow is private, and
  nobody can see who follows them. Search finds people by name or username as well as
  recipes.

## Layout

```
supabase/
  migrations/   schema, RLS policies, RPC functions, storage bucket
  tests/        RLS tests that run on a plain local Postgres
app/            Flutter app
  lib/data/     models + Repository (all Supabase calls)
  lib/ui/       screens
  lib/l10n/     app_en.arb, app_it.arb (translations)
```

Access control lives entirely in the database (Row Level Security). The app uses the
public anon key and never filters for permissions itself.

## 1. Supabase

1. Create a project at supabase.com (pick an EU region).
2. Apply the migrations, either with the CLI:
   ```bash
   npm i -g supabase            # or: brew install supabase/tap/supabase
   supabase init                # keeps the existing migrations folder
   supabase link --project-ref YOUR-PROJECT-REF
   supabase db push
   ```
   or by pasting the files from `supabase/migrations/` into the SQL editor, in order.
3. **Authentication → Emails → SMTP Settings**: Supabase Auth sends the sign-in codes,
   and its built-in sender only delivers to your own Supabase team (about 2 emails an
   hour), so friends would never get one. Use [Resend](https://resend.com)'s SMTP:
   host `smtp.resend.com`, port `465`, user `resend`, password a Resend API key, and a
   sender on a domain you verified in Resend.
4. **Authentication → Emails → Templates**: both emails carry a one-tap link and the
   6-digit `{{ .Token }}`. Paste `supabase/templates/welcome.html` into **Confirm sign up**
   (the welcome email, sent when an address is added to the invite list) and
   `supabase/templates/sign_in_code.html` into **Magic Link** (every code asked for after).
   Subjects are in the checklist below.
5. **Authentication → Hooks → Add hook → Before User Created**: Postgres, function
   `private.before_user_created`. While the cookbook is invite-only it refuses every
   address that isn't on the invite list. On opening day you turn it off (see the
   checklist below); the function and the invite list stay.
6. **Authentication → Sign In / Providers**: keep Email enabled and **"Confirm email" on**,
   then turn **on** "Allow new users to sign up". While invite-only, the hook does the
   gatekeeping, so do this last, after step 5. "Confirm email" matters: it's what stops a
   stranger from claiming an address with a password before its owner joins (see the
   migration).

**Inviting someone** is one line in the SQL editor (`name` is what the cookbook calls
them until they change it):

```sql
insert into private.allowed_emails (email, name) values ('maria@example.com', 'Zia Maria');
```

Adding the address also sends them a welcome email. Add people a few at a time: Auth's
email limits can drop some emails from a big batch, and anyone who didn't get one just
uses the login page (type the email, ask for a code by email; the first time, that makes
their account). After signing in, the app offers to set a password: with one, they sign
in with email and password and wait for no email; without one, or if they forget it,
they ask for a code as before. Deleting a row (or correcting its address) also removes the account made
for the old address, if that person never signed in; a corrected address gets the
welcome email. Someone who has signed in keeps their account:
to remove a member, delete them in Authentication → Users.

The welcome email needs two secrets, made once in the SQL editor (they are kept in Vault).
Without them nothing is sent, and adding an address still works:

```sql
select vault.create_secret('https://<project-ref>.supabase.co', 'project_url');
select vault.create_secret('<publishable or anon key>', 'anon_key');
```

Production dashboard checklist (the owner does this once; the local stack reads `supabase/config.jsonc`):

1. Authentication → Sign In / Providers → Email: Password Requirements → "Lowercase, uppercase letters and digits"; Email OTP Expiration → 86400.
2. Authentication → URL Configuration: Site URL `https://masetto96.github.io/cookbook`; add the same to Redirect URLs.
3. Authentication → Emails: paste `supabase/templates/welcome.html` into "Confirm sign up" (subject "Benvenut* nel Ricettario / Welcome to the Ricettario") and `supabase/templates/sign_in_code.html` into "Magic Link" (subject "Entra nel Ricettario / Log in to the Ricettario").
4. Vault: `project_url` and `anon_key`, as above.
5. Authentication → Rate Limits: the hourly email limit (`email_sent`) is project-wide, so it
   caps how many emails a bot can make Gmail send. Keep it low, around 30 an hour.
6. Vault: `app_url`, the GitHub Pages address, for the links in report emails:
   `select vault.create_secret('https://masetto96.github.io/cookbook', 'app_url');`
7. Monthly spending caps at Groq or DeepInfra and at DeepL (voice, import and translation are paid).
8. Afterwards, `supabase config diff` should show only the SMTP lines.

Opening day (anyone can sign up), in this order. The release with private names,
moderation and the privacy page goes out first, so members get the name prompt in the app;
the names migration comes on its own branch, `feature/opening-day`.

0. Before starting: checklist items 5 to 7 above are done (the hourly email limit, Vault
   `app_url`, the spending caps).
1. Tell current members first that their recipes will be visible to everyone, so they can tidy
   up or delete things.
2. Merge the `feature/opening-day` branch into `develop`, then `develop` into `main`.
   Migrations apply by themselves on merge to `main`, here `20261220000004_opening_day.sql`,
   which turns every name nobody chose into "Cook". If newer migrations reached `main` in the
   meantime, rename it first so it sorts after them, or production may not run it. Check it
   ran in production, in the SQL editor (it must give 0):
   `select count(*) from public.profiles where not name_chosen and display_name <> 'Cook';`
3. Redeploy the edge functions by hand (`translate-recipe` at least; functions are not
   deployed on merge).
4. Authentication → Hooks: turn off **Before User Created**, only after the names migration
   of step 2 has run in production. Keep "Allow new users to sign up" and "Confirm email"
   on. The hook is no longer the gate: the
   email rate limit is the protection that remains. Keep the function and the invite list,
   because `handle_new_user` still reads names from it.
5. After the release, delete one throwaway test account in production with the new "Delete my
   account" button, to confirm it works there.

## 2. Flutter app

Needs a recent Flutter (3.35 or newer).

```bash
cd app
# Generates android/, ios/ and web/ folders. Existing files are left alone.
flutter create --platforms=android,ios,web --org com.example --project-name cookbook .
cp env.example.json env.json      # fill in Project URL and anon key (Settings → API)
flutter pub get
flutter run -d chrome --dart-define-from-file=env.json
```

Change `--org com.example` to your own reverse domain before publishing anywhere.

For voice recipes, iOS needs `NSMicrophoneUsageDescription` in `ios/Runner/Info.plist`
and Android needs `RECORD_AUDIO` (both already set). Screenshots ("Add screenshots") need
`NSPhotoLibraryUsageDescription` on iOS (set).

Voice and link imports and recipe translation run in three Edge Functions,
`voice-recipe`, `link-recipe` and `translate-recipe` (shared code in
`supabase/functions/_shared/`). Deploy all three. The imports need one AI key as a
function secret, `DEEPINFRA_API_KEY` or `GROQ_API_KEY`:

```bash
supabase functions deploy voice-recipe
supabase functions deploy link-recipe
supabase functions deploy translate-recipe
supabase secrets set DEEPINFRA_API_KEY=...
```

Nothing the imports receive (audio, pages, text, screenshots, PDFs) is stored or logged. Recipes have no photos: each one
shows a drawn icon the author picks.

Translating a recipe into another language (`translate-recipe`) uses
[DeepL API Free](https://www.deepl.com/pro-api) (500,000 characters a month; when it runs
out, translation pauses until next month), never the AI key. Make a key there, then:

```bash
supabase secrets set DEEPL_API_KEY=...
```

Recipe texts (description, ingredients, steps, fork note) go to DeepL, whose free terms let
it keep them for a while to improve its translator. Translations are saved in
`recipe_translations` and reused until the recipe changes.

Feedback (About page) and recipe reports are emailed to you through
[Resend](https://resend.com) (free plan). Make an API key there, then add two secrets
in the Supabase SQL editor; they are kept in Vault, not in the repo:

```sql
select vault.create_secret('re_...', 'resend_api_key');
select vault.create_secret('you@example.com', 'notify_email');
```

Until you verify a domain in Resend, `notify_email` must be the address you signed up to
Resend with. After verifying one, set a sender too:
`select vault.create_secret('Cookbook <feedback@yourdomain>', 'notify_from');`.
Without these secrets nothing is sent, and either way everything is still stored and visible
in the dashboard. If an email doesn't arrive, look at `net._http_response` for Resend's reply.

The anon key in `env.json` is meant to be public; it only grants what the RLS policies
allow. Never put the `service_role` key in the app.

## Branches and deploys

- **`main` is production.** A push to `main` publishes the web app to GitHub Pages
  (`.github/workflows/pages.yml`) and the Supabase GitHub integration applies new
  migrations to the hosted project.
- **`develop` holds the latest changes.** Feature branches merge into `develop`; a push
  there only runs `flutter analyze` and `flutter test` (`.github/workflows/ci.yml`) and
  deploys nothing.
- **To release**, merge `develop` into `main`. Edge functions are not deployed by the
  integration: if `supabase/functions/` changed, deploy each changed function by hand
  (`supabase functions deploy link-recipe`, `supabase functions deploy voice-recipe`,
  `supabase functions deploy translate-recipe`; a
  change in `_shared/` means all three), right after the merge so the web app and the
  functions go out together.

Never run `supabase db push` from `develop`: the CLI is linked to the production project,
so it would apply unreleased migrations there.

## Android app (APK on GitHub Releases)

Android friends install the app from an APK, not the Play Store; iPhone friends use the
web app (Safari → Share → Add to Home Screen). The latest APK is always at
`https://github.com/Masetto96/cookbook/releases/latest/download/cookbook.apk`.

**A new APK is published by itself** on every push to `main` that changes `app/` (a push
that only touches docs or `supabase/` redeploys the web app but builds no APK):
`.github/workflows/android-release.yml` builds a signed APK and attaches it to a GitHub
Release. It refuses to publish an older build after a newer one, or to overwrite a release
made from another commit. Versions are numbered automatically, major.minor from
`app/pubspec.yaml` then the workflow's run number (`0.1.7`, `0.1.8`, …); bump the
pubspec version for a new major.minor. To build one by hand, run **Android release** on
`main` from the Actions tab. Installed APKs don't update themselves: people get a new
version when they download it again, which installs over the old one and keeps them
signed in.

**The signing key** is a PKCS12 keystore kept off the repo (alias `cookbook`, one password
for store and key). The workflow reads it from three repository secrets:
`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`. Every release
must be signed with this same key: with another one, phones refuse the update and people
must uninstall first (their recipes are safe, they live in Supabase). Keep a backup of the
keystore and its password in a password manager.

To build a signed APK locally, put an `android/key.properties` (gitignored) next to
`android/app/`:

```
storeFile=/absolute/path/to/release.p12
storePassword=...
keyAlias=cookbook
keyPassword=...
```

Without that file, release builds are signed with the debug key.

## Local staging

A full Supabase (database, auth, API, edge functions) running on your machine in Docker,
so `develop` can be tried without touching production data.

```bash
scripts/local.sh              # pull, start Docker + Supabase, rebuild the DB, run the app
scripts/local.sh --keep-data  # same, without wiping the local data
scripts/local.sh --no-pull    # same, without git pull
scripts/local.sh --debug      # debug mode with hot reload, for editing code (much slower)
```

By hand, that is:

```bash
supabase start          # first time downloads the Docker images; later starts take seconds
supabase db reset       # rebuilds the local DB from supabase/migrations + supabase/seed.sql
cd app && flutter run -d chrome --dart-define-from-file=env.local.json
```

The script uses Chrome, or Brave/Edge when Chrome isn't installed.

- Sign in as `anna@example.com` or `marco@example.com` (created by `supabase/seed.sql`,
  along with a few recipes): the code arrives in http://localhost:54324.
  `giulia@example.com` is invited but has no account yet, to try joining; any other
  address is refused.
- `app/env.local.json` points the app at the local API; `app/env.json` stays the
  production one.
- Local Studio (table editor, SQL): http://localhost:54323. Emails the local auth sends
  land in http://localhost:54324 instead of a real inbox.
- Voice recipes: copy `supabase/functions/.env.example` to `supabase/functions/.env`, add
  a key, and run `supabase functions serve` in a second terminal. With the same key,
  `scripts/voice_try.ts` sends a recording through the two steps (Whisper, then the chat
  model) and prints the transcript and the draft: use it to check a prompt or model change.
- Run `supabase db reset` after adding a migration, or whenever you want clean data.
  `supabase stop` shuts everything down.

## Logo and app icons

The knife, pencil and spoon are drawn in `scripts/make_icons.py`, and every logo and icon
file is made from it: the in-app logos (`app/assets/logo*.svg`), the iOS, Android and web
icons, and the favicon. To change them, edit the script and run:

```bash
scripts/make_icons.sh   # installs rsvg-convert and Pillow the first time
```

## Tests

```bash
cd app && flutter test                          # quantity parsing/scaling
./supabase/tests/run_local_tests.sh             # RLS tests (needs local Postgres + psql)
deno test --allow-read supabase/functions/      # Edge Function helpers (link checks, page reading)
```

The RLS tests use a small stub of Supabase's `auth` and `storage` schemas
(`supabase/tests/local_stub.sql`) and check, among other things, that nobody can edit
someone else's recipes, favorites and follows are private, the word filter works,
and anonymous users get nothing.

## Adding a language

Copy `app/lib/l10n/app_en.arb` to `app_es.arb` (or de, fr, el), change `@@locale`,
translate the values. Nothing else changes: the language menu on the profile page
picks it up.

## Known gaps / next steps

- The old "photos" storage bucket is closed but still exists: delete it in the dashboard
- Reports have no admin screen yet: read `recipe_reports` in the dashboard and delete
  a recipe there if needed
- Public launch: server-rendered recipe pages with schema.org `Recipe` markup for SEO,
  an `anon` read policy for recipes, signups back on
- Cooking mode with timers, shopping list, unit conversion
- Import recipes that are only in a video (reels, YouTube); share to the app from
  Instagram
