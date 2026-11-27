#!/bin/sh
# Rebuild startup-animation variants without changing the attested executable.
# The V4.1Fix2 sidecar derives its .altcore Shader key from a secure measurement
# that covers .text and .altaudio. Only .altlogo is excluded and safe to replace.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BASE="$ROOT/Toolbox/carplay_alt_screen/mirror_display/release/carplay-alt111-mirror-display"
VARIANTS="$ROOT/Toolbox/carplay_alt_screen/startup_logo"
STOCK_PLAIN="$VARIANTS/stock.z"
AUDI="$VARIANTS/audi_neon.z"
NO_LOGO="$VARIANTS/disabled.z"
PATCHER="$ROOT/Tools/patch_startup_logo.py"

for file in "$BASE" "$STOCK_PLAIN" "$AUDI" "$NO_LOGO" "$PATCHER"; do
    [ -s "$file" ] || {
        echo "FAIL: missing attested startup asset: $file" >&2
        exit 1
    }
done

python3 "$PATCHER" "$BASE" "$STOCK_PLAIN" "$AUDI" \
    "$VARIANTS/carplay-alt111-mirror-display-audi-neon"
python3 "$PATCHER" "$BASE" "$STOCK_PLAIN" "$NO_LOGO" \
    "$VARIANTS/carplay-alt111-mirror-display-no-logo"
chmod 755 "$VARIANTS/carplay-alt111-mirror-display-audi-neon" \
    "$VARIANTS/carplay-alt111-mirror-display-no-logo"

python3 - "$BASE" \
    "$VARIANTS/carplay-alt111-mirror-display-audi-neon" \
    "$VARIANTS/carplay-alt111-mirror-display-no-logo" <<'PY'
import hashlib
import struct
import sys
from pathlib import Path


def sections(path):
    binary = Path(path).read_bytes()
    header = struct.unpack_from("<16sHHIIIIIHHHHHH", binary)
    shoff, shentsize, shnum, shstrndx = (
        header[6], header[11], header[12], header[13])
    table = [
        struct.unpack_from("<IIIIIIIIII", binary, shoff + i * shentsize)
        for i in range(shnum)
    ]
    strings = table[shstrndx]
    names = binary[strings[4]:strings[4] + strings[5]]
    result = {}
    for section in table:
        end = names.find(b"\0", section[0])
        name = names[section[0]:end].decode("latin1")
        result[name] = hashlib.sha256(
            binary[section[4]:section[4] + section[5]]).hexdigest()
    return result


base = sections(sys.argv[1])
for path in sys.argv[2:]:
    current = sections(path)
    for name in (
            ".text", ".rodata", ".altcore", ".altattest", ".altaudio",
            ".data", ".got"):
        if current.get(name) != base.get(name):
            raise SystemExit(
                f"FAIL: attested section changed in {path}: {name}")
    if current.get(".altlogo") == base.get(".altlogo"):
        raise SystemExit(f"FAIL: startup payload was not replaced: {path}")
    print(f"ATTESTED_VARIANT=PASS path={path}")
PY

echo "ATTESTED_STARTUP_BUILD=PASS"
shasum -a 256 "$BASE" \
    "$VARIANTS/carplay-alt111-mirror-display-audi-neon" \
    "$VARIANTS/carplay-alt111-mirror-display-no-logo"
