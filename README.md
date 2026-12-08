# Cookbook

A community cookbook for friends and family, planned to open to the public later.
Flutter app (Android, iOS, web) on top of Supabase (Postgres, auth, storage).

## What's in the MVP

- Invite-only login with a 6-digit email code (no passwords)
- Profiles: name, photo, bio, the person's recipes
- Recipes with structured ingredients (quantity, unit, name, note), steps, optional
  section headings ("For the sauce"), cover photo, servings, times, tags, language
- Every recipe is visible to everyone in the cookbook as soon as it is saved
- "Recently added" list and search by title, description, ingredient or tag
- Serving scaler on the recipe page
- Favorites and personal collections
- Comments (authors can remove comments on their own recipes)
- Forks: "Make it my way" starts a new recipe from someone else's, linked to the original,
  with a "what I changed" note; the original lists its variations
- UI in Italian, English, Spanish and French; recipes can be written in it/en/es/de/fr/el
- New recipes by voice, or from a link, pasted text or screenshots (a blog, a recipe
  site, an Instagram caption): ingredients are kept, the method is rewritten, and the
  recipe shows "Adapted from …" with a link. Variations keep that credit for good.
- "Report" at the bottom of someone else's recipe; reports are read in the Supabase
  dashboard (table `recipe_reports`)

There's no follow system and no feed, on purpose.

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
3. **Authentication → Sign In / Providers**: keep Email enabled and turn off
   "Allow new users to sign up". Invited users can still log in.
4. **Authentication → Emails → Magic Link** template: the app logs in with a code, so the
   email must contain the code. Add something like:
   `Your code: {{ .Token }}`
5. **Authentication → Users → Invite user** for each person. When they open the app they
   type their email and get a code.

For more than a few invites a day, configure your own SMTP (Authentication → Emails);
the built-in sender is heavily rate-limited.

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
and Android needs `RECORD_AUDIO` (both already set). Screenshots for "From a link" need
`NSPhotoLibraryUsageDescription` on iOS (set).

Voice and link imports run in two Edge Functions, `voice-recipe` and `link-recipe`
(shared code in `supabase/functions/_shared/`). Deploy both and set one AI key as a
function secret, `DEEPINFRA_API_KEY` or `GROQ_API_KEY`:

```bash
supabase functions deploy voice-recipe
supabase functions deploy link-recipe
supabase secrets set DEEPINFRA_API_KEY=...
```

Nothing they receive (audio, pages, text, screenshots) is stored or logged. Recipes have no photos: each one
shows a drawn icon the author picks.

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
- **To release**, merge `develop` into `main`. If `supabase/functions/` changed, also run
  `supabase functions deploy voice-recipe`.

Never run `supabase db push` from `develop`: the CLI is linked to the production project,
so it would apply unreleased migrations there.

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

- Log in as `anna@example.com` or `marco@example.com`, password `cookbook`
  (created by `supabase/seed.sql`, along with a few recipes).
- `app/env.local.json` points the app at the local API; `app/env.json` stays the
  production one.
- Local Studio (table editor, SQL): http://localhost:54323. Emails the local auth sends
  land in http://localhost:54324 instead of a real inbox.
- Voice recipes: copy `supabase/functions/.env.example` to `supabase/functions/.env`, add
  a key, and run `supabase functions serve` in a second terminal.
- Run `supabase db reset` after adding a migration, or whenever you want clean data.
  `supabase stop` shuts everything down.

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

- Replaced or removed cover photos stay in storage (needs a cleanup job)
- Reports have no admin screen yet: read `recipe_reports` in the dashboard and delete
  a recipe there if needed
- Public launch: server-rendered recipe pages with schema.org `Recipe` markup for SEO,
  an `anon` read policy for recipes, signups back on
- Cooking mode with timers, shopping list, unit conversion
- Import recipes that are only in a video (reels, YouTube); share to the app from
  Instagram
