#!/usr/bin/env bash
# Testy všech částí na hostu (simulovaný displej a bzučák).
set -euo pipefail
cd "$(dirname "$0")"
for app in arclock_core arclock_ui arclock_firmware; do
  echo "=== $app"
  (cd "$app" && mix deps.get >/dev/null && mix format --check-formatted && mix compile --warnings-as-errors && mix test)
done
