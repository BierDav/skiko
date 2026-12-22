# Clang cross toolchain for 32-bit ARM Linux (armv7-a, NEON, soft-float calling convention, glibc): Samsung Tizen TVs.
# Pass -DARM32_SYSROOT=<sysroot from make-sysroot.sh>.
set(CMAKE_SYSTEM_NAME Linux)
set(CMAKE_SYSTEM_PROCESSOR armv7l)
set(TRIPLE armv7a-linux-gnueabi)

if(NOT ARM32_SYSROOT)
  set(ARM32_SYSROOT "$ENV{ARM32_SYSROOT}")
endif()
set(CMAKE_SYSROOT "${ARM32_SYSROOT}")
# CMake's compiler checks run in their own project, which does not see -D variables by default.
list(APPEND CMAKE_TRY_COMPILE_PLATFORM_VARIABLES ARM32_SYSROOT)

set(CMAKE_C_COMPILER clang)
set(CMAKE_CXX_COMPILER clang++)
set(CMAKE_C_COMPILER_TARGET ${TRIPLE})
set(CMAKE_CXX_COMPILER_TARGET ${TRIPLE})
set(CMAKE_AR llvm-ar)
set(CMAKE_RANLIB llvm-ranlib)

set(ARM_FLAGS "-march=armv7-a -mfpu=neon -mfloat-abi=softfp -mthumb")
set(CMAKE_C_FLAGS_INIT "${ARM_FLAGS}")
set(CMAKE_CXX_FLAGS_INIT "${ARM_FLAGS}")
set(CMAKE_SHARED_LINKER_FLAGS_INIT "-fuse-ld=lld")
set(CMAKE_EXE_LINKER_FLAGS_INIT "-fuse-ld=lld")

set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
