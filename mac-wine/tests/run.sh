#!/bin/bash
# Local, synthetic media only. Run from a macOS GUI session.
set -euo pipefail
src="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
cd "$tmp"
trap 'rm -rf "$tmp"' EXIT
bash "$src/tests/fixtures.sh"
for part in thumb player; do
  swiftc -module-cache-path "$tmp/cache" "$src/tests/$part/main.swift" "$src/Media.swift" \
     -import-objc-header "$src/Archive.h" -larchive -o "$tmp/$part"
  "./$part"
  test ! -e NEVER_WRITE.png
done
