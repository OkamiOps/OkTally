#!/bin/bash
# Draws the README images again, from demo data: docs/assets/*.webp in English, docs/assets/pt/*.webp
# in Portuguese. Run it after changing a screen. Needs cwebp (brew install webp).
set -euo pipefail
cd "$(dirname "$0")/.."

command -v cwebp >/dev/null || { echo "error: cwebp not found (brew install webp)" >&2; exit 1; }
SHOTS=$(mktemp -d)
trap 'rm -rf "$SHOTS"' EXIT

swift build --build-tests
for language in en pt; do
    OKT_README="$SHOTS/$language" OKT_LANG=$language xcrun xctest -XCTest OkTallyTests.ReadmeShots .build/debug/OkTallyTests.xctest
    target=docs/assets
    [ "$language" = en ] || target="docs/assets/$language"
    mkdir -p "$target"
    for shot in "$SHOTS/$language"/*.png; do
        # Twice the width GitHub shows them at.
        cwebp -quiet -preset text -q 88 -m 6 -resize 1800 0 "$shot" -o "$target/$(basename "$shot" .png).webp"
    done
done
ls -l docs/assets/*.webp docs/assets/*/*.webp
