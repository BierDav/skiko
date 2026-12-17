# libskiko.so for 32-bit ARM Linux (Samsung Tizen TVs)

Samsung TVs run Tizen on 32-bit ARM (armv7-a, NEON, hard-float, glibc). Graphics is GLES via EGL
on Wayland, with no desktop GL. A .NET TPK can ship its own `.so` and P/Invoke it, so this directory
builds skiko's C ABI as `libskiko.so` for that target. JetBrains/skia-pack has no `linux-arm32`
build, so Skia is compiled from source first.

| File | What it does |
|---|---|
| `make-sysroot.sh` | Debian bullseye armhf sysroot made with `debootstrap --foreign`: glibc 2.31, libstdc++ 10, GLVND `libEGL`/`libGLESv2`, fontconfig. |
| `build-skia.sh` | Builds JetBrains/skia at the `dependencies.skia` pin in `skiko/gradle.properties` with clang `--target=armv7a-linux-gnueabihf`. The gn args mirror skia-pack's Linux build: `is_official_build`, bundled freetype/harfbuzz/icu/png/jpeg/webp/zlib/expat, `skia_use_gl` + `skia_use_egl` + `skia_gl_standard="gles"`, no Vulkan, no X11. It runs ninja targets `skia modules` and writes a skia-pack-shaped tree (`include/…`, `out/Release-linux-arm/*.a`). |
| `toolchain.cmake` | CMake cross toolchain (clang + lld) for `skiko/clr/CMakeLists.txt` with `SKIKO_ARCH=arm`. |

For `SKIKO_ARCH=arm`, `skiko/clr/CMakeLists.txt` drops `SK_VULKAN` and links `EGL` + `GLESv2`
instead of `GL`. It also links libstdc++ statically, so the TV's C++ runtime version does not
matter, and adds every extra Skia archive (the NEON variants) to the link group.

CI: `.github/workflows/skiko-native-arm32.yml`, on pushes to `clr/native-arm32`. The Skia build and
sysroot go into the Actions cache, keyed by Skia version and a hash of these scripts. The outputs
are published to the rolling prerelease `ci-clr-native-arm32`:

- `libskiko-linux-arm32.so`: rename it to `libskiko.so` in the TPK's `lib/`.
- `libskiko-linux-arm32.exports.txt`, `.undefined.txt`, `.build.log`: what the `.so` exports and
  imports, for checking it against the TV.
- `skia-<version>-linux-arm32-Release.tar.gz`: the Skia build itself, for reuse.

Local cross build, given a sysroot and a Skia tree:

```sh
SKIA_DIR=/path/to/skia-linux-arm32 NM=llvm-nm \
CMAKE_ARGS="-DCMAKE_TOOLCHAIN_FILE=$PWD/skiko/clr/linux-arm32/toolchain.cmake -DARM32_SYSROOT=/path/to/sysroot" \
  skiko/clr/build.sh linux arm
```

## Tizen versions

- **glibc:** third-party notes on the Tizen 6.0–9.0 rootstrap (react-native-tizen) say it ships
  `libc-2.30.so`. This is not confirmed by Samsung docs. The CI summary prints the highest
  `GLIBC_x.y` version that `libskiko.so` imports, and that version must be 2.30 or lower. If it is
  higher, switch the sysroot to Debian buster (glibc 2.28).
- **GL:** EGL + GLES 2.0 on every TV. GLES 3.x is available when the driver supports it (Tizen
  feature `http://tizen.org/feature/opengles.version.3_0`). Skia's GLES backend works with either
  version. The host creates the EGL context on its Wayland surface and passes `eglGetProcAddress` to
  `org_jetbrains_skiko_clr_GLInterface_makeAssembled`.

## Build status (david-tp, 2026-12-17)

- First failure: `build-skia.sh` fetched Skia by the short SHA in `dependencies.skia`
  (`git fetch --depth 1 origin 5955d74787`), which GitHub refuses:
  `fatal: couldn't find remote ref 5955d74787`. The script then fell back to a full fetch of
  JetBrains/skia. Fixed: fetch the tag `refs/tags/m159-5955d74787`
  (= 5955d747870d37c0aee2aa0b65bbf78a13c88a97) instead.
- The full-fetch run on david-tp reached `tools/git-sync-deps` at 14:52; it had not reached
  gn/ninja (the Skia compile) by the wave-2 stop, so the first compile error is still unknown.
  Log: `david-tp:~/src/kclr/arm32-build.log`.
