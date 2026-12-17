#!/usr/bin/env bash
# Builds a Debian bullseye armhf sysroot (glibc 2.31, GCC 10 libstdc++) for cross-compiling
# libskiko.so for Samsung Tizen TVs (32-bit ARM, glibc, EGL + GLES on Wayland).
#
# Tizen 9.0 ships a newer glibc than 2.31, so binaries linked against this sysroot only use
# symbol versions the TV has. libstdc++/libgcc are linked statically into libskiko.so, so the
# TV's C++ runtime version does not matter. GL comes from the TV at run time (libEGL.so.1,
# libGLESv2.so.2); we only link against the GLVND stubs' sonames here.
#
# Usage: make-sysroot.sh <output-dir>   (needs root for debootstrap; runs on Ubuntu x64)
set -euo pipefail

SYSROOT="${1:?usage: make-sysroot.sh <output-dir>}"
SUITE="${SUITE:-bullseye}"
MIRROR="${MIRROR:-http://deb.debian.org/debian}"
PACKAGES="libc6-dev,linux-libc-dev,libstdc++-10-dev,libgcc-10-dev,libegl-dev,libgles-dev,libegl1,libgles2,libglvnd0,libfontconfig-dev,libfontconfig1,libfreetype6,libexpat1,zlib1g,libpng16-16,libuuid1,libbrotli1"

mkdir -p "$SYSROOT"
# --foreign: only download + unpack, never execute armhf binaries.
debootstrap --foreign --arch=armhf --variant=minbase --include="$PACKAGES" "$SUITE" "$SYSROOT" "$MIRROR"

# The first stage only unpacks the base set; unpack every downloaded .deb so --include'd
# development packages land in the tree as well.
for deb in "$SYSROOT"/var/cache/apt/archives/*.deb; do
  dpkg-deb -x "$deb" "$SYSROOT"
done

# Absolute symlinks (e.g. usr/lib/arm-linux-gnueabihf/libm.so -> /lib/...) must point inside the sysroot.
find "$SYSROOT" -type l | while read -r link; do
  target="$(readlink "$link")"
  case "$target" in
    /*) ln -sfn "$(realpath -m --relative-to="$(dirname "$link")" "$SYSROOT$target")" "$link" ;;
  esac
done

# Keep the sysroot small: drop what a compiler never reads.
rm -rf "$SYSROOT"/var/cache/apt/archives/*.deb "$SYSROOT"/usr/share/doc "$SYSROOT"/usr/share/man \
       "$SYSROOT"/usr/share/locale "$SYSROOT"/usr/share/info

echo "glibc in sysroot:"
ls "$SYSROOT"/lib/arm-linux-gnueabihf/libc-*.so "$SYSROOT"/lib/arm-linux-gnueabihf/libc.so.6 2>/dev/null || true
