# CLR (.NET / DotKt) notes for skiko

Workstream `skiko-native-desktop`, branch `clr/native-desktop`. See `skiko/clr/README.md` for the build
and the calling conventions.

- The Kotlin/Native C++ (`src/nativeJsMain/cpp`, `src/commonMain/cpp/common`, and the
  `skiko-ganesh`/`skiko-skottie` `nativeJsMain/cpp`) builds as a normal shared library with a small CMake.
  No Gradle is needed, and the JetBrains Skia prebuilt (`Skia-<tag>-<os>-Release-<arch>.zip`) links as is.
  ICU is already renamed with the `_skiko` suffix inside the prebuilt. skiko's `PatchSkiaSymbolsTask` is only
  needed when several static copies of Skia share one binary, so a shared library with a version script
  doesn't need it.
- `SKIKO_EXPORT` is just `extern "C"` (no visibility attribute). Compile with default visibility and limit
  exports at link time: version script on Linux, `-exported_symbols_list` on macOS. With
  `-fvisibility=hidden`, the linker cannot re-export the entry points.
- Two exported names lack the `org_jetbrains_` prefix: `BackendRenderTarget_nMakeMetal` and
  `BackendRenderTarget_MakeDirect3D` (skiko-ganesh). `skiko_initCallbacks` is the third. Export
  patterns must include them.
- Linux libskiko.so (x64) is ~20 MB. It needs `libfontconfig.so.1`, `libGL.so.1`, `libEGL.so.1` and
  `libstdc++.so.6`. It exports 1010 symbols: 997 required, plus `DirectContext__1nMakeGLWithInterface`
  and other C-only entry points, plus the `org_jetbrains_skiko_clr_*` extras.
- 32-bit (Tizen): Kotlin/Native backs `NativePointerArray` with a `LongArray`, but C reads it as
  `void*[]`. On 32-bit ARM the CLR side must pass pointer-sized (`nint`) arrays, never `long[]`.
  `KBoolean` is 1 byte, so P/Invoke must not use the default 4-byte `bool` marshalling.
- GitHub retired the `macos-14` runner image ("configuration 'macos-14-arm64-us-default' is not
  supported"); use `macos-15`.
- BierDav/skiko's default branch is `master` (no `main`), so PRs target `master`.
