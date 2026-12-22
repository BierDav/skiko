#!/usr/bin/env bash
# Runs smoke.c against libskiko.so under qemu-arm, then compares the PNG with the raw pixels using an
# independent decoder (Pillow).
#   run-smoke.sh <libskiko.so> <build-sysroot> <runtime-root> <out-dir>
# <runtime-root> supplies ld-linux.so.3, glibc, fontconfig and EGL/GLES: the build sysroot itself, or a
# Tizen userland from tizen-runtime.sh.
set -euo pipefail
lib=$(realpath "$1"); sysroot=$(realpath "$2"); root=$(realpath "$3"); out=$(realpath -m "$4")
here=$(cd "$(dirname "$0")" && pwd)
fonts=$(realpath "$here/../../src/commonTest/resources/fonts/JetBrainsMono_2_304")
QEMU=${QEMU:-qemu-arm}
mkdir -p "$out"
"${CLANG:-clang}" --target=armv7a-linux-gnueabi --sysroot="$sysroot" -march=armv7-a -mfpu=neon -mfloat-abi=softfp \
  -fuse-ld=lld -Wl,--dynamic-linker=/lib/ld-linux.so.3 -O1 -Wall -o "$out/smoke" "$here/smoke.c" -ldl -lm
# Only the test font, so the result does not depend on the machine's fonts.
printf '<?xml version="1.0"?><!DOCTYPE fontconfig SYSTEM "fonts.dtd"><fontconfig><dir>%s</dir><cachedir>%s</cachedir></fontconfig>\n' \
  "$fonts" "$out/fc-cache" > "$out/fonts.conf"
"$QEMU" -cpu cortex-a15 -L "$root" \
  -E LD_LIBRARY_PATH=/lib:/usr/lib:/lib/arm-linux-gnueabi:/usr/lib/arm-linux-gnueabi \
  -E FONTCONFIG_FILE="$out/fonts.conf" \
  "$out/smoke" "$lib" "$fonts/JetBrainsMono-Regular.ttf" "$out/smoke-out"
python3 -I - "$out/smoke-out" <<'PY'
import sys
from PIL import Image
image = Image.open(sys.argv[1] + ".png")
raw = open(sys.argv[1] + ".rgba", "rb").read()
assert image.size == (160, 96), image.size
assert image.convert("RGBA").tobytes() == raw, "PNG pixels differ from the bitmap"
print("ok   Pillow decodes the PNG to the same", len(raw) // 4, "pixels")
PY
