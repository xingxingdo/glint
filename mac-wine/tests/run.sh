#!/bin/bash
# Local, synthetic media only. Run from a macOS GUI session.
set -euo pipefail
src="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
cd "$tmp"
trap 'rm -rf "$tmp"' EXIT
python3 "$src/tests/shortcuts.py"
cp "$src"/{Glint-Keys.json,main.swift,checks.py} .
python3 checks.py
swiftc -module-cache-path "$tmp/cache" checks.swift -o checks
./checks
bash "$src/tests/fixtures.sh"
for part in thumb player panel; do
  swiftc -D GLINT_BACKGROUND_CHECK -module-cache-path "$tmp/cache" "$src/tests/$part/main.swift" "$src/Media.swift" "$src/MacOperations.swift" "$src/MacDrag.swift" \
     -import-objc-header "$src/Archive.h" -larchive -o "$tmp/$part"
  "./$part"
  test ! -e NEVER_WRITE.png
done
swiftc -module-cache-path "$tmp/cache" "$src/tests/operations/main.swift" "$src/MacOperations.swift" "$src/MacDrag.swift" -o "$tmp/operations"
./operations
