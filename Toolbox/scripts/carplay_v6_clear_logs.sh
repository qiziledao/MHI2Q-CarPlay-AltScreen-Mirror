#!/bin/sh
# Clear volatile runtime logs only. Persistent install/restore history remains
# under MMI-Cockpit-Carplay/logs/v6 for later diagnosis.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/armle/scripts:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/sbin:/mnt/app/armle/usr/bin:/mnt/app/armle/usr/sbin:/eso/bin:/eso/bin/apps
export PATH

V6_VOLUME=${V6_VOLUME:-}
for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    [ -n "$V6_VOLUME" ] && break
    if [ -d "$candidate/Toolbox" ]; then
        V6_VOLUME=$candidate
        break
    fi
done
if [ -z "$V6_VOLUME" ]; then
    echo "RESULT: FAILED - no Toolbox SD card found."
    exit 1
fi

. "$V6_VOLUME/Toolbox/scripts/carplay_v6_common.sh"
v6_begin_log diagnostics || exit 1

for f in \
    /tmp/altscreen_autostart.log \
    /tmp/mmi-mirror-display.log \
    /tmp/mmi-mirror-display.log.1 \
    /tmp/mmi-mirror-zoom.log \
    /tmp/mmi-mirror-controller.log \
    /tmp/mmi-mirror-controller.started \
    /tmp/mmi-mirror-autostart.log \
    /tmp/mmi-mirror-autostart-bootstrap.log; do
    if [ -f "$f" ]; then
        rm -f "$f" && v6_say "Removed: $f"
    fi
done

v6_summary preserved_history "$V6_VOLUME/MMI-Cockpit-Carplay/logs/v6"
v6_result SUCCESS "Temporary runtime logs cleared. Persistent install/restore history was kept."
exit 0
