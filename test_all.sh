#!/usr/bin/env bash
# Testy všech částí na hostu (simulovaný displej a bzučák).
set -euo pipefail
cd "$(dirname "$0")"

# Tag vydání (vX.Y.Z) na aktuálním commitu musí souhlasit se souborem VERSION.
version=$(cat VERSION)
for tag in $(git tag --points-at HEAD 'v[0-9]*' 2>/dev/null); do
  if [ "$tag" != "v$version" ]; then
    echo "CHYBA: tag $tag neodpovídá souboru VERSION ($version)" >&2
    exit 1
  fi
done
echo "=== verze $version"
for app in arclock_core arclock_ui arclock_firmware; do
  echo "=== $app"
  (cd "$app" && mix deps.get >/dev/null && mix format --check-formatted && mix compile --warnings-as-errors && mix test)
done
