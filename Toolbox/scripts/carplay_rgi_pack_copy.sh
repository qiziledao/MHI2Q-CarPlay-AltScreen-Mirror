#!/bin/sh
# Copy SD-card custom RGI packs to the head unit so they survive SD removal.
# The menu/runtime read the car pack from <CAR_PREFIX>/RGI (default
# /mnt/app/root/carplay-altscreen/RGI); the SD's RGI/ is only the source.
set -u

SD_RGI=${1:-}
CAR_RGI=${2:-${CPV6_CAR_RGI:-/mnt/app/root/carplay-altscreen/RGI}}

if [ -z "$SD_RGI" ] || [ ! -d "$SD_RGI" ]; then
    echo "RGI_PACK_COPY=NO_SD_PACK"
    exit 0
fi

mount -uw /mnt/app 2>/dev/null || {
    echo "RGI_PACK_COPY=FAILED reason=mount"
    exit 1
}
if ! mkdir -p "$CAR_RGI"; then
    mount -ur /mnt/app 2>/dev/null || true
    echo "RGI_PACK_COPY=FAILED reason=mkdir"
    exit 1
fi

n=0
for pack in "$SD_RGI"/*; do
    [ -d "$pack" ] || continue
    [ -f "$pack/manifest.ini" ] || continue
    name=${pack##*/}
    rm -rf "$CAR_RGI/$name" 2>/dev/null || true
    # macOS AppleDouble/._* and .DS_Store have overlong names on FAT32 and make
    # QNX cp fail with "Filename too long"; drop them before copying.
    find "$pack" -name '._*' -exec rm -f {} \; 2>/dev/null || true
    find "$pack" -name '.DS_Store' -exec rm -f {} \; 2>/dev/null || true
    if cp -R "$pack" "$CAR_RGI/$name"; then
        n=$((n + 1))
        echo "RGI_PACK_COPIED=$name"
    else
        mount -ur /mnt/app 2>/dev/null || true
        echo "RGI_PACK_COPY=FAILED pack=$name"
        exit 1
    fi
done

sync 2>/dev/null || true
mount -ur /mnt/app 2>/dev/null || true
echo "RGI_PACK_COPY=$n path=$CAR_RGI"
