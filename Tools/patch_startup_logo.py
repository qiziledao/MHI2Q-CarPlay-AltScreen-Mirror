#!/usr/bin/env python3
"""Replace the encrypted ALTLOGO1 payload in the QNX second-screen binary.

The released binary stores .altlogo as ChaCha20(plain) using a key derived from
its secure-boot identity. We already know the exact original plaintext, so the
keystream can be recovered and reused for another payload of the same section.
The code, secure-boot sections and all runtime behavior remain byte-identical.
"""

import argparse
import struct
from pathlib import Path


def section(binary: bytes, wanted: str):
    header = struct.unpack_from("<16sHHIIIIIHHHHHH", binary)
    shoff, shentsize, shnum, shstrndx = header[6], header[11], header[12], header[13]
    sections = [
        struct.unpack_from("<IIIIIIIIII", binary, shoff + i * shentsize)
        for i in range(shnum)
    ]
    strings = sections[shstrndx]
    table = binary[strings[4]:strings[4] + strings[5]]
    for sec in sections:
        end = table.find(b"\0", sec[0])
        name = table[sec[0]:end].decode("latin1")
        if name == wanted:
            return sec
    raise ValueError(f"section not found: {wanted}")


def xor_bytes(left: bytes, right: bytes) -> bytes:
    return bytes(a ^ b for a, b in zip(left, right))


def replace(stock_binary: Path, stock_plain: Path, replacement: Path, output: Path):
    binary = bytearray(stock_binary.read_bytes())
    altlogo = section(binary, ".altlogo")
    offset, size = altlogo[4], altlogo[5]
    original = stock_plain.read_bytes()
    if len(original) > size:
        raise ValueError(f"stock asset is larger than .altlogo: {len(original)} > {size}")
    new_payload = replacement.read_bytes()
    if not new_payload.startswith(b"ALTLOGO1") or len(new_payload) > size:
        raise ValueError("replacement must be ALTLOGO1 and fit .altlogo")
    ciphertext = bytes(binary[offset:offset + size])
    stock_plaintext = original + bytes(size - len(original))
    keystream = xor_bytes(ciphertext, stock_plaintext)
    plain = new_payload + bytes(size - len(new_payload))
    binary[offset:offset + size] = xor_bytes(plain, keystream)
    output.write_bytes(binary)
    print(
        f"output={output} section={size} payload={len(new_payload)} "
        f"binary_bytes={len(binary)}"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("stock_binary", type=Path)
    parser.add_argument("stock_plain", type=Path)
    parser.add_argument("replacement", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    replace(args.stock_binary, args.stock_plain, args.replacement, args.output)
