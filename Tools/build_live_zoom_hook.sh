#!/bin/sh
# Build the MMI Mirror live-zoom LD_PRELOAD library for QNX ARM.
# Uses clang/lld in freestanding mode, mirroring the proven yuedizhibo build
# technique, and patches the ELF e_flags to QNX EABI5.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
SRC="$ROOT/Tools/mmi_live_zoom_hook.c"
OUT="$ROOT/Toolbox/apps/mmi-mirror/scripts/libmmi_live_zoom.so"
BUILD=$(mktemp -d "${TMPDIR:-/tmp}/mmi-live-zoom.XXXXXX") || exit 2
trap 'rm -rf "$BUILD"' 0 1 2 15

CLANG=${CLANG:-}
if [ -z "$CLANG" ]; then
    for c in /opt/homebrew/opt/llvm/bin/clang clang; do
        command -v "$c" >/dev/null 2>&1 && { CLANG=$c; break; }
    done
fi
LLD=${LLD:-}
if [ -z "$LLD" ]; then
    for l in /opt/homebrew/bin/ld.lld ld.lld; do
        command -v "$l" >/dev/null 2>&1 && { LLD=$l; break; }
    done
fi
[ -n "$CLANG" ] || { echo "FAIL: clang not found" >&2; exit 1; }
[ -n "$LLD" ] || { echo "FAIL: ld.lld not found" >&2; exit 1; }

TARGET="--target=armv7-linux-gnueabi -march=armv7-a -marm -mfloat-abi=softfp"
mkdir -p "$BUILD/stubs"
printf 'int mmi_live_zoom_stub;\n' > "$BUILD/stub.c"

"$CLANG" $TARGET -fPIC -O2 -ffreestanding -fno-stack-protector -fno-builtin \
    -nostdinc -c "$BUILD/stub.c" -o "$BUILD/stub.o"
"$CLANG" $TARGET -fuse-ld="$LLD" -nostdlib -shared \
    -Wl,--build-id=none,-z,norelro,-z,max-page-size=4096,--hash-style=sysv \
    -Wl,-soname,libc.so.3 "$BUILD/stub.o" -o "$BUILD/stubs/libc.so.3"

"$CLANG" $TARGET -fPIC -O2 -ffreestanding -fno-stack-protector -fno-builtin \
    -nostdinc -c "$SRC" -o "$BUILD/hook.o"
"$CLANG" $TARGET -fuse-ld="$LLD" -nostdlib -shared \
    -Wl,--build-id=none,-z,norelro,-z,max-page-size=4096,--hash-style=sysv \
    -Wl,-soname,libmmi_live_zoom.so \
    -L"$BUILD/stubs" -Wl,-l:libc.so.3 \
    -Wl,--allow-shlib-undefined "$BUILD/hook.o" -o "$OUT"

# lld emits the Linux soft-float flag; QNX ARM expects EF_ARM_EABI_VER5|0x2.
printf '\002\000\000\005' | dd of="$OUT" bs=1 seek=36 conv=notrunc 2>/dev/null
chmod 755 "$OUT"

echo "BUILT $OUT"
file "$OUT"
if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$OUT"
else
    shasum -a 256 "$OUT"
fi
