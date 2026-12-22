# libskiko.so for 32-bit ARM Linux (Samsung Tizen TVs)

Samsung TVs run Tizen on 32-bit ARM (armv7-a, NEON) with the **soft-float calling convention**
(armel, `ld-linux.so.3`), not armhf: a hard-float library cannot be loaded there. Graphics is GLES via
EGL on Wayland, with no desktop GL. A .NET TPK can ship its own `.so` and P/Invoke it, so this
directory builds skiko's C ABI as `libskiko.so` for that target. The code still uses NEON; only float
arguments and results travel in core registers (`-mfloat-abi=softfp`). JetBrains/skia-pack has no
32-bit ARM Linux build, so Skia is compiled from source first.

| File | What it does |
|---|---|
| `make-sysroot.sh` | Debian bullseye armel sysroot made with `debootstrap --foreign`: glibc 2.31, libstdc++ 10, GLVND `libEGL`/`libGLESv2`, fontconfig. |
| `build-skia.sh` | Builds JetBrains/skia at the `dependencies.skia` pin in `skiko/gradle.properties` with clang `--target=armv7a-linux-gnueabi -mfloat-abi=softfp`. The gn args mirror skia-pack's Linux build: `is_official_build`, bundled freetype/harfbuzz/icu/png/jpeg/webp/zlib/expat, `skia_use_gl` + `skia_use_egl` + `skia_gl_standard="gles"`, no Vulkan, no X11. It runs ninja targets `skia modules` and writes a skia-pack-shaped tree (`include/…`, `out/Release-linux-armel/*.a`). |
| `toolchain.cmake` | CMake cross toolchain (clang + lld) for `skiko/clr/CMakeLists.txt` with `SKIKO_ARCH=arm`. |
| `armv7_atomics.c` | ARMv7 atomics for the static libstdc++. Debian armel's libgcc versions call the kernel's user helper page, which an ARMv7 kernel can leave out. |
| `check-abi.sh` | Fails unless the `.so` is soft-float, needs only libraries the TV has, imports glibc 2.30 or older, and avoids the kernel user helpers. |
| `tizen-runtime.sh` | Unpacks the Tizen 9.0 armv7l packages that `libskiko.so` needs at run time. |
| `run-smoke.sh`, `smoke.c` | Draws shapes, a gradient and text into a bitmap under qemu-arm, encodes it as PNG, JPEG and WebP, and compares the pixels. |

For `SKIKO_ARCH=arm`, `skiko/clr/CMakeLists.txt` drops `SK_VULKAN` and links `EGL` + `GLESv2`
instead of `GL`. It also links libstdc++ statically, so the TV's C++ runtime version does not
matter, and adds every extra Skia archive (the NEON variants) to the link group.

CI: `.github/workflows/skiko-native-arm32.yml`, on pushes to `clr/native-arm32`. The Skia build and
sysroot go into the Actions cache, keyed by Skia version and a hash of these scripts. The outputs
are published to the rolling prerelease `ci-clr-native-arm32`:

- `libskiko-linux-armel.so`: rename it to `libskiko.so` in the TPK's `lib/`.
- `libskiko-linux-armel.exports.txt`, `.undefined.txt`, `.build.log`: what the `.so` exports and
  imports, for checking it against the TV.
- `skia-<version>-linux-armel-Release.tar.gz`: the Skia build itself, for reuse.

Local cross build, given a sysroot and a Skia tree:

```sh
SKIA_DIR=/path/to/skia-linux-armel NM=llvm-nm \
CMAKE_ARGS="-DCMAKE_TOOLCHAIN_FILE=$PWD/skiko/clr/linux-arm32/toolchain.cmake -DARM32_SYSROOT=/path/to/sysroot" \
  skiko/clr/build.sh linux arm
```

## Tizen versions

Checked against the armv7l packages of Tizen 9.0 on download.tizen.org:

- **ABI:** glibc, libstdc++, fontconfig, coregl and coreclr are all soft-float (ELF flags `0x5000200`, no
  `Tag_ABI_VFP_args`), as is flutter-tizen's `libflutter_tizen_tv.so`. Tizen 9.0 also has an armv7hl
  (hard-float) repository, but the TV app libraries of flutter-tizen and SkiaSharp are armv7l.
- **glibc:** 2.30. The bullseye sysroot has 2.31, so `check-abi.sh` checks the highest version used.
  Debian buster (2.28) is not an option: its libstdc++ 8 lacks C++20 headers that Skia includes.
- **.NET:** coreclr 6.0.9.
- **GL:** coregl provides `libEGL.so.1` and `libGLESv2.so.2`. GLES 3.x is available when the driver
  supports it (Tizen feature `http://tizen.org/feature/opengles.version.3_0`). Skia's GLES backend works
  with 2.0 as well. The host creates the EGL context on its Wayland surface and passes
  `eglGetProcAddress` to `org_jetbrains_skiko_clr_GLInterface_makeAssembled`.

Nothing here has run on a TV. qemu-arm does not cover the TV's kernel, GPU driver or app sandbox.

## Notes

- `make-sysroot.sh` runs debootstrap in its own mount namespace. debootstrap can bind-mount the host's
  `/dev` nodes into the sysroot and leave them there, and a later `chown -R` or `rm -rf` of the sysroot
  would then change the host's devices.
- On NixOS use `llvmPackages.clang-unwrapped`; the wrapped clang adds the host's glibc headers.
- GitHub refuses to fetch a short SHA, so `build-skia.sh` fetches the Skia tag.
