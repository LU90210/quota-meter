#!/bin/sh
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
APP="$ROOT/dist/QuotaMeter.app"

if [ ! -d "$APP" ]; then
  "$ROOT/scripts/build-app.sh" >/dev/null
fi

open "$APP"
