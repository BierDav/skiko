#!/usr/bin/env bash
# Builds a Debian bullseye armel sysroot (glibc 2.31, GCC 10 libstdc++) for cross-compiling
# libskiko.so for Samsung Tizen TVs (32-bit ARM, soft-float calling convention, glibc, EGL + GLES).
#
# Tizen 9.0's armv7l userland is armel (ld-linux.so.3), not armhf, and has glibc 2.30. bullseye is
# one glibc release newer, but it is the oldest Debian whose libstdc++ has the C++20 headers Skia
# needs. glibc 2.31 adds almost no symbols; check-abi.sh fails the build if one is used.
# libstdc++/libgcc are linked statically into libskiko.so, so the TV's C++ runtime does not matter.
# GL comes from the TV at run time (libEGL.so.1, libGLESv2.so.2); we only link the GLVND stubs here.
#
# bullseye armel moved from deb.debian.org to archive.debian.org.
#
# Usage: make-sysroot.sh <output-dir>   (needs root for debootstrap; runs on Ubuntu x64)
set -euo pipefail

SYSROOT="${1:?usage: make-sysroot.sh <output-dir>}"
SUITE="${SUITE:-bullseye}"
MIRROR="${MIRROR:-https://archive.debian.org/debian}"
PACKAGES="libc6-dev,linux-libc-dev,libstdc++-10-dev,libgcc-10-dev,libegl-dev,libgles-dev,libegl1,libgles2,libglvnd0,libfontconfig-dev,libfontconfig1,libfreetype6,libexpat1,zlib1g,libpng16-16,libuuid1,libbrotli1"

mkdir -p "$SYSROOT"
# --foreign: only download + unpack, never execute ARM binaries.
# debootstrap may bind-mount the host's /dev nodes into the target and leave them mounted. A later
# chown or rm of the sysroot would then change the host's devices, so give it its own mount namespace.
unshare --mount --propagation private \
  debootstrap --foreign --arch=armel --variant=minbase --include="$PACKAGES" "$SUITE" "$SYSROOT" "$MIRROR"
if grep -qF " $(realpath "$SYSROOT")/" /proc/self/mountinfo; then
  echo "error: something is still mounted below $SYSROOT" >&2
  exit 1
fi
# A compiler needs no device nodes, and only root could restore them from the CI cache.
rm -rf --one-file-system "$SYSROOT/dev"

# The first stage only unpacks the base set; unpack every downloaded .deb so --include'd
# development packages land in the tree as well.
for deb in "$SYSROOT"/var/cache/apt/archives/*.deb; do
  dpkg-deb -x "$deb" "$SYSROOT"
done

# Absolute symlinks (e.g. usr/lib/arm-linux-gnueabi/libm.so -> /lib/...) must point inside the sysroot.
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
ls "$SYSROOT"/lib/arm-linux-gnueabi/libc-*.so "$SYSROOT"/lib/arm-linux-gnueabi/libc.so.6 2>/dev/null || true
