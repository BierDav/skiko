// Extra C entry points for .NET hosts (DotKt / P/Invoke). They are not part of skiko's Kotlin API;
// they let a host that owns a GL/EGL context build the GrGLInterface that
// org_jetbrains_skia_DirectContext__1nMakeGLWithInterface expects.
#include "common.h"
#include "include/gpu/ganesh/gl/GrGLAssembleInterface.h"
#include "include/gpu/ganesh/gl/GrGLInterface.h"

namespace {
using HostGetProc = void* (*)(const char* name);

GrGLFuncPtr trampoline(void* ctx, const char name[]) {
    return reinterpret_cast<GrGLFuncPtr>(reinterpret_cast<HostGetProc>(ctx)(name));
}
} // namespace

// Library/ABI version of this CLR build. Bump when the C contract changes.
SKIKO_EXPORT KInt org_jetbrains_skiko_clr_abiVersion() {
    return 1;
}

// GrGLInterface for the GL context current on the calling thread, resolved by Skia's platform
// default loader (GLX/EGL on Linux, CGL on macOS). Returns a ref-counted GrGLInterface* (owned by
// the caller; pass it to DirectContext__1nMakeGLWithInterface, which takes its own reference, then
// unref it with org_jetbrains_skia_impl_RefCnt__getFinalizer's finalizer).
SKIKO_EXPORT KNativePointer org_jetbrains_skiko_clr_GLInterface_makeNative() {
    return reinterpret_cast<KNativePointer>(const_cast<GrGLInterface*>(GrGLMakeNativeInterface().release()));
}

// GrGLInterface assembled from a host-provided proc loader, e.g. eglGetProcAddress
// (signature: void* getProc(const char* name)). Works for desktop GL and GLES (EGL on Tizen).
SKIKO_EXPORT KNativePointer org_jetbrains_skiko_clr_GLInterface_makeAssembled(KNativePointer getProc) {
    if (!getProc) return nullptr;
    return reinterpret_cast<KNativePointer>(
        const_cast<GrGLInterface*>(GrGLMakeAssembledInterface(getProc, trampoline).release()));
}
