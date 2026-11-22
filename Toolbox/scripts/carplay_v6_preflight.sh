#!/bin/sh
# Read-only green-menu preflight for the first vehicle installation.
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
    echo "RESULT: FAILED - no Toolbox SD card found. Nothing was changed."
    exit 1
fi

. "$V6_VOLUME/Toolbox/scripts/carplay_v6_common.sh"
v6_begin_log diagnostics || exit 1
SD=$V6_VOLUME/MMI-Cockpit-Carplay
SCRIPTS=$V6_VOLUME/Toolbox/scripts
FAILED=0

v6_check_file() {
    if [ -s "$1" ]; then
        v6_say "OK      $1"
    else
        v6_say "MISSING $1"
        FAILED=1
    fi
}

v6_say "CarPlay V6 read-only installation preflight"
v6_say "1/4 Firmware and package"
train=${CARPLAY_V6_TEST_TRAIN:-}
if [ -z "$train" ]; then
    for f in /net/rcc/dev/shmem/version.txt /dev/shmem/version.txt /net/mmx/dev/shmem/version.txt; do
        [ -r "$f" ] || continue
        train=$(sed -n '/Current train/p' "$f" 2>/dev/null | head -n 1)
        [ -n "$train" ] && break
    done
fi
v6_say "Firmware: ${train:-UNAVAILABLE}"
case "$train" in
    *AUG22*) ;;
    *) v6_say "FAIL    expected AUG22 firmware"; FAILED=1 ;;
esac

for f in \
    "$SCRIPTS/carplay_v6_install.sh" \
    "$SCRIPTS/carplay_mode.sh" \
    "$SCRIPTS/carplay_v6_restore_engine.sh" \
    "$SCRIPTS/carplay_v6_rescue.sh" \
    "$SCRIPTS/altscreen_cfg_ui.sh" \
    "$SCRIPTS/carplay_rgi_manifest_ui.sh" \
    "$SCRIPTS/carplay_startup_logo_ui.sh" \
    "$V6_VOLUME/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-cupra-sq5" \
    "$V6_VOLUME/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-no-logo" \
    "$V6_VOLUME/Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar" \
    "$V6_VOLUME/Toolbox/apps/carplay-rgi/carplay_hook.jar" \
    "$V6_VOLUME/Toolbox/apps/mmi-mirror/carplay_hook-unified.jar" \
    "$V6_VOLUME/Toolbox/apps/mmi-mirror/mmi-mirror-display"; do
    v6_check_file "$f"
done

v6_say "2/4 HMI JAR identity"
hmi_jar=$V6_VOLUME/Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar
hmi_info=$V6_VOLUME/Toolbox/carplay_alt_screen/hmi/BUILD_INFO.txt
want_size=$(sed -n 's/^jar_size=//p' "$hmi_info" 2>/dev/null)
want_cksum=$(sed -n 's/^jar_cksum=//p' "$hmi_info" 2>/dev/null)
actual_size=$(wc -c < "$hmi_jar" 2>/dev/null | awk '{print $1+0}')
actual_cksum=$(cksum < "$hmi_jar" 2>/dev/null | awk '{print $1}')
v6_say "AltScreen JAR size: $actual_size expected: ${want_size:-missing}"
v6_say "AltScreen JAR cksum: $actual_cksum expected: ${want_cksum:-missing}"
[ -n "$want_size" ] && [ "$actual_size" = "$want_size" ] || FAILED=1
[ -n "$want_cksum" ] && [ "$actual_cksum" = "$want_cksum" ] || FAILED=1

mirror_info=$V6_VOLUME/Toolbox/apps/mmi-mirror/V2.2-ARTIFACT-READY
mirror_jar=$V6_VOLUME/Toolbox/apps/mmi-mirror/carplay_hook-unified.jar
want_mirror_size=$(sed -n 's/^UnifiedJarSize=//p' "$mirror_info" 2>/dev/null)
actual_mirror_size=$(wc -c < "$mirror_jar" 2>/dev/null | awk '{print $1+0}')
v6_say "Mirror JAR size: $actual_mirror_size expected: ${want_mirror_size:-missing}"
[ -n "$want_mirror_size" ] && [ "$actual_mirror_size" = "$want_mirror_size" ] || FAILED=1

v6_say "3/4 Transactions and factory backup"
if [ -e "$SD/install-transaction/active" ] || [ -e "$SD/restore-transaction/active" ]; then
    v6_say "FAIL    an install/restore transaction is active"
    FAILED=1
else
    v6_say "OK      no active install/restore transaction"
fi
if [ -f "$SD/backup/original/COMPLETE" ]; then
    v6_say "OK      existing factory backup is complete"
else
    v6_say "INFO    no factory backup yet; it is created before production writes"
fi

v6_say "4/4 Recovery readiness"
[ -f "$SCRIPTS/carplay_v6_restore_engine.sh" ] &&
[ -f "$SCRIPTS/carplay_v6_rescue.sh" ] &&
    v6_say "OK      automatic rollback and double-press UNINSTALL/RESTORE are present" ||
    { v6_say "FAIL    recovery scripts are incomplete"; FAILED=1; }
if [ -f "$SD/UNINSTALL" ]; then
    v6_say "OK      normal UNINSTALL token is present"
else
    v6_say "INFO    legacy UNINSTALL token absent; two-press restore remains available"
fi

if [ "$FAILED" = 0 ]; then
    v6_summary verification PASS
    V6_REBOOT_OVERRIDE=NO
    v6_result SUCCESS "Vehicle preflight passed. No production files were changed."
    exit 0
fi

v6_summary verification FAILED
V6_REBOOT_OVERRIDE=NO
v6_result FAILED "Vehicle preflight found a blocking problem. Do not install until the listed items are corrected."
exit 1
