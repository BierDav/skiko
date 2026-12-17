#!/usr/bin/env bash
# Regenerates clr/symbols.txt: every C symbol the Kotlin/Native side of skiko binds with
# @ExternalSymbolName (core commonMain/nativeMain/nativeJsMain, skiko-ganesh and skiko-skottie
# commonMain). libskiko must export all of them, except those in symbols-optional.txt.
set -euo pipefail
cd "$(dirname "$0")/.."
dirs=(src/commonMain src/nativeMain src/nativeJsMain skiko-ganesh/src/commonMain skiko-skottie/src/commonMain)
grep -rhoE '@ExternalSymbolName\("[^"]+"\)' --include='*.kt' "${dirs[@]}" \
  | sed -E 's/^@ExternalSymbolName\("(.*)"\)$/\1/' | LC_ALL=C sort -u > clr/symbols.txt
wc -l < clr/symbols.txt
