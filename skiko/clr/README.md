# skiko for .NET: `libskiko` as a plain shared library

This directory builds skiko's C-ABI bindings as one shared library that .NET loads with P/Invoke:

| RID | File | CI runner |
|---|---|---|
| linux-x64 | `libskiko.so` | ubuntu-latest |
| linux-arm64 | `libskiko.so` | ubuntu-24.04-arm |
| osx-arm64 | `libskiko.dylib` | macos-15 (macos-14 runners are retired) |
| linux-arm (32-bit, Tizen) | `libskiko.so` | sibling workstream `skiko-native-arm32` (branch `clr/native-arm32`), same `build.sh` |

It compiles the same C++ files that skiko's Kotlin/Native targets compile:

- `skiko/src/commonMain/cpp/common`, `skiko/src/nativeJsMain/cpp` (core: canvas, paint, paragraph, svg, …)
- `skiko-ganesh/src/nativeJsMain/cpp` (GPU: `DirectContext`, `BackendRenderTarget`, `SurfaceFactory`, …)
- `skiko-skottie/src/nativeJsMain/cpp` (Skottie/sksg)
- `clr/clr_extras.cc`: a few extra entry points for .NET hosts (see below)

It links them statically against the prebuilt Skia from
[JetBrains/skia releases](https://github.com/JetBrains/skia/releases), the tag in `skiko/gradle.properties`
(`dependencies.skia`), with the same preprocessor defines as skiko's Gradle build (Release,
`SK_GANESH`, `SK_GL`; Linux adds `SK_VULKAN`, macOS adds `SK_METAL`). Graphite (`skiko-graphite`) is not
included.

## Getting the binaries

CI (`.github/workflows/clr-native.yml`) builds every push to `clr/native-desktop`. It checks the exports
and runs a ctypes smoke test that renders into a raster surface. It then publishes the libraries to the
rolling prerelease **`ci-clr-native-desktop`** of BierDav/skiko:

| Asset | Content |
|---|---|
| `libskiko-linux-x64.so`, `libskiko-linux-arm64.so`, `libskiko-osx-arm64.dylib` | the library; rename it to `libskiko.so` / `libskiko.dylib` |
| `skiko-native-<rid>.zip` | `runtimes/<rid>/native/libskiko.*`, ready for a NuGet package (unzip all into one dir) |
| `libskiko-<rid>.exports.txt` | the symbols that library exports |
| `skiko-symbols.txt` | the required symbol list (`clr/symbols.txt`) |

```sh
gh release download ci-clr-native-desktop -R BierDav/skiko -p "skiko-native-*.zip"
```

## Building locally

```sh
skiko/clr/build.sh linux x64      # or: linux arm64, macos arm64
```

The script downloads Skia, configures CMake and builds the library into `skiko/clr/out/<os>-<arch>/`.
It then runs `check-exports.sh`. These environment variables help other targets such as 32-bit ARM:
`SKIA_DIR` (an unzipped Skia, no download), `SKIA_URL` / `SKIA_TAG` / `SKIA_TARGET` (where to get it),
and `CMAKE_ARGS` (e.g. `-DCMAKE_TOOLCHAIN_FILE=…` for a cross build). CMake takes
`-DSKIA_DIR= -DSKIKO_OS=linux|macos -DSKIKO_ARCH=x64|arm64|arm` and optionally `-DSKIA_LIB_DIR=` and
`-DSKIKO_WITH_SKOTTIE=OFF`.

## Exported symbols

- **`symbols.txt`** lists every symbol the library must export: all `@ExternalSymbolName` names in
  `skiko/src/{commonMain,nativeMain,nativeJsMain}` plus `skiko-ganesh` and `skiko-skottie` `commonMain`
  (997 symbols). Regenerate it with `clr/gen-symbols.sh` after a skiko update.
- **`symbols-optional.txt`** lists the symbols a given OS may lack (`<all|linux|macos> <symbol>`).
- The library exports only `org_jetbrains_skia_*`, `org_jetbrains_skiko_*`, `skiko_*` and
  `BackendRenderTarget_*`. A Linux version script and a macOS `-exported_symbols_list` hide everything
  else, including Skia's C++ symbols. `check-exports.sh` fails on missing or leaked symbols.
- The webMain-only symbols (`skia_memGet*`/`skia_memSet*`, `malloc`/`free`) are not exported. On .NET,
  use `Marshal`/`Span` for memory access instead.

