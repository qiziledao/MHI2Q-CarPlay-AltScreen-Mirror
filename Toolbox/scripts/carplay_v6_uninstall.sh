#!/bin/sh
# Restore stock CarPlay from the CarPlay V6 integrated installation.
#
# Safety: the Green Menu entry requires two presses in the same boot. The
# legacy MMI-Cockpit-Carplay/UNINSTALL token is still accepted for automation.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/armle/scripts:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/sbin:/mnt/app/armle/usr/bin:/mnt/app/armle/usr/sbin:/eso/bin:/eso/bin/apps
export PATH

CPV6_U_VOLUME=${V6_UNINSTALL_VOLUME:-}
for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    [ -n "$CPV6_U_VOLUME" ] && break
    if [ -d "$candidate/Toolbox" ]; then
        CPV6_U_VOLUME=$candidate
        break
    fi
done

if [ -z "$CPV6_U_VOLUME" ]; then
    echo "RESULT: FAILED - no Toolbox SD card found. Nothing was changed."
    exit 1
fi

CPV6_U_SCRIPTS=$CPV6_U_VOLUME/Toolbox/scripts
CPV6_U_SD=$CPV6_U_VOLUME/MMI-Cockpit-Carplay
ARMED=${V6_UNINSTALL_ARMED:-/tmp/.carplay_v6_uninstall.armed}
if [ ! -f "$CPV6_U_SD/UNINSTALL" ] && [ ! -f "$ARMED" ]; then
    date > "$ARMED" 2>/dev/null || printf '%s\n' "armed" > "$ARMED"
    echo "=============================================="
    echo " UNINSTALL / RESTORE IS ARMED - NOTHING CHANGED YET"
    echo " Press the same Green Menu item one more time."
    echo " The same SD card is required; do not remove it."
    echo " Rebooting cancels this confirmation."
    echo "=============================================="
    exit 0
fi
rm -f "$ARMED" 2>/dev/null || true

for required in \
    "$CPV6_U_SCRIPTS/carplay_v6_common.sh" \
    "$CPV6_U_SCRIPTS/carplay_v6_restore_engine.sh" \
    "$CPV6_U_SCRIPTS/carplay_mode.sh" \
    "$CPV6_U_SCRIPTS/uninstall_mmi_mirror.sh" \
    "$CPV6_U_SCRIPTS/uninstall_carplay_rgi.sh" \
    "$CPV6_U_SCRIPTS/autostart_mmi_mirror_off.sh" \
    "$CPV6_U_SCRIPTS/stop_mmi_cockpit_carplay_test.sh"; do
    [ -s "$required" ] || {
        echo "RESULT: FAILED - required uninstaller missing: $required"
        exit 1
    }
done

echo "Restoring factory CarPlay. Keep the SD card inserted and do not cut power."
echo "This removes CarPlay direct display and MMI Mirror (including wheel zoom)."
echo "When RESULT: SUCCESS appears, fully reboot the head unit."
exec env V6_VOLUME="$CPV6_U_VOLUME" V6_RESTORE_REASON="green_menu_uninstall_double_press" \
    /bin/sh "$CPV6_U_SCRIPTS/carplay_v6_restore_engine.sh"
