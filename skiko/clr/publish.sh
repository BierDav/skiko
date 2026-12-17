#!/usr/bin/env bash
# Uploads built libraries to the rolling prerelease ci-<branch with / replaced by ->.
#   publish.sh <dir with libskiko-<rid>/ subdirs, as downloaded by actions/download-artifact>
# Per RID it uploads libskiko-<rid>.<ext>, libskiko-<rid>.exports.txt and
# skiko-native-<rid>.zip (runtimes/<rid>/native/libskiko.<ext>). Needs GH_TOKEN; jobs may run concurrently.
set -euo pipefail
src=$1
here=$(cd "$(dirname "$0")" && pwd)
tag="ci-${GITHUB_REF_NAME//\//-}"
assets=$(mktemp -d)
for d in "$src"/libskiko-*; do
  rid=${d##*/libskiko-}
  pkg=$(mktemp -d); mkdir -p "$pkg/runtimes/$rid/native"
  for f in "$d"/libskiko.*; do
    case "$f" in
      *.exports.txt) cp "$f" "$assets/libskiko-$rid.exports.txt" ;;
      *) cp "$f" "$assets/libskiko-$rid.${f##*.}"; cp "$f" "$pkg/runtimes/$rid/native/" ;;
    esac
  done
  (cd "$pkg" && zip -qr "$assets/skiko-native-$rid.zip" runtimes)
done
cp "$here/symbols.txt" "$assets/skiko-symbols.txt"
ls -la "$assets"
notes="skiko native libraries for .NET from ${GITHUB_REF_NAME}@${GITHUB_SHA} (run ${GITHUB_RUN_NUMBER}: ${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}). See skiko/clr/README.md."
if ! gh release view "$tag" >/dev/null 2>&1; then
  gh release create "$tag" --prerelease --title "$tag" --notes "$notes" --target "$GITHUB_SHA" || true
fi
gh release edit "$tag" --prerelease --notes "$notes" || true
gh release upload "$tag" "$assets"/* --clobber
