#!/usr/bin/env bash
# Cross-compiles JetBrains/skia (the m-version skiko pins in skiko/gradle.properties) for
# 32-bit ARM Linux (armv7-a, NEON, soft-float calling convention, glibc) with clang, GLES + EGL, no X11, no Vulkan,
# bundled freetype/harfbuzz/icu/libpng/libjpeg/libwebp/zlib, plus the modules skiko needs
# (skparagraph, skshaper, skunicode, svg, skottie, sksg, ...). Mirrors JetBrains/skia-pack's
# script/build.py for Linux so headers, defines and ICU symbol renaming match what skiko expects.
#
# Usage: build-skia.sh <work-dir> <sysroot> <dist-dir>
# Env:   SKIA_VERSION (default: from skiko/gradle.properties), CLANG (default: clang)
set -euo pipefail

WORK="$(realpath -m "${1:?work dir}")"
SYSROOT="$(realpath "${2:?sysroot}")"
DIST="$(realpath -m "${3:?dist dir}")"
HERE="$(cd "$(dirname "$0")" && pwd)"
SKIA_VERSION="${SKIA_VERSION:-$(sed -n 's/^dependencies.skia=//p' "$HERE/../../gradle.properties")}"
COMMIT="$(echo "$SKIA_VERSION" | sed -E 's/^m[0-9]+-([0-9a-f]+).*/\1/')"
CLANG="${CLANG:-clang}"
TRIPLE=armv7a-linux-gnueabi

echo "Skia $SKIA_VERSION (commit $COMMIT) -> $DIST"
mkdir -p "$WORK"
cd "$WORK"
if [ ! -d skia/.git ]; then
  git init -q skia
  git -C skia remote add origin https://github.com/JetBrains/skia.git
fi
# GitHub only serves fetches by ref or full SHA, not by the short SHA in SKIA_VERSION
# (fatal: couldn't find remote ref 5955d74787). JetBrains/skia tags each Skia as SKIA_VERSION.
git -C skia fetch -q --depth 1 origin "refs/tags/$SKIA_VERSION:refs/tags/$SKIA_VERSION" \
  || git -C skia fetch -q origin
git -C skia -c advice.detachedHead=false checkout -q "$COMMIT"
cd skia

for i in 1 2 3 4; do python3 tools/git-sync-deps && break || { echo "git-sync-deps failed, retry $i"; sleep $((i * 10)); }; done
python3 bin/fetch-ninja
NINJA="$(command -v ninja || echo third_party/ninja/ninja)"
[ -x "$NINJA" ] || NINJA=third_party/ninja/ninja

CROSS="\"--target=$TRIPLE\", \"--sysroot=$SYSROOT\", \"-march=armv7-a\", \"-mfpu=neon\", \"-mfloat-abi=softfp\", \"-mthumb\""
ARGS=(
  'is_official_build=true'
  'is_debug=false'
  'target_os="linux"'
  'target_cpu="arm"'
  "cc=\"$CLANG\""
  "cxx=\"${CLANG}++\""
  'ar="llvm-ar"'
  'skia_use_system_expat=false'
  'skia_use_system_libjpeg_turbo=false'
  'skia_use_system_libpng=false'
  'skia_use_system_libwebp=false'
  'skia_use_system_zlib=false'
  'skia_use_sfntly=false'
  'skia_use_system_freetype2=false'
  'skia_use_system_harfbuzz=false'
  'skia_pdf_subset_harfbuzz=true'
  'skia_use_system_icu=false'
  'skia_enable_skottie=true'
  'skia_enable_tools=false'
  'skia_use_gl=true'
  'skia_use_egl=true'
  'skia_gl_standard="gles"'
  'skia_use_vulkan=false'
  'skia_use_x11=false'
  'skia_use_dawn=false'
  'skia_use_fontconfig=true'
  "extra_cflags=[$CROSS, \"-USK_HIDE_PATH_EDIT_METHODS\"]"
  'extra_cflags_cc=["-fno-exceptions", "-fno-rtti", "-D_GLIBCXX_USE_CXX11_ABI=0", "-USK_HIDE_PATH_EDIT_METHODS"]'
  "extra_asmflags=[$CROSS]"
  "extra_ldflags=[\"--target=$TRIPLE\", \"--sysroot=$SYSROOT\", \"-fuse-ld=lld\"]"
)
OUT=out/Release-linux-armel
bin/gn gen "$OUT" --args="${ARGS[*]}"
# -k 50: report many compile errors in one CI run instead of only the first.
"$NINJA" -k 50 -C "$OUT" skia modules

# Package the layout skiko's build expects from skia-pack: <dist>/out/Release-linux-armel/*.a plus headers.
rm -rf "$DIST"
mkdir -p "$DIST/out/Release-linux-armel"
cp "$OUT"/*.a "$DIST/out/Release-linux-armel/"
[ -f "$OUT/icudtl.dat" ] && cp "$OUT/icudtl.dat" "$DIST/out/Release-linux-armel/"
{
  find include modules src third_party/icu -name '*.h'
  find third_party/externals/harfbuzz/src -maxdepth 1 -name '*.h'
  find third_party/externals/freetype/include -name '*.h'
  find third_party/externals/icu/source/common -name '*.h'
  find third_party/externals/libpng third_party/externals/zlib -maxdepth 1 -name '*.h'
} | sort -u | tar -cf - -T - | tar -xf - -C "$DIST"
echo "$SKIA_VERSION" > "$DIST/VERSION"
ls -la "$DIST/out/Release-linux-armel"
