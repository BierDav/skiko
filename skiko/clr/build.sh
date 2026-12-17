#!/usr/bin/env bash
# Builds libskiko.{so,dylib} for one target and checks its exports.
#
#   skiko/clr/build.sh <os> <arch>        os: linux|macos   arch: x64|arm64|arm
#
# Environment (all optional):
#   SKIA_TAG     JetBrains/skia release tag (default: dependencies.skia in skiko/gradle.properties)
#   SKIA_TARGET  "<os>-<arch>" part of the Skia zip name, if it differs (e.g. a custom arm32 build)
#   SKIA_URL     full URL of the Skia zip (overrides SKIA_TAG/SKIA_TARGET)
#   SKIA_DIR     an already unzipped Skia; skips the download
#   OUT_DIR      where the library is copied (default: skiko/clr/out/<os>-<arch>)
#   CMAKE_ARGS   extra cmake arguments, e.g. -DCMAKE_TOOLCHAIN_FILE=... for cross builds
set -euo pipefail
os=${1:?os}; arch=${2:?arch}
here=$(cd "$(dirname "$0")" && pwd)
skiko=$(cd "$here/.." && pwd)
tag=${SKIA_TAG:-$(sed -n 's/^dependencies.skia=//p' "$skiko/gradle.properties")}
work=${WORK_DIR:-$here/.work/$os-$arch}
out=${OUT_DIR:-$here/out/$os-$arch}
mkdir -p "$work" "$out"

if [[ -z "${SKIA_DIR:-}" ]]; then
  target=${SKIA_TARGET:-$os-$arch}
  tos=${target%-*}; tarch=${target##*-}
  name="Skia-$tag-$tos-Release-$tarch"
  url=${SKIA_URL:-https://github.com/JetBrains/skia/releases/download/$tag/$name.zip}
  SKIA_DIR="$work/skia"
  if [[ ! -d "$SKIA_DIR/include" ]]; then
    echo "Downloading $url"
    curl -fsSL --retry 3 -o "$work/skia.zip" "$url"
    rm -rf "$SKIA_DIR"; mkdir -p "$SKIA_DIR"
    unzip -q "$work/skia.zip" -d "$SKIA_DIR"
    rm "$work/skia.zip"
  fi
fi

gen=()
command -v ninja >/dev/null && gen=(-G Ninja)
# shellcheck disable=SC2086
cmake -S "$here" -B "$work/build" "${gen[@]}" -DCMAKE_BUILD_TYPE=Release \
  -DSKIA_DIR="$SKIA_DIR" -DSKIKO_OS="$os" -DSKIKO_ARCH="$arch" ${CMAKE_ARGS:-}
cmake --build "$work/build" --parallel

ext=so; [[ $os == macos ]] && ext=dylib
cp "$work/build/libskiko.$ext" "$out/libskiko.$ext"
"$here/check-exports.sh" "$out/libskiko.$ext" "$os"
echo "Built $out/libskiko.$ext"
