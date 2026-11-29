#!/bin/sh
# Copy CarPlay V6 diagnostics to a clearly named SD-card folder.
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
SD=$V6_VOLUME/MMI-Cockpit-Carplay
EXPORT=$SD/logs/export_$(date +%Y%m%d_%H%M%S 2>/dev/null || echo unknown)
v6_ensure_dirs "$EXPORT" || {
    echo "RESULT: FAILED - cannot create log export directory: $EXPORT"
    exit 1
}

v6_copy_optional() {
    [ -f "$1" ] || return 0
    v6_copy_dst=$EXPORT/$2
    v6_ensure_dirs "$(dirname -- "$v6_copy_dst")" || return 1
    cp "$1" "$v6_copy_dst" || return 1
}

v6_copy_tree_optional() {
    [ -d "$1" ] || return 0
    v6_copy_dst=$EXPORT/$2
    v6_ensure_dirs "$v6_copy_dst" || return 1
    cp -R "$1/." "$v6_copy_dst/" || return 1
}

v6_say "Collecting CarPlay V6 logs into $EXPORT"
v6_say "1/4 Unified V6 operation history"
v6_copy_tree_optional "$SD/logs/v6" logs/v6

v6_say "2/4 Installer and transaction logs"
for f in \
    "$SD/logs/install-transaction.log" \
    "$SD/logs/install-transaction.log.1" \
    "$SD/logs/restore-transaction.log" \
    "$SD/logs/restore-transaction.log.1" \
    "$SD/V6-INSTALL-STATE.txt"; do
    v6_copy_optional "$f" "transactions/${f##*/}" || true
done
v6_copy_tree_optional "$SD/logs/operations" logs/operations

v6_say "3/4 Component logs"
for f in \
    "$V6_VOLUME/Log/install_final.txt" \
    /tmp/carplay-v6-hotapply.log \
    /tmp/mmi-card-reload.log \
    /tmp/altscreen_stream_supervisor.log \
    /tmp/altscreen_autostart.log \
    /tmp/altscreen_hook.log \
    /tmp/altscreen_mirror.log \
    /tmp/altscreen_private111.log \
    /tmp/carplay_java.log \
    /tmp/carplay_java.log.1 \
    /tmp/carplay_hook.log \
    /tmp/carplay_hook.log.1 \
    /tmp/mmi-mirror-display.log \
    /tmp/mmi-mirror-display.log.1 \
    /tmp/mmi-mirror-zoom.log \
    /tmp/mmi-mirror-zoom.state \
    /tmp/mmi-mirror-wheel-zoom.log \
    /tmp/mmi-mirror-wheel-zoom.events \
    /tmp/mmi-mirror-controller.log \
    /tmp/mmi-mirror-autostart.log \
    /tmp/mmi-mirror-autostart-bootstrap.log \
    /tmp/mmi-mirror-autostart.status \
    /tmp/mmi-mirror-hmi.state \
    /tmp/mmi-mirror-active \
    /tmp/mmi-mirror-basevideo.ready \
    /mnt/app/root/carplay-mode/selected \
    /mnt/app/root/carplay-mode/HOT_MODE_ENABLED \
    /mnt/app/root/hooks/cluster_viewarea.cfg \
    /tmp/.carplay_mode.pending \
    /tmp/carplay-hot-alt-start.log \
    /tmp/carplay-hot-alt-stop.log \
    /tmp/carplay-hot-mirror-start.log \
    /tmp/carplay-hot-alias.log; do
    v6_copy_optional "$f" "runtime/${f##*/}" || true
done
v6_copy_optional /tmp/carplay-v6-menu.state runtime/carplay-v6-menu.state || true
for d in "$V6_VOLUME"/Backup/*/CarPlayRGI "$V6_VOLUME"/Backup/*/MMIMirror; do
    [ -d "$d" ] || continue
    v6_copy_tree_optional "$d" "components/${d#*/Backup/}"
done

v6_say "4/4 System diagnostic snapshot"
{
    echo "CarPlay V6 diagnostics"
    date
    echo
    echo "mode:"
    /bin/sh "$V6_VOLUME/Toolbox/scripts/carplay_mode.sh" status 2>&1 || true
    echo
    echo "mount:"
    mount 2>&1 || true
    echo
    echo "df:"
    df 2>&1 || true
    echo
    echo "processes:"
    pidin ar 2>&1 || true
    echo
    echo "startup block check:"
    grep -n -E 'ALT111 BASEVIDEO3 AUTOSTART|MMI MIRROR V2.2 AUTOSTART' /etc/boot/startup.sh 2>&1 || true
} > "$EXPORT/system-diagnostics.txt" 2>&1

v6_summary export_dir "$EXPORT"
v6_summary diagnostic_file "$EXPORT/system-diagnostics.txt"
v6_result SUCCESS "Diagnostics copied to ${EXPORT}. No production files were changed."
exit 0
