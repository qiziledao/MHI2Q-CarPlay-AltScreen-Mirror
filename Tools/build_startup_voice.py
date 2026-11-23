#!/usr/bin/env python3
"""Build a fixed-size startup voice payload for the secondary-screen ELF."""

import argparse
import shutil
import subprocess
import tempfile
from pathlib import Path

PAYLOAD_BYTES = 220726


def run(args):
    subprocess.run(args, check=True)


def wav_from_text(text, voice, output, rate=175):
    with tempfile.TemporaryDirectory(prefix="carplay-voice-") as temp:
        aiff = Path(temp) / "voice.aiff"
        run(["say", "-v", voice, "-r", str(rate), "-o", str(aiff), text])
        run([
            "ffmpeg", "-v", "error", "-i", str(aiff),
            "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le",
            "-y", str(output),
        ])


def wav_from_media(media, output, duration):
    run([
        "ffmpeg", "-v", "error", "-i", str(media), "-map", "0:a:0",
        "-t", str(duration), "-ar", "16000", "-ac", "1",
        "-c:a", "pcm_s16le", "-y", str(output),
    ])


def silent_wav(output):
    import struct
    header = (
        b"RIFF" + struct.pack("<I", 36) + b"WAVE"
        + b"fmt " + struct.pack("<IHHIIHH", 16, 1, 1, 16000, 32000, 2, 16)
        + b"data" + struct.pack("<I", 0)
    )
    output.write_bytes(header)


def pad_payload(source, output):
    data = source.read_bytes()
    if not data.startswith(b"RIFF") or data[8:12] != b"WAVE":
        raise SystemExit(f"not a WAV file: {source}")
    if len(data) > PAYLOAD_BYTES:
        raise SystemExit(
            f"voice WAV is too large: {len(data)} > {PAYLOAD_BYTES}")
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_bytes(data + bytes(PAYLOAD_BYTES - len(data)))
    print(
        f"output={output} wav_bytes={len(data)} "
        f"payload_bytes={PAYLOAD_BYTES}")


def main():
    parser = argparse.ArgumentParser()
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--text")
    source.add_argument("--media", type=Path)
    source.add_argument("--silence", action="store_true")
    parser.add_argument("--voice", default="Tingting")
    parser.add_argument("--rate", type=int, default=175)
    parser.add_argument("--duration", type=float, default=6.8)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    with tempfile.TemporaryDirectory(prefix="carplay-voice-build-") as temp:
        wav = Path(temp) / "voice.wav"
        if args.silence:
            silent_wav(wav)
        elif args.media:
            wav_from_media(args.media, wav, args.duration)
        else:
            wav_from_text(args.text, args.voice, wav, args.rate)
        pad_payload(wav, args.output)


if __name__ == "__main__":
    main()
