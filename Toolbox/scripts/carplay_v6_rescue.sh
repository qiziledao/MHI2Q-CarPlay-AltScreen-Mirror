#!/bin/sh
# Green-menu emergency recovery. Two presses are required in the same boot:
# the first arms recovery, the second starts the factory restore. /tmp clears
# on reboot, so the confirmation cannot remain armed indefinitely.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/armle/scripts:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/sbin:/mnt/app/armle/usr/bin:/mnt/app/armle/usr/sbin:/eso/bin:/eso/bin/apps
export PATH

V6_RESCUE_VOLUME=${V6_RESCUE_SD:-}
for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    [ -n "$V6_RESCUE_VOLUME" ] && break
    if [ -d "$candidate/Toolbox" ]; then
        V6_RESCUE_VOLUME=$candidate
        break
    fi
done
if [ -z "$V6_RESCUE_VOLUME" ]; then
    echo "RESULT: FAILED - no Toolbox SD card found."
    echo "Insert the V6 SD card: it contains the trusted original backup."
    exit 1
fi

ARMED=${V6_RESCUE_ARMED:-/tmp/.carplay_v6_rescue.armed}
if [ ! -f "$ARMED" ]; then
    date > "$ARMED" 2>/dev/null || printf '%s\n' "armed" > "$ARMED"
    echo "=============================================="
    echo " RESCUE IS ARMED - NOTHING CHANGED YET"
    echo " Press 'RESCUE - restore factory CarPlay'"
    echo " one more time to begin restoration."
    echo " Keep the same SD card inserted; it holds the trusted backup."
    echo " Rebooting cancels this confirmation."
    echo "=============================================="
    exit 0
fi

rm -f "$ARMED" 2>/dev/null || true
echo "RESCUE CONFIRMED. Starting factory restore..."
echo "Keep the SD card inserted and do not cut power."
echo "When RESULT: SUCCESS appears, fully reboot the head unit."
exec env V6_VOLUME="$V6_RESCUE_VOLUME" V6_RESTORE_REASON="green_menu_rescue_double_press" \
    /bin/sh "$V6_RESCUE_VOLUME/Toolbox/scripts/carplay_v6_restore_engine.sh"
