#!/usr/bin/env bash
# Unpacks the Tizen 9.0 armv7l packages libskiko.so needs at run time (glibc 2.30, fontconfig, coregl's
# EGL/GLES wrappers, ...) from download.tizen.org, so run-smoke.sh can load it in Tizen's own userland.
#   tizen-runtime.sh <output-dir>      needs bsdtar (libarchive)
set -euo pipefail
out=${1:?usage: tizen-runtime.sh <output-dir>}
base=https://download.tizen.org/releases/milestone/TIZEN/Tizen-9.0
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir -p "$out"
while read -r sha repo name; do
  curl -fsSL --retry 4 -o "$work/$name.rpm" \
    "$base/Tizen-9.0-$repo/latest/repos/standard/packages/armv7l/$name.armv7l.rpm"
  echo "$sha  $work/$name.rpm" | sha256sum -c --quiet -
  bsdtar -xf "$work/$name.rpm" -C "$out"
done <<'LIST'
6df44c0ec56291f9ce126ed02ddbe1174d6b74d9bfa6717ae62a24bf3c6a53f9 Base glibc-2.30-1.6
6eebb0e84580b8f7c0d793a043bcbae44f351496b5d1c7a763d8be39c5dffb41 Base libgcc-9.2.0-1.6
77ce37f10de14b050e1a2f5ffef2e8e2ac677e6ef63317c7c0330570c50a4a7f Base libexpat-2.6.2-1.5
9df5bc9e12bd0aa8864219f4fa1544334b0f69f47ca07584ef7ede4d5fac6ee3 Base zlib-1.3-1.5
8b90ca2c4d956035b3bb59c5dc6c3321157df068a03490f25aa2ed197f43ac67 Unified fontconfig-2.14.2-1
f5e03f061e305b5d5f7f0d5960ffbd1e5f0e7577ed6bac5da855c083a747b384 Unified libfreetype-2.13.2-1
a340bceae2d2016b4072714bdb8fb008364fae33404baabc51f70182f0ebc358 Unified libpng-1.6.40-0
a600ceb470a0cd55b94cbfcdc26d23e001a75f10089083799028d0bdf59f41a4 Unified coregl-0.2.0-0
e826cbb5f32991b4788e514063e0884d59637788205b5375f9e8495bde003175 Unified libdlog-9.0.1-1
c3e5cecd37949f0fecac40ff118a86158025df874f9a3f64c9289da1145f3169 Unified capi-base-common-0.4.82-1
LIST
ls "$out"/lib/libc-*.so
