// Raster smoke test for the armel libskiko.so, run under qemu-arm by run-smoke.sh.
// It calls the C ABI through dlsym, as P/Invoke does, so float arguments and float results go through
// the soft-float calling convention.
//   smoke <libskiko.so> <font.ttf> <out-prefix>     writes <out-prefix>.png and <out-prefix>.rgba
#include <dlfcn.h>
#include <gnu/libc-version.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef void* P;
enum { W = 160, H = 96, RGBA_8888 = 4, PREMUL = 2, JPEG = 3, PNG = 4, WEBP = 6 };

static P lib;
static int failures;

static P sym(const char* name) {
    char full[160];
    snprintf(full, sizeof full, "org_jetbrains_%s", name);
    P p = dlsym(lib, full);
    if (!p) { printf("FAIL missing symbol %s\n", full); exit(1); }
    return p;
}
#define FN(ret, name, ...) ((ret (*)(__VA_ARGS__))sym(name))

static void check(int ok, const char* what) {
    printf("%s %s\n", ok ? "ok  " : "FAIL", what);
    if (!ok) failures++;
}

static uint8_t* readImage(P image, uint8_t* rgba) {
    P bitmap = FN(P, "skia_Bitmap__1nMake", void)();
    FN(int8_t, "skia_Bitmap__1nSetImageInfo", P, int, int, int, int, P, int)(bitmap, W, H, RGBA_8888, PREMUL, 0, W * 4);
    FN(int8_t, "skia_Bitmap__1nAllocPixels", P)(bitmap);
    int ok = FN(int8_t, "skia_Image__1nReadPixelsBitmap", P, P, P, int, int, int8_t)(image, 0, bitmap, 0, 0, 0)
          && FN(int8_t, "skia_Bitmap__1nReadPixels", P, int, int, int, int, P, int, int, int, void*)(
                 bitmap, W, H, RGBA_8888, PREMUL, 0, W * 4, 0, 0, rgba);
    check(ok, "read pixels back");
    return rgba;
}

static int near(const uint8_t* rgba, int x, int y, int r, int g, int b, int tolerance) {
    const uint8_t* p = rgba + (y * W + x) * 4;
    int ok = abs(p[0] - r) <= tolerance && abs(p[1] - g) <= tolerance && abs(p[2] - b) <= tolerance && p[3] == 255;
    if (!ok) printf("     pixel (%d,%d) is %d,%d,%d,%d, expected %d,%d,%d,255\n", x, y, p[0], p[1], p[2], p[3], r, g, b);
    return ok;
}

static int maxDiff(const uint8_t* a, const uint8_t* b) {
    int max = 0;
    for (int i = 0; i < W * H * 4; i++) if (abs(a[i] - b[i]) > max) max = abs(a[i] - b[i]);
    return max;
}

static void save(const char* prefix, const char* ext, const void* data, int size) {
    char path[1024];
    snprintf(path, sizeof path, "%s.%s", prefix, ext);
    FILE* f = fopen(path, "wb");
    check(f && fwrite(data, 1, size, f) == (size_t)size && fclose(f) == 0, path);
}

