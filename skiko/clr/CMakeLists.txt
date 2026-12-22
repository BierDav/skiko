# Builds skiko's C-ABI bindings (the org_jetbrains_skia_* / org_jetbrains_skiko_* functions that
# Kotlin/Native and Wasm call) as one plain shared library, libskiko.so / libskiko.dylib, that .NET
# can P/Invoke. It compiles the same C++ sources as skiko's Kotlin/Native targets (core + ganesh +
# skottie) against a prebuilt Skia from https://github.com/JetBrains/skia/releases.
#
#   cmake -S skiko/clr -B build -DSKIA_DIR=<unzipped Skia-...> -DSKIKO_OS=linux -DSKIKO_ARCH=x64
#
# SKIKO_OS: linux | macos. SKIKO_ARCH: x64 | arm64 | arm (32-bit; needs a Skia built for it).
# See README.md.
cmake_minimum_required(VERSION 3.20)
project(skiko_clr LANGUAGES C CXX)

set(SKIA_DIR "" CACHE PATH "Unzipped Skia prebuilt (contains include/ and out/)")
set(SKIKO_OS "" CACHE STRING "linux or macos")
set(SKIKO_ARCH "" CACHE STRING "x64, arm64 or arm")
set(SKIA_LIB_DIR "" CACHE PATH "Directory with Skia's static libs (default: the only out/*/ in SKIA_DIR)")
option(SKIKO_WITH_SKOTTIE "Include the skottie/sksg bindings" ON)

if(NOT SKIA_DIR OR NOT SKIKO_OS OR NOT SKIKO_ARCH)
  message(FATAL_ERROR "Set -DSKIA_DIR=, -DSKIKO_OS= and -DSKIKO_ARCH=")
endif()

if(NOT SKIA_LIB_DIR)
  file(GLOB _outs LIST_DIRECTORIES true "${SKIA_DIR}/out/*")
  list(LENGTH _outs _n)
  if(NOT _n EQUAL 1)
    message(FATAL_ERROR "Expected exactly one out/* dir in ${SKIA_DIR}, found: ${_outs}; set SKIA_LIB_DIR")
  endif()
  set(SKIA_LIB_DIR "${_outs}")
endif()
message(STATUS "Skia libs: ${SKIA_LIB_DIR}")

