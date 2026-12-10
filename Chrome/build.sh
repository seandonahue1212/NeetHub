#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
target=build/LeetBoardPrivateSync
mkdir -p "$target"
cp Chrome/manifest.json Chrome/*.html Chrome/*.css Chrome/settings.js Chrome/visit.js Chrome/worker.js Chrome/github.mjs "$target/"
# Package the shared NeetCode scanner without the Safari or LeetCode entry points.
sed '/^\/\/ Run only on an explicit Share/,$d' Share/History.js > "$target/scanner.js"
cat Chrome/scan-entry.js >> "$target/scanner.js"
(cd build && /usr/bin/zip -q -FS -r LeetBoardPrivateSync.zip LeetBoardPrivateSync)
