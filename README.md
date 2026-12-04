# Cookbook

A community cookbook for friends and family, planned to open to the public later.
Flutter app (Android, iOS, web) on top of Supabase (Postgres, auth, storage).

## What's in the MVP

- Invite-only login with a 6-digit email code (no passwords)
- Profiles: name, photo, bio, the person's recipes
- Recipes with structured ingredients (quantity, unit, name, note), steps, optional
  section headings ("For the sauce"), cover photo, servings, times, tags, language
- Draft (only you see it) or published (everyone in the cookbook sees it)
- "Recently added" list and search by title, description, ingredient or tag
- Serving scaler on the recipe page
- Favorites and personal collections
- Comments (authors can remove comments on their own recipes) and "I made this"
- Forks: "Make my version" copies a recipe into your own draft, linked to the original,
  with a "what I changed" note; the original lists its published variations
- UI in Italian and English; recipes can be written in it/en/es/de/fr/el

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
   or by pasting the two files from `supabase/migrations/` into the SQL editor, in order.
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

For iOS, add photo access text to `ios/Runner/Info.plist` (required by image_picker):

```xml
<key>NSPhotoLibraryUsageDescription</key>
<string>To add photos to your recipes.</string>
<key>NSCameraUsageDescription</key>
<string>To take photos of your dishes.</string>
```

The anon key in `env.json` is meant to be public; it only grants what the RLS policies
allow. Never put the `service_role` key in the app.

## Tests

```bash
cd app && flutter test                          # quantity parsing/scaling
./supabase/tests/run_local_tests.sh             # RLS tests (needs local Postgres + psql)
```

The RLS tests use a small stub of Supabase's `auth` and `storage` schemas
(`supabase/tests/local_stub.sql`) and check, among other things, that drafts stay private,
nobody can edit or fork what they can't see, favorites/collections are private,
uploads only go into your own folder, and anonymous users get nothing.

## Adding a language

Copy `app/lib/l10n/app_en.arb` to `app_es.arb` (or de, fr, el), change `@@locale`,
translate the values. Nothing else changes: the language menu on the profile page
picks it up.

## Known gaps / next steps

- Replaced or removed cover photos stay in storage (needs a cleanup job)
- No moderation/reporting yet: fine while invite-only, needed before going public
- Public launch: server-rendered recipe pages with schema.org `Recipe` markup for SEO,
  an `anon` read policy for published recipes, signups back on
- Cooking mode with timers, shopping list, unit conversion, import from URL