get_filename_component(SKIKO_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/.." ABSOLUTE)
set(CORE "${SKIKO_ROOT}")
set(GANESH "${SKIKO_ROOT}/skiko-ganesh")
set(SKOTTIE "${SKIKO_ROOT}/skiko-skottie")

file(GLOB_RECURSE SKIKO_SOURCES CONFIGURE_DEPENDS
  "${CORE}/src/commonMain/cpp/common/*.cc"
  "${CORE}/src/commonMain/cpp/common/*.cpp"
  "${CORE}/src/nativeJsMain/cpp/*.cc"
  "${CORE}/src/nativeJsMain/cpp/*.cpp"
  "${GANESH}/src/nativeJsMain/cpp/*.cc"
)
if(SKIKO_WITH_SKOTTIE)
  file(GLOB_RECURSE _skottie CONFIGURE_DEPENDS "${SKOTTIE}/src/nativeJsMain/cpp/*.cc")
  list(APPEND SKIKO_SOURCES ${_skottie})
endif()
list(APPEND SKIKO_SOURCES "${CMAKE_CURRENT_SOURCE_DIR}/clr_extras.cc")

add_library(skiko SHARED ${SKIKO_SOURCES})
set_target_properties(skiko PROPERTIES
  OUTPUT_NAME skiko
  CXX_STANDARD 20
  CXX_STANDARD_REQUIRED ON
  CXX_EXTENSIONS OFF
  POSITION_INDEPENDENT_CODE ON
  # Exports are limited by the linker export list below, so the C entry points keep default
  # visibility here (SKIKO_EXPORT is only `extern "C"`).
  CXX_VISIBILITY_PRESET default
)

target_include_directories(skiko PRIVATE
  "${CORE}/src/nativeJsMain/cpp"
  "${CORE}/src/commonMain/cpp/common/include"
  "${GANESH}/src/commonMain/cpp/common/include"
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
  "${SKIA_DIR}/modules/skresources/include"
  "${SKIA_DIR}/third_party/externals/harfbuzz/src"
  "${SKIA_DIR}/third_party/externals/icu/source/common"
  "${SKIA_DIR}/third_party/icu"
)

# Same defines as skiko's skiaPreprocessorFlags() (buildSrc CommonTasksConfiguration.kt) for
# Release, plus the ganesh module's GPU defines.
target_compile_definitions(skiko PRIVATE
  NDEBUG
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
  SK_SUPPORT_GPU=1
  SK_GANESH
  SK_GL
)
target_compile_options(skiko PRIVATE -O3 -fno-rtti -fno-exceptions -Wno-deprecated-declarations)

# Skia static libs, in link order. Missing ones (they differ a little per platform) are skipped.
set(SKIA_LIBS
  skshaper skunicode_core skunicode_icu skia_ganesh_ext
  skottie sksg jsonreader
  svg skparagraph skshaper skunicode_core skunicode_icu skia
  icu harfbuzz skresources png jpeg webp webp_sse41 zlib expat piex dng_sdk
)
set(_skia_archives "")
foreach(lib IN LISTS SKIA_LIBS)
  if(NOT SKIKO_WITH_SKOTTIE AND lib MATCHES "^(skottie|sksg|jsonreader)$")
    continue()
  endif()
  if(EXISTS "${SKIA_LIB_DIR}/lib${lib}.a")
    list(APPEND _skia_archives "${SKIA_LIB_DIR}/lib${lib}.a")
  else()
    message(STATUS "Skia lib not found, skipped: ${lib}")
  endif()
endforeach()

if(SKIKO_ARCH STREQUAL "arm")
  # 32-bit ARM Skia (skiko/clr/linux-arm32/build-skia.sh) has extra per-CPU archives (NEON variants
  # of libwebp/libjpeg etc.); link every remaining one inside the group too.
  file(GLOB _all_archives "${SKIA_LIB_DIR}/*.a")
  foreach(a IN LISTS _all_archives)
    if(NOT a IN_LIST _skia_archives)
      list(APPEND _skia_archives "${a}")
    endif()
  endforeach()
endif()

if(SKIKO_OS STREQUAL "linux")
  target_compile_definitions(skiko PRIVATE SK_BUILD_FOR_LINUX _GLIBCXX_USE_CXX11_ABI=0)
  if(SKIKO_ARCH STREQUAL "arm")
    # Tizen TVs / embedded Linux: Skia built with GLES + EGL only (no desktop GL, no Vulkan, no X11).
    set(_gl_libs EGL GLESv2)
  else()
    target_compile_definitions(skiko PRIVATE SK_VULKAN)
    set(_gl_libs GL EGL)
  endif()
  if(SKIKO_ARCH STREQUAL "arm64")
    target_compile_options(skiko PRIVATE -mno-outline-atomics)
  endif()
  set(_vs "${CMAKE_CURRENT_BINARY_DIR}/skiko.map")
  file(WRITE "${_vs}" "{\n  global:\n    org_jetbrains_skia_*;\n    org_jetbrains_skiko_*;\n    skiko_*;\n    BackendRenderTarget_*;\n  local: *;\n};\n")
  target_link_options(skiko PRIVATE
    "-Wl,--version-script=${_vs}"
    "-Wl,--no-undefined"
    "-Wl,-z,relro,-z,now"
    "-Wl,--gc-sections"
    "-static-libgcc"
  )
  if(SKIKO_ARCH STREQUAL "arm")
    # The TV's libstdc++ may be older than the sysroot's; ship our own inside libskiko.so.
    target_link_options(skiko PRIVATE "-static-libstdc++")
    target_sources(skiko PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/linux-arm32/armv7_atomics.c")
  endif()
  target_link_libraries(skiko PRIVATE
    "-Wl,--start-group" ${_skia_archives} "-Wl,--end-group"
    fontconfig ${_gl_libs} dl pthread m
  )
elseif(SKIKO_OS STREQUAL "macos")
  target_compile_definitions(skiko PRIVATE SK_BUILD_FOR_MAC SK_SHAPER_CORETEXT_AVAILABLE SK_METAL)
  set(_el "${CMAKE_CURRENT_BINARY_DIR}/skiko.exports")
  file(WRITE "${_el}" "_org_jetbrains_skia_*\n_org_jetbrains_skiko_*\n_skiko_*\n_BackendRenderTarget_*\n")
  target_link_options(skiko PRIVATE "-Wl,-exported_symbols_list,${_el}" "-Wl,-dead_strip")
  set_target_properties(skiko PROPERTIES INSTALL_NAME_DIR "@rpath")
  target_link_libraries(skiko PRIVATE ${_skia_archives}
    "-lobjc"
    "-framework AppKit" "-framework CoreFoundation" "-framework CoreGraphics"
    "-framework CoreServices" "-framework CoreText" "-framework Foundation"
    "-framework IOKit" "-framework Metal" "-framework OpenGL" "-framework QuartzCore"
  )
else()
  message(FATAL_ERROR "Unsupported SKIKO_OS=${SKIKO_OS}")
endif()
