#!/usr/bin/env bash
# Fails unless a library can load on a Tizen 9 TV: armel, only libraries the TV has, glibc <= 2.30.
#   check-abi.sh <lib.so>
# Env: MAX_GLIBC (default 2.30, what Tizen 9.0's Base repository ships), READELF
set -euo pipefail
lib=$1
MAX_GLIBC=${MAX_GLIBC:-2.30}
READELF=${READELF:-llvm-readelf}
rc=0
fail() { echo "FAIL $*"; rc=1; }

header=$("$READELF" -h "$lib")
grep -q 'Class: *ELF32' <<<"$header" && grep -q 'Machine: *ARM' <<<"$header" || fail "not a 32-bit ARM library"
flags=$(sed -n 's/^ *Flags: *\(0x[0-9a-fA-F]*\).*/\1/p' <<<"$header")
echo "ELF flags: $flags"
(( (flags & 0x200) != 0 && (flags & 0x400) == 0 )) || fail "ELF flags do not say soft-float (0x200)"

attributes=$("$READELF" -A "$lib")
vfp_args=$(grep -A1 -E 'TagName: ABI_VFP_args' <<<"$attributes" | tail -1 || true)
echo "Tag_ABI_VFP_args: ${vfp_args:-absent (base AAPCS, soft-float)}"
[[ -z $vfp_args || $vfp_args == *"AAPCS"* && $vfp_args != *VFP* ]] || fail "floats are passed in VFP registers"

needed=$("$READELF" -d "$lib" | sed -n 's/.*(NEEDED).*\[\(.*\)\]/\1/p')
echo "NEEDED:" $needed
allowed='^(libfontconfig\.so\.1|libEGL\.so\.1|libGLESv2\.so\.2|libdl\.so\.2|libpthread\.so\.0|libm\.so\.6|libc\.so\.6|ld-linux\.so\.3)$'
extra=$(grep -vE "$allowed" <<<"$needed" || true)
[[ -z $extra ]] || fail "unexpected NEEDED: $extra"

glibc=$("$READELF" -V "$lib" | grep -oE 'GLIBC_[0-9.]+' | sed 's/GLIBC_//' | sort -Vu | tail -1)
echo "highest GLIBC version: $glibc (Tizen 9.0 has $MAX_GLIBC)"
[[ $(printf '%s\n%s\n' "$glibc" "$MAX_GLIBC" | sort -V | tail -1) == "$MAX_GLIBC" ]] || fail "needs glibc $glibc"

# Addresses of the kernel's user helpers (see armv7_atomics.c), and libgcc's `mvn r3, #61440` form.
helpers=$(python3 -I - "$lib" <<'PY'
import struct, sys
data = open(sys.argv[1], "rb").read()
words = [0xffff0fc0, 0xffff0fa0, 0xffff0fe0, 0xffff0f60, 0xe3e03a0f, 0xe3e00a0f]
print(" ".join(hex(w) for w in words if struct.pack("<I", w) in data))
PY
)
echo "kernel user helpers: ${helpers:-none}"
[[ -z $helpers ]] || fail "calls kernel user helpers, which the TV's kernel may not have"

exit $rc