The Kotlin side (assembly `DotKtX.JetBrains.Skiko`) binds each `@ExternalSymbolName("X")` external
function to a `[DllImport("skiko", EntryPoint = "X")]` (or DotKt's P/Invoke equivalent) with
`CallingConvention.Cdecl`. Only the declaration changes; the name and the parameter order stay the same.

## Calling conventions (contract for the Kotlin/CLR side)

All functions are `extern "C"`, cdecl, and use the C types from `skiko/src/nativeJsMain/cpp/types.h`:

| skiko C type | Kotlin type | .NET P/Invoke type |
|---|---|---|
| `KBoolean` (`int8_t`) | `Boolean` | `byte`, or `[MarshalAs(UnmanagedType.I1)] bool`. **Not** the default 4-byte `bool` |
| `KByte` / `KShort` / `KChar` | `Byte` / `Short` / `Char` | `sbyte` / `short` / `char` (UTF-16 code unit) |
| `KInt` / `KLong` | `Int` / `Long` | `int` / `long` |
| `KFloat` / `KDouble` | `Float` / `Double` | `float` / `double` |
| `KNativePointer` (`void*`) | `NativePointer` | `nint` (IntPtr). 32-bit on linux-arm |
| `KInteropPointer` (`void*`) | `InteropPointer` | `nint`, built per call as described below |

**NativePointer** is an opaque `nint` handle to a C++ object. On a 32-bit TV build it is 4 bytes, so
never model it as `Long` in signatures. Most objects are freed through a finalizer: `X__1nGetFinalizer()`
returns a function pointer, and `org_jetbrains_skia_impl_Managed__invokeFinalizer(finalizer, ptr)` runs
it. Ref-counted objects (`RefCnt`) use `org_jetbrains_skia_impl_RefCnt__getFinalizer()` (unref).

**InteropPointer** is what Kotlin/Native's `InteropScope` passes (`skiko/src/nativeMain/.../Native.native.kt`).
The C side reads or writes it in place during the call:

- `String` is a pointer to zero-terminated **UTF-8** (`char*`). Kotlin/Native uses
  `convertToZeroTerminatedString`; on .NET use `Marshal.StringToCoTaskMemUTF8` or
  `[MarshalAs(UnmanagedType.LPUTF8Str)]`. `null` means `nullptr`.
- `ByteArray`, `ShortArray`, `IntArray`, `LongArray`, `FloatArray`, `DoubleArray`: a pointer to the first
  element of the pinned array (`fixed`/`GCHandle.Alloc(…, Pinned)`, or blittable array marshalling).
  The length goes in a separate `KInt` parameter. `toInteropForResult` arrays are output buffers: C writes
  into them, so pin them rather than copy them in only.
- `NativePointerArray` is an array of pointer-sized ints (`nint[]` pinned). Kotlin/Native backs it with
  a `LongArray`, which is only correct on 64-bit. On 32-bit the CLR side must use `nint[]`.
- `Array<String>` is a `char**` of UTF-8 strings plus a length.
- Callbacks (`interopPointerCallback`, `virtualInteropPointer`, `callback(...)`) are opaque handles. The
  host registers five trampolines once with
  `skiko_initCallbacks(callBoolean, callInt, callNativePointer, callVoid, dispose)`, each taking the
  handle as its only `void*` argument (`int8_t(void*)`, `int32_t(void*)`, `void*(void*)`, `void(void*)`,
  `void(void*)`). On .NET, pass `GCHandle.ToIntPtr(GCHandle.Alloc(lambda))` as the handle and expose
  `[UnmanagedCallersOnly(CallConvs = new[]{typeof(CallConvCdecl)})]` functions as the trampolines.
  `dispose` must free the GCHandle. Call `skiko_initCallbacks` before any other skiko call, as
  Kotlin/Native does in `Native`'s companion `init`.

Results that return strings or arrays use the same pattern as Kotlin/Native: a getter returns a native
object (e.g. `ManagedString`, `Data`), then a size call and a copy call fill a Kotlin-allocated buffer
(`ManagedString__nStringSize`, `ManagedString__nStringData`).

## GPU: rendering into a host's GL surface

The host creates and makes current its own GL/GLES context (EGL on Linux and Tizen, CGL/NSOpenGL or
Metal on macOS). Then:

1. `iface = org_jetbrains_skiko_clr_GLInterface_makeAssembled(eglGetProcAddress)` (any
   `void* (*)(const char*)` loader works), or `org_jetbrains_skiko_clr_GLInterface_makeNative()` for
   Skia's built-in loader (GLX/EGL/CGL).
2. `ctx = org_jetbrains_skia_DirectContext__1nMakeGLWithInterface(iface)`, or
   `org_jetbrains_skia_DirectContext__1nMakeGL()`. Then free `iface` with
   `Managed__invokeFinalizer(RefCnt__getFinalizer(), iface)`.
3. `rt = org_jetbrains_skia_BackendRenderTarget__1nMakeGL(w, h, sampleCnt, stencilBits, fbId, GL_RGBA8)`,
   then create the surface with
   `org_jetbrains_skia_gpu_ganesh_SurfaceFactory__1nMakeFromBackendRenderTarget(ctx, rt, …)`,
   draw, and call `org_jetbrains_skia_DirectContext__1nFlushAndSubmit`. Swap buffers on the host side.

On macOS, Metal is also compiled in: `DirectContext__1nMakeMetal(device, queue)` and
`BackendRenderTarget_nMakeMetal`. Vulkan entry points exist on Linux but are untested.

Extra entry points from `clr_extras.cc`: `org_jetbrains_skiko_clr_abiVersion()` (currently 1),
`org_jetbrains_skiko_clr_GLInterface_makeNative()`, and
`org_jetbrains_skiko_clr_GLInterface_makeAssembled(getProc)`.

Linux runtime dependencies: `libfontconfig.so.1`, `libGL.so.1`, `libEGL.so.1`, `libstdc++.so.6`
(Skia is built with `_GLIBCXX_USE_CXX11_ABI=0`).
