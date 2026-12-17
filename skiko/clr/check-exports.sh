#!/usr/bin/env bash
# Checks that a built libskiko exports every symbol in symbols.txt (minus symbols-optional.txt for
# this OS), and writes <lib>.exports.txt next to it.
#   check-exports.sh <libskiko.so|dylib> <linux|macos>
set -euo pipefail
lib=$1; os=$2
here=$(cd "$(dirname "$0")" && pwd)
NM=${NM:-nm}
if [[ $os == macos ]]; then
  "$NM" -gU "$lib" | awk '$2 ~ /^[TDS]$/ {print substr($3,2)}'
else
  "$NM" -D --defined-only "$lib" | awk '$2 ~ /^[TDBRW]$/ {print $3}'
fi | LC_ALL=C sort -u > "$lib.exports.txt"
echo "$(wc -l < "$lib.exports.txt" | tr -d ' ') exported symbols"
optional=$(mktemp)
grep -E "^(all|$os)[[:space:]]" "$here/symbols-optional.txt" | awk '{print $2}' | LC_ALL=C sort -u > "$optional" || true
missing=$(LC_ALL=C comm -23 "$here/symbols.txt" "$lib.exports.txt" | LC_ALL=C comm -23 - "$optional" || true)
unexpected=$(grep -vE '^(org_jetbrains_skia_|org_jetbrains_skiko_|skiko_|BackendRenderTarget_)' "$lib.exports.txt" || true)
rc=0
if [[ -n "$missing" ]]; then
  echo "MISSING exports ($(echo "$missing" | wc -l | tr -d ' ')):"; echo "$missing"; rc=1
fi
if [[ -n "$unexpected" ]]; then
  echo "Unexpected exports (leaking symbols):"; echo "$unexpected" | head -50; rc=1
fi
[[ $rc == 0 ]] && echo "All $(wc -l < "$here/symbols.txt" | tr -d ' ') required symbols exported"
exit $rc
