#!/usr/bin/env bash
# Redraw the logo and every app icon (iOS, Android, web, favicon) from
# scripts/make_icons.py, where the drawing lives.
#
#   scripts/make_icons.sh
#
# Installs what it needs the first time: rsvg-convert (Homebrew) and Pillow
# (in a virtualenv outside the repo).
set -euo pipefail

cd "$(dirname "$0")/.."

if ! command -v rsvg-convert >/dev/null; then
  echo "▸ Installing rsvg-convert"
  brew install librsvg
fi

venv="${XDG_CACHE_HOME:-$HOME/.cache}/cookbook-icons-venv"
if [ ! -x "$venv/bin/python" ]; then
  echo "▸ Setting up Pillow in $venv"
  python3 -m venv "$venv"
  "$venv/bin/pip" install --quiet pillow
fi

"$venv/bin/python" scripts/make_icons.py
echo "▸ Done: check git diff, then flutter test"
