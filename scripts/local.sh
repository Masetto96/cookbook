#!/usr/bin/env bash
# Run the app against a local Supabase (local staging).
#
#   scripts/local.sh              pull, rebuild the local database, run the app in Chrome
#   scripts/local.sh --keep-data  skip the database reset (keeps what you made locally)
#   scripts/local.sh --no-pull    skip git pull
#   scripts/local.sh --debug      debug mode: hot reload, but much slower in the browser
#
# Sign in as anna@example.com or marco@example.com: the code arrives in
# http://localhost:54324 (giulia@example.com is invited but has no account yet).
# Production is never touched: the app uses app/env.local.json.
set -euo pipefail

cd "$(dirname "$0")/.."

pull=1
reset=1
mode=--release
for arg in "$@"; do
  case "$arg" in
    --no-pull) pull=0 ;;
    --keep-data) reset=0 ;;
    --debug) mode=--debug ;;
    *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done

branch=$(git branch --show-current)
echo "▸ Branch: $branch"
if [ "$branch" != "develop" ]; then
  echo "  (not develop: testing this branch as it is)"
fi

if [ "$pull" = 1 ] && git rev-parse --abbrev-ref '@{upstream}' >/dev/null 2>&1; then
  echo "▸ Pulling latest changes"
  git pull --ff-only
fi

if ! docker info >/dev/null 2>&1; then
  echo "▸ Starting Docker"
  open -a Docker
  until docker info >/dev/null 2>&1; do sleep 2; done
fi

# `supabase link` saves the hosted project's service versions here. The hosted
# PostgREST version has no downloadable image, so a local start would hang on it.
rm -f supabase/.temp/rest-version

if ! supabase status >/dev/null 2>&1; then
  echo "▸ Starting local Supabase"
  supabase start
fi

if [ "$reset" = 1 ]; then
  echo "▸ Rebuilding the local database (migrations + seed.sql)"
  supabase db reset --yes
fi

echo "▸ Running the app (Studio: http://localhost:54323, emails: http://localhost:54324)"
cd app
flutter pub get >/dev/null

# Flutter's web runner drives Chrome or any Chromium browser (Brave, Edge).
if [ -z "${CHROME_EXECUTABLE:-}" ] && [ ! -d "/Applications/Google Chrome.app" ]; then
  for app in "Brave Browser" "Microsoft Edge" "Chromium"; do
    if [ -x "/Applications/$app.app/Contents/MacOS/$app" ]; then
      export CHROME_EXECUTABLE="/Applications/$app.app/Contents/MacOS/$app"
      break
    fi
  done
fi

if [ -n "${CHROME_EXECUTABLE:-}" ] || [ -d "/Applications/Google Chrome.app" ]; then
  exec flutter run "$mode" -d chrome --web-port 8080 --dart-define-from-file=env.local.json
else
  echo "  No Chromium browser found: open http://localhost:8080 in any browser"
  exec flutter run "$mode" -d web-server --web-port 8080 --dart-define-from-file=env.local.json
fi
