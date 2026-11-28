#!/usr/bin/env python3
"""Allow MMI Mirror destination crops to zoom and clip safely to the screen."""

import argparse
from pathlib import Path

ARM_NOP = b"\x00\x00\xa0\xe1"

# BaseVideoLayoutController::resolve() in the vehicle-tested V2.2 binary.
# These remove the fit-scale maximum and the x/y zero clamps. The later edge
# clamps still center an oversized image by producing negative x/y.
#
# GlRenderer::set_destination_rect() originally rejects negative x/y and
# oversized rectangles. OpenGL clips such a quad correctly at the viewport, so
# the renderer must accept it for the centered crop to be visible.
PATCHES = (
    (0x4E18, b"\x65\x7a\xf0\x4e"),  # vmovmi s15, s11 (max-scale clamp)
    (0x4E5C, b"\xc4\x4f\xc4\xe1"),  # bic r4, r4, r4, asr #31 (x>=0)
    (0x4E80, b"\xc1\x1f\xc1\xe1"),  # bic r1, r1, r1, asr #31 (y>=0)
    (0x5BD4, b"\x2b\x00\x00\x1a"),  # bne reject: x >= 0
    (0x5BDC, b"\x29\x00\x00\xba"),  # blt reject: y >= 0
    (0x5BE8, b"\x26\x00\x00\xba"),  # blt reject: x + width <= output
    (0x5BF4, b"\x23\x00\x00\xba"),  # blt reject: y + height <= output
)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("binary", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()

    binary = bytearray(args.binary.read_bytes())
    for offset, expected in PATCHES:
        current = bytes(binary[offset:offset + 4])
        if current not in (expected, ARM_NOP):
            raise SystemExit(
                f"unexpected bytes at 0x{offset:x}: {current.hex()}")
        binary[offset:offset + 4] = ARM_NOP

    output = args.output or args.binary
    output.write_bytes(binary)
    print(f"output={output} mirror_image_zoom=PASS")


if __name__ == "__main__":
    main()
