#!/bin/sh
# Green-menu status summary for CarPlay V6.
set -u

SCRIPTS_DIR=${0%/*}
/bin/sh "$SCRIPTS_DIR/carplay_mode.sh" status

echo "----------------------------------------------"
if [ -f /mnt/app/root/carplay-altscreen/state/INSTALLED ]; then
    echo "direct display : installed"
else
    echo "direct display : not installed"
fi
if [ -x /mnt/app/root/mmi-mirror/mmi-mirror-display ]; then
    echo "MMI Mirror     : installed"
else
    echo "MMI Mirror     : not installed"
fi
if [ -f /mnt/app/root/hooks/libcarplay_hook.so ] &&
   [ -f /mnt/app/root/hooks/maneuver_render ]; then
    echo "RGI runtime    : installed"
else
    echo "RGI runtime    : not installed"
fi
echo "Settings       : Connection Manager > Options > About Apple CarPlay"
echo "Mode controls  : MQBCoding > Customization > CarPlay V6"

status_volume=""
for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    if [ -d "$candidate/Toolbox" ]; then
        status_volume=$candidate
        break
    fi
done
if [ -n "$status_volume" ]; then
    latest_install=$(cat "$status_volume/MMI-Cockpit-Carplay/logs/v6/latest_install.txt" 2>/dev/null || true)
    latest_restore=$(cat "$status_volume/MMI-Cockpit-Carplay/logs/v6/latest_restore.txt" 2>/dev/null || true)
    if [ -f "$status_volume/MMI-Cockpit-Carplay/backup/original/COMPLETE" ]; then
        echo "Factory backup : READY"
    else
        echo "Factory backup : MISSING - RESCUE cannot restore without it"
    fi
    [ -n "$latest_install" ] && echo "Last install   : $latest_install"
    [ -n "$latest_restore" ] && echo "Last restore   : $latest_restore"
    if [ -n "$latest_restore" ] && [ -f "$latest_restore/RESULT.txt" ]; then
        echo "Last result    : $(sed -n 's/^result=//p' "$latest_restore/RESULT.txt" | tail -n 1)"
    fi
else
    echo "Logs           : insert the V6 SD card to view operation history"
fi
