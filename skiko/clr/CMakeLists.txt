# Builds libskiko as a shared library exporting skiko's C ABI (the org_jetbrains_skia_* functions
# declared with @ExternalSymbolName in the Kotlin sources and implemented in src/*/cpp), for the
# CLR (DotKt / P/Invoke) port. Same C++ sources as the Kotlin/Native target
# (src/commonMain/cpp/common + src/nativeJsMain/cpp), linked against a prebuilt Skia.
#
#   cmake -S skiko/clr -B build -G Ninja -DSKIA_DIR=<skia tree> -DSKIA_LIB_DIR=<dir with *.a> \
#         [-DCMAKE_TOOLCHAIN_FILE=skiko/clr/linux-arm32/toolchain.cmake]
cmake_minimum_required(VERSION 3.20)
project(skiko_clr CXX)

set(SKIA_DIR "" CACHE PATH "Skia source/headers root (skia-pack layout)")
set(SKIA_LIB_DIR "" CACHE PATH "Directory containing Skia's static libraries (*.a)")
option(SKIKO_GLES "Skia was built for GLES + EGL (Tizen, embedded Linux)" ON)
if(NOT SKIA_DIR OR NOT SKIA_LIB_DIR)
  message(FATAL_ERROR "Set SKIA_DIR and SKIA_LIB_DIR")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_CXX_VISIBILITY_PRESET hidden)
set(CMAKE_VISIBILITY_INLINES_HIDDEN ON)

get_filename_component(SKIKO_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
file(GLOB_RECURSE SKIKO_SOURCES CONFIGURE_DEPENDS
  "${SKIKO_ROOT}/src/commonMain/cpp/common/*.cc"
  "${SKIKO_ROOT}/src/nativeJsMain/cpp/*.cc")

add_library(skiko SHARED ${SKIKO_SOURCES})

target_include_directories(skiko PRIVATE
  "${SKIKO_ROOT}/src/nativeJsMain/cpp"
  "${SKIKO_ROOT}/src/commonMain/cpp/common/include"
  "${SKIA_DIR}"
  "${SKIA_DIR}/include"
  "${SKIA_DIR}/include/third_party/vulkan"
  "${SKIA_DIR}/include/core"
  "${SKIA_DIR}/include/gpu"
  "${SKIA_DIR}/include/effects"
  "${SKIA_DIR}/include/pathops"
  "${SKIA_DIR}/include/utils"
  "${SKIA_DIR}/include/codec"
  "${SKIA_DIR}/include/svg"
  "${SKIA_DIR}/modules/jsonreader"
  "${SKIA_DIR}/modules/skottie/include"
  "${SKIA_DIR}/modules/skparagraph/include"
  "${SKIA_DIR}/modules/skshaper/include"
  "${SKIA_DIR}/modules/skunicode/include"
  "${SKIA_DIR}/modules/sksg/include"
  "${SKIA_DIR}/modules/svg/include"
  "${SKIA_DIR}/third_party/externals/harfbuzz/src"
  "${SKIA_DIR}/third_party/icu"
  "${SKIA_DIR}/third_party/externals/icu/source/common")

# Mirrors skiaPreprocessorFlags() in buildSrc (CommonTasksConfiguration.kt) for Linux, minus Vulkan.
target_compile_definitions(skiko PRIVATE
  SKIKO_SHARED_LIBRARY
  SK_ALLOW_STATIC_GLOBAL_INITIALIZERS=1
  SK_FORCE_DISTANCE_FIELD_TEXT=0
  SK_GAMMA_APPLY_TO_A8
  SK_GAMMA_SRGB
  SK_SCALAR_TO_FLOAT_EXCLUDED
  SK_SHAPER_HARFBUZZ_AVAILABLE
  SK_UNICODE_AVAILABLE
  SK_SHAPER_UNICODE_AVAILABLE
  SK_SUPPORT_OPENCL=0
  SK_USING_THIRD_PARTY_ICU
  U_DISABLE_RENAMING=0
  U_DISABLE_VERSION_SUFFIX=1
  U_HAVE_LIB_SUFFIX=1
  U_LIB_SUFFIX_C_NAME=_skiko
  SK_RELEASE
  NDEBUG
  SK_GL)
if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  target_compile_definitions(skiko PRIVATE SK_BUILD_FOR_LINUX _GLIBCXX_USE_CXX11_ABI=0)
endif()
target_compile_options(skiko PRIVATE -fno-rtti -fno-exceptions -O2 -Wno-everything)

file(GLOB SKIA_STATIC_LIBS "${SKIA_LIB_DIR}/*.a")
if(NOT SKIA_STATIC_LIBS)
  message(FATAL_ERROR "No static libraries in ${SKIA_LIB_DIR}")
endif()

if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
  set(SKIKO_SYSTEM_LIBS fontconfig dl pthread m)
  if(SKIKO_GLES)
    list(APPEND SKIKO_SYSTEM_LIBS EGL GLESv2)
  else()
    list(APPEND SKIKO_SYSTEM_LIBS GL)
  endif()
  target_link_libraries(skiko PRIVATE
    -Wl,--start-group ${SKIA_STATIC_LIBS} -Wl,--end-group
    ${SKIKO_SYSTEM_LIBS}
    -static-libstdc++ -static-libgcc
    -Wl,--as-needed
    -Wl,--gc-sections
    "-Wl,--version-script=${CMAKE_CURRENT_SOURCE_DIR}/libskiko.map")
else()
  target_link_libraries(skiko PRIVATE ${SKIA_STATIC_LIBS})
endif()
