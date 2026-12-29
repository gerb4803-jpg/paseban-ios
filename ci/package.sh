#!/bin/bash
# Run on macOS after archiving. The output directory must be new.
set -euo pipefail
archive="${1:?Expected a path to Paseban.xcarchive}"
output="${2:?Expected a new package directory}"
app="$archive/Products/Applications/Paseban.app"
binary="$app/Paseban"
test -x "$binary"
xcrun lipo -verify_arch arm64 "$binary"
if codesign -d "$app" 2>/dev/null; then
  echo "Refusing to package a signed application." >&2
  exit 1
fi
mkdir "$output"
mkdir "$output/Payload"
ditto --norsrc --noextattr "$app" "$output/Payload/Paseban.app"
version=$(python3 ci/validate.py "$output/Payload/Paseban.app")
asset="Paseban-$version.ipa"
(
  cd "$output"
  /usr/bin/zip -q -r -y "$asset" Payload
  /usr/bin/unzip -tq "$asset"
)
python3 ci/validate.py "$output/$asset"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  printf 'version=%s\n' "$version" >> "$GITHUB_OUTPUT"
fi
