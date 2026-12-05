#!/bin/sh
# Copy SD-card custom RGI packs to the head unit so they survive SD removal.
# The menu/runtime read the car pack from <CAR_PREFIX>/RGI (default
# /mnt/app/root/carplay-altscreen/RGI); the SD's RGI/ is only the source.
set -u

SD_RGI=${1:-}
CAR_RGI=${2:-${CPV6_CAR_RGI:-/mnt/app/root/carplay-altscreen/RGI}}
TESTING=${CPV6_RGI_COPY_TESTING:-0}

rw_on()  { [ "$TESTING" = 1 ] || mount -uw /mnt/app 2>/dev/null; }
rw_off() { [ "$TESTING" = 1 ] || mount -ur /mnt/app 2>/dev/null || true; }

if [ -z "$SD_RGI" ] || [ ! -d "$SD_RGI" ]; then
    echo "RGI_PACK_COPY=NO_SD_PACK"
    exit 0
fi

rw_on || {
    echo "RGI_PACK_COPY=FAILED reason=mount"
    exit 1
}
if ! mkdir -p "$CAR_RGI"; then
    rw_off
    echo "RGI_PACK_COPY=FAILED reason=mkdir"
    exit 1
fi

n=0
for pack in "$SD_RGI"/*; do
    base=${pack##*/}
    case "$base" in ._*|.*) continue ;; esac
    [ -d "$pack" ] || continue
    [ -f "$pack/manifest.ini" ] || continue
    name=$base
    rm -rf "$CAR_RGI/$name" 2>/dev/null || true
    if ! mkdir -p "$CAR_RGI/$name"; then
        rw_off
        echo "RGI_PACK_COPY=FAILED pack=$name reason=mkdir"
        exit 1
    fi
    # Copy the pack file by file instead of `cp -R`: macOS leaves AppleDouble
    # `._*` entries whose names QNX cannot stat ("Filename too long"), and one
    # such entry aborts the whole recursive copy. Only regular files directly in
    # the pack folder are needed (manifest.ini, font, licenses); subfolders such
    # as preview/ are not part of the runtime.
    copied=0
    for src in "$pack"/*; do
        f=${src##*/}
        case "$f" in ._*|.*) continue ;; esac
        [ -f "$src" ] || continue
        if cp "$src" "$CAR_RGI/$name/$f" 2>/dev/null; then
            copied=$((copied + 1))
        else
            rw_off
            echo "RGI_PACK_COPY=FAILED pack=$name file=$f"
            exit 1
        fi
    done
    if [ "$copied" -lt 2 ]; then
        rw_off
        echo "RGI_PACK_COPY=FAILED pack=$name reason=incomplete files=$copied"
        exit 1
    fi
    n=$((n + 1))
    echo "RGI_PACK_COPIED=$name files=$copied"
done

sync 2>/dev/null || true
rw_off
echo "RGI_PACK_COPY=$n path=$CAR_RGI"