int main(int argc, char** argv) {
    if (argc != 4) return 2;
    setvbuf(stdout, 0, _IOLBF, 0);  // keep the output if the library crashes
    printf("glibc %s\n", gnu_get_libc_version());
    lib = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    if (!lib) { printf("FAIL dlopen: %s\n", dlerror()); return 1; }
    check(FN(int, "skiko_clr_abiVersion", void)() == 1, "dlopen and abiVersion");

    P surface = FN(P, "skia_Surface__1nMakeRasterN32Premul", int, int)(W, H);
    P canvas = FN(P, "skia_Surface__1nGetCanvas", P)(surface);
    P paint = FN(P, "skia_Paint__1nMake", void)();
    void (*drawRect)(P, float, float, float, float, P) = FN(void, "skia_Canvas__1nDrawRect", P, float, float, float, float, P);
    FN(void, "skia_Canvas__1nClear", P, int)(canvas, -1);

    // Solid rectangle: exact pixels on both sides of each edge.
    FN(void, "skia_Paint__1nSetColor", P, int)(paint, (int)0xFFCC3311);
    drawRect(canvas, 8.f, 8.f, 40.f, 40.f, paint);
    // Half-covered pixel column: 50 % blend of black over white.
    FN(void, "skia_Paint__1nSetColor", P, int)(paint, (int)0xFF000000);
    drawRect(canvas, 44.f, 8.f, 48.5f, 40.f, paint);

    // Linear gradient, black to white, through SkRasterPipeline.
    float colors[8] = {0, 0, 0, 1, 1, 1, 1, 1};
    P shader = FN(P, "skia_Shader__1nMakeLinearGradient", float, float, float, float, float*, P, float*, int, int, int, int, int, float*)(
        56.f, 0.f, 152.f, 0.f, colors, 0, 0, 2, 0, 1, 0, 0, 0);
    FN(void, "skia_Paint__1nSetShader", P, P)(paint, shader);
    drawRect(canvas, 56.f, 8.f, 152.f, 40.f, paint);
    FN(void, "skia_Paint__1nSetShader", P, P)(paint, 0);

    // Text through fontconfig and FreeType. JetBrains Mono advances 0.6 em per character.
    P fontMgr = FN(P, "skia_FontMgr__1nDefault", void)();
    check(FN(int, "skia_FontMgr__1nGetFamiliesCount", P)(fontMgr) > 0, "fontconfig lists a font family");
    P typeface = FN(P, "skia_FontMgr__1nMakeFromFile", P, P, int)(fontMgr, argv[2], 0);
    check(typeface != 0, "load the font file");
    P font = FN(P, "skia_Font__1nMakeTypefaceSize", P, float)(typeface, 40.f);
    uint16_t text[] = {'T', 'i', 'z', 'e', 'n'};
    float width = FN(float, "skia_Font__1nMeasureTextWidth", P, void*, int, P)(font, text, 5, paint);
    printf("     text width %.3f\n", width);
    check(fabsf(width - 120.f) < 1.f, "measured text width (float result)");
    FN(void, "skia_Canvas__1nDrawString", P, P, float, float, P, P)(canvas, "Tizen", 8.f, 84.f, font, paint);

    static uint8_t drawn[W * H * 4], decoded[W * H * 4];
    P image = FN(P, "skia_Surface__1nMakeImageSnapshot", P)(surface);
    readImage(image, drawn);
    check(near(drawn, 2, 2, 255, 255, 255, 0), "background");
    check(near(drawn, 8, 8, 0xCC, 0x33, 0x11, 0) && near(drawn, 39, 39, 0xCC, 0x33, 0x11, 0)
          && near(drawn, 7, 20, 255, 255, 255, 0) && near(drawn, 40, 20, 255, 255, 255, 0), "solid rectangle and its edges");
    check(near(drawn, 47, 20, 0, 0, 0, 0) && near(drawn, 48, 20, 128, 128, 128, 2) && near(drawn, 49, 20, 255, 255, 255, 0),
          "antialiased edge");
    int gradient = 1;
    for (int x = 56; x < 152; x++) {
        int v = (int)lroundf((x + .5f - 56.f) / 96.f * 255.f);
        gradient &= near(drawn, x, 20, v, v, v, 1);
    }
    check(gradient, "gradient, all 96 columns");
    int dark = 0;
    for (int i = 48 * W; i < W * H; i++) dark += drawn[i * 4] < 64;
    printf("     %d dark text pixels\n", dark);
    check(dark > 500 && dark < 3000, "text drew glyphs");

    const struct { int format; const char* ext; int tolerance; } codecs[] = {{PNG, "png", 0}, {JPEG, "jpg", 60}, {WEBP, "webp", 60}};
    for (int i = 0; i < 3; i++) {
        P data = FN(P, "skia_Image__1nEncodeToData", P, int, int, int)(image, codecs[i].format, 100, 6);
        int size = data ? FN(int, "skia_Data__1nSize", P)(data) : 0;
        check(size > 0, codecs[i].ext);
        if (!size) continue;
        uint8_t* bytes = malloc(size);
        FN(void, "skia_Data__1nBytes", P, int, int, void*)(data, 0, size, bytes);
        save(argv[3], codecs[i].ext, bytes, size);
        P back = FN(P, "skia_Image__1nMakeFromEncoded", void*, int)(bytes, size);
        check(back != 0, "decode it again");
        if (!back) continue;
        readImage(back, decoded);
        int diff = maxDiff(drawn, decoded);
        printf("     largest difference after %s: %d\n", codecs[i].ext, diff);
        check(diff <= codecs[i].tolerance, "decoded pixels match");
    }
    save(argv[3], "rgba", drawn, sizeof drawn);
    printf(failures ? "smoke FAILED (%d)\n" : "smoke OK\n", failures);
    return failures != 0;
}
