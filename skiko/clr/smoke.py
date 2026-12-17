"""Loads libskiko through ctypes (as .NET P/Invoke would) and renders into a raster surface.
usage: python3 smoke.py <path to libskiko.so|dylib>"""
import ctypes as C
import sys

lib = C.CDLL(sys.argv[1])
P, I = C.c_void_p, C.c_int32

def fn(name, res, *args):
    f = getattr(lib, name)
    f.restype, f.argtypes = res, list(args)
    return f

assert fn("org_jetbrains_skiko_clr_abiVersion", I)() == 1

make_paint = fn("org_jetbrains_skia_Paint__1nMake", P)
set_color = fn("org_jetbrains_skia_Paint__1nSetColor", None, P, I)
get_color = fn("org_jetbrains_skia_Paint__1nGetColor", I, P)
paint = make_paint()
assert paint
set_color(paint, 0x7F123456)
assert get_color(paint) & 0xFFFFFFFF == 0x7F123456

surface = fn("org_jetbrains_skia_Surface__1nMakeRasterN32Premul", P, I, I)(64, 32)
assert surface, "raster surface"
canvas = fn("org_jetbrains_skia_Surface__1nGetCanvas", P, P)(surface)
assert canvas
fn("org_jetbrains_skia_Canvas__1nClear", None, P, I)(canvas, C.c_int32(0xFF00FF00 - (1 << 32)).value)

# String interop: zero-terminated UTF-8 char*.
ms = fn("org_jetbrains_skia_ManagedString__1nMake", P, C.c_char_p)("héllo".encode())
assert fn("org_jetbrains_skia_ManagedString__nStringSize", I, P)(ms) == len("héllo".encode())

# Finalizers: Kotlin calls Managed__invokeFinalizer(finalizer, ptr).
inv = fn("org_jetbrains_skia_impl_Managed__invokeFinalizer", None, P, P)
inv(fn("org_jetbrains_skia_Paint__1nGetFinalizer", P)(), paint)
inv(fn("org_jetbrains_skia_ManagedString__1nGetFinalizer", P)(), ms)
inv(fn("org_jetbrains_skia_impl_RefCnt__getFinalizer", P)(), surface)

# Font manager + text shaping path (ICU/HarfBuzz linked in).
fm = fn("org_jetbrains_skia_FontMgr__1nDefault", P)()
assert fm
print("smoke OK:", sys.argv[1])
