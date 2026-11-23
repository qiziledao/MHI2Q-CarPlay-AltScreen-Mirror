#!/usr/bin/env python3
"""Patch startup audio and its mark-only trigger in a second-screen ELF."""

import argparse
import struct
from pathlib import Path

ARM_NOP = b"\x00\x00\xa0\xe1"
TRIGGER_PATCHES = (
    (0x10CEC0, b"\x20\x00\x00\x1a"),
    (0x10CED4, b"\x1b\x00\x00\x1a"),
)


def section(binary, wanted):
    header = struct.unpack_from("<16sHHIIIIIHHHHHH", binary)
    shoff, shentsize, shnum, shstrndx = (
        header[6], header[11], header[12], header[13])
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


def text_offset(binary, vma):
    text = section(binary, ".text")
    start, offset = text[3], text[4]
    if not start <= vma < start + text[5]:
        raise ValueError(f"address is outside .text: 0x{vma:x}")
    return offset + vma - start


def unlock_trigger(binary):
    for vma, original in TRIGGER_PATCHES:
        offset = text_offset(binary, vma)
        current = bytes(binary[offset:offset + 4])
        if current not in (original, ARM_NOP):
            raise SystemExit(
                f"unexpected bytes at vma=0x{vma:x}: {current.hex()}")
        binary[offset:offset + 4] = ARM_NOP


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("binary", type=Path)
    parser.add_argument("wav", type=Path, nargs="?")
    parser.add_argument("--output", type=Path)
    parser.add_argument("--unlock-startup-voice-gate", action="store_true")
    args = parser.parse_args()
    if not args.wav and not args.unlock_startup_voice_gate:
        parser.error("provide wav and/or --unlock-startup-voice-gate")

    binary = bytearray(args.binary.read_bytes())
    if args.unlock_startup_voice_gate:
        unlock_trigger(binary)
    if args.wav:
        try:
            sec = section(binary, ".altaudio")
        except ValueError:
            sec = section(binary, ".audio")
        offset, size = sec[4], sec[5]
        wav = args.wav.read_bytes()
        if not wav.startswith(b"RIFF") or wav[8:12] != b"WAVE":
            raise SystemExit(f"not a WAV payload: {args.wav}")
        if len(wav) > size:
            raise SystemExit(f"WAV is too large: {len(wav)} > {size}")
        binary[offset:offset + size] = wav + bytes(size - len(wav))
    output = args.output or args.binary
    output.write_bytes(binary)
    print(
        f"output={output} trigger={'mark_only' if args.unlock_startup_voice_gate else 'unchanged'} "
        f"audio={'patched' if args.wav else 'unchanged'}")


if __name__ == "__main__":
    main()
