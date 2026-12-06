#!/bin/sh
# Install the custom-RGI live-offset LD_PRELOAD library on the head unit.
# rgi_supervisor.sh preloads it from the runtime lib dir; the menu then moves
# the card through /tmp/rgi-offset.state without restarting the renderer.
set -u

VOLUME=${1:-}
CAR_LIB=${2:-/mnt/app/root/carplay-altscreen/lib}
SRC=${VOLUME:+$VOLUME/}Toolbox/carplay_alt_screen/universal/libmmi_rgi_offset.so

if [ -z "$VOLUME" ] || [ ! -s "$SRC" ]; then
    echo "RGI_OFFSET_INSTALL=SKIP reason=no_source"
    exit 0
fi

mount -uw /mnt/app 2>/dev/null || {
    echo "RGI_OFFSET_INSTALL=FAILED reason=mount"
    exit 1
}
if mkdir -p "$CAR_LIB" &&
   cp "$SRC" "$CAR_LIB/libmmi_rgi_offset.so" &&
   chmod 755 "$CAR_LIB/libmmi_rgi_offset.so"; then
    sync 2>/dev/null || true
    mount -ur /mnt/app 2>/dev/null || true
    echo "RGI_OFFSET_INSTALL=OK path=$CAR_LIB/libmmi_rgi_offset.so"
    exit 0
fi
mount -ur /mnt/app 2>/dev/null || true
echo "RGI_OFFSET_INSTALL=FAILED reason=copy"
exit 1
