#!/bin/sh
# CarPlay V6 mode manager.
#
# CarPlay direct display (AltScreen) and MMI Mirror share the same HMI JAR,
# CarPlay preload configuration and cluster display.  They therefore cannot run
# at the same time.  This script snapshots each installed mode and restores the
# selected mode after a reboot.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/armle/scripts:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/sbin:/mnt/app/armle/usr/bin:/mnt/app/armle/usr/sbin:/eso/bin:/eso/bin/apps
export PATH

if [ "${CARPLAY_MODE_IGNORE_TERM:-0}" = 1 ]; then
    trap '' 1 2 15
fi

CPV6_TESTING=${CARPLAY_MODE_TESTING:-0}
CPV6_ROOT=${CARPLAY_MODE_ROOT:-}
CPV6_VOLUME=${CARPLAY_MODE_VOLUME:-}

if [ "$CPV6_TESTING" = 1 ]; then
    case "$CPV6_ROOT" in /tmp/*|/var/tmp/*) ;; *)
        echo "FAILED: CARPLAY_MODE_ROOT must be under /tmp or /var/tmp in test mode" >&2
        exit 2
        ;;
    esac
    case "$CPV6_VOLUME" in /tmp/*|/var/tmp/*) ;; *)
        echo "FAILED: CARPLAY_MODE_VOLUME must be under /tmp or /var/tmp in test mode" >&2
        exit 2
        ;;
    esac
else
    for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
        if [ -d "$candidate/Toolbox" ]; then
            CPV6_VOLUME=$candidate
            break
        fi
    done
fi

CPV6_STORE=${CARPLAY_MODE_STORE:-$CPV6_ROOT/mnt/app/root/carplay-mode}
CPV6_PENDING=${CARPLAY_MODE_PENDING:-$CPV6_ROOT/tmp/.carplay_mode.pending}
CPV6_JAR=$CPV6_ROOT/mnt/app/eso/hmi/lsd/jars/carplay_hook.jar
CPV6_SI=$CPV6_ROOT/mnt/system/etc/eso/production/smartphone_integrator.json
CPV6_DIO=$CPV6_ROOT/mnt/system/etc/eso/production/dio_manager.json
CPV6_HOOKS=$CPV6_ROOT/mnt/app/root/hooks
CPV6_ALT=$CPV6_ROOT/mnt/app/root/carplay-altscreen
CPV6_MIRROR=$CPV6_ROOT/mnt/app/root/mmi-mirror
CPV6_ALT_MARKER=$CPV6_ALT/state/basevideo3.enabled
CPV6_MIRROR_MARKER=$CPV6_ROOT/eso/hmi/engdefs/scripts/mqb/.mmi_mirror_autostart
CPV6_SELECTED=$CPV6_STORE/selected

cpv6_ensure_dirs() {
    for cpv6_dir in "$@"; do
        [ -d "$cpv6_dir" ] && continue
        mkdir -p "$cpv6_dir" || return 1
    done
    return 0
}

cpv6_probe_write() {
    cpv6_probe_dir=$1
    [ -d "$cpv6_probe_dir" ] || return 1
    cpv6_probe_file=$cpv6_probe_dir/.carplay-v6-write-test
    rm -f "$cpv6_probe_file" 2>/dev/null || true
    if ( printf '' > "$cpv6_probe_file" ) 2>/dev/null; then
        rm -f "$cpv6_probe_file" 2>/dev/null || true
        return 0
    fi
    return 1
}

cpv6_mount_rw() {
    [ "$CPV6_TESTING" = 1 ] && return 0
    cpv6_app_probe=$CPV6_ROOT/mnt/app/root
    cpv6_system_probe=$CPV6_ROOT/mnt/system/etc/eso/production

    # QNX can report a successful remount even when the filesystem remains
    # read-only. Verify both mounts with a real write before changing files.
    cpv6_probe_write "$cpv6_app_probe" ||
        mount -uw /mnt/app >/dev/null 2>&1 || true
    if ! cpv6_probe_write "$cpv6_app_probe"; then
        mount -ur /mnt/app >/dev/null 2>&1 || true
        mount -uw /mnt/app >/dev/null 2>&1 || true
    fi
    if ! cpv6_probe_write "$cpv6_app_probe"; then
        echo "APP_MOUNT_RW=FAIL path=/mnt/app"
        cpv6_mount_ro
        return 1
    fi

    cpv6_probe_write "$cpv6_system_probe" ||
        mount -uw /mnt/system >/dev/null 2>&1 || true
    if ! cpv6_probe_write "$cpv6_system_probe"; then
        echo "SYSTEM_MOUNT_RW=FAIL path=/mnt/system"
        cpv6_mount_ro
        return 1
    fi
    echo "APP_MOUNT_RW=PASS path=/mnt/app"
    echo "SYSTEM_MOUNT_RW=PASS path=/mnt/system"
    return 0
}

cpv6_mount_ro() {
    [ "$CPV6_TESTING" = 1 ] && return 0
    rm -f "$CPV6_ROOT/mnt/app/root/.carplay-v6-write-test" \
          "$CPV6_ROOT/mnt/system/etc/eso/production/.carplay-v6-write-test" \
          2>/dev/null || true
    mount -ur /mnt/app 2>/dev/null || true
    mount -ur /mnt/system 2>/dev/null || true
    return 0
}

cpv6_mode_dir() {
    printf '%s/modes/%s\n' "$CPV6_STORE" "$1"
}

cpv6_file_for_name() {
    case "$1" in
        carplay_hook.jar) printf '%s\n' "$CPV6_JAR" ;;
        smartphone_integrator.json) printf '%s\n' "$CPV6_SI" ;;
        dio_manager.json) printf '%s\n' "$CPV6_DIO" ;;
        maneuver_render) printf '%s\n' "$CPV6_HOOKS/maneuver_render" ;;
        libcarplay_hook.so) printf '%s\n' "$CPV6_HOOKS/libcarplay_hook.so" ;;
        flag_atlas.rgba) printf '%s\n' "$CPV6_HOOKS/flag_atlas.rgba" ;;
        *) return 1 ;;
    esac
}

cpv6_mode_for_name() {
    case "$1" in
        carplay_hook.jar|smartphone_integrator.json|dio_manager.json) echo 644 ;;
        maneuver_render|libcarplay_hook.so) echo 755 ;;
        flag_atlas.rgba) echo 644 ;;
        *) return 1 ;;
    esac
}

cpv6_snapshot_file() {
    cpv6_sf_name=$1
    cpv6_sf_dir=$2
    cpv6_sf_src=$(cpv6_file_for_name "$cpv6_sf_name") || return 1
    cpv6_sf_dst=$cpv6_sf_dir/files/$cpv6_sf_name
    rm -f "$cpv6_sf_dst.present" "$cpv6_sf_dst.absent" "$cpv6_sf_dir/meta/$cpv6_sf_name.cksum" 2>/dev/null || true
    if [ -f "$cpv6_sf_src" ]; then
        cp "$cpv6_sf_src" "$cpv6_sf_dst" || return 1
        cksum < "$cpv6_sf_dst" > "$cpv6_sf_dir/meta/$cpv6_sf_name.cksum" || return 1
        touch "$cpv6_sf_dst.present" || return 1
    else
        rm -f "$cpv6_sf_dst" 2>/dev/null || true
        touch "$cpv6_sf_dst.absent" || return 1
    fi
    return 0
}

cpv6_snapshot_kind() {
    cpv6_sk_dir=$1
    cpv6_sk_name=$2
    cpv6_sk_p=0
    cpv6_sk_a=0
    [ ! -f "$cpv6_sk_dir/files/$cpv6_sk_name.present" ] || cpv6_sk_p=1
    [ ! -f "$cpv6_sk_dir/files/$cpv6_sk_name.absent" ] || cpv6_sk_a=1
    [ $((cpv6_sk_p + cpv6_sk_a)) -eq 1 ] || return 1
    [ "$cpv6_sk_p" = 1 ] && echo present || echo absent
}

cpv6_validate_mode() {
    cpv6_vm_mode=$1
    cpv6_vm_dir=$(cpv6_mode_dir "$cpv6_vm_mode")
    [ -f "$cpv6_vm_dir/COMPLETE" ] || return 1
    for cpv6_vm_name in carplay_hook.jar smartphone_integrator.json dio_manager.json maneuver_render libcarplay_hook.so flag_atlas.rgba; do
        cpv6_vm_kind=$(cpv6_snapshot_kind "$cpv6_vm_dir" "$cpv6_vm_name") || return 1
        if [ "$cpv6_vm_kind" = present ]; then
            [ -f "$cpv6_vm_dir/files/$cpv6_vm_name" ] || return 1
            cpv6_vm_sum=$(cksum < "$cpv6_vm_dir/files/$cpv6_vm_name") || return 1
            cpv6_vm_want=$(cat "$cpv6_vm_dir/meta/$cpv6_vm_name.cksum" 2>/dev/null) || return 1
            [ "$cpv6_vm_sum" = "$cpv6_vm_want" ] || return 1
        fi
    done
    return 0
}

cpv6_restore_file() {
    cpv6_rf_name=$1
    cpv6_rf_dir=$2
    cpv6_rf_dst=$(cpv6_file_for_name "$cpv6_rf_name") || return 1
    cpv6_rf_mode=$(cpv6_mode_for_name "$cpv6_rf_name") || return 1
    cpv6_rf_kind=$(cpv6_snapshot_kind "$cpv6_rf_dir" "$cpv6_rf_name") || return 1
    cpv6_ensure_dirs "$(dirname -- "$cpv6_rf_dst")" || return 1
    if [ "$cpv6_rf_kind" = absent ]; then
        rm -f "$cpv6_rf_dst" || return 1
        return 0
    fi
    cpv6_rf_src=$cpv6_rf_dir/files/$cpv6_rf_name
    cpv6_rf_tmp=$cpv6_rf_dst.carplay-v6.tmp
    rm -f "$cpv6_rf_tmp" 2>/dev/null || true
    cp "$cpv6_rf_src" "$cpv6_rf_tmp" || return 1
    chmod "$cpv6_rf_mode" "$cpv6_rf_tmp" || return 1
    [ "$(cksum < "$cpv6_rf_src")" = "$(cksum < "$cpv6_rf_tmp")" ] || return 1
    mv "$cpv6_rf_tmp" "$cpv6_rf_dst" || return 1
    return 0
}

cpv6_file_matches_mode() {
    cpv6_fm_mode=$1
    cpv6_fm_name=$2
    cpv6_fm_dir=$(cpv6_mode_dir "$cpv6_fm_mode")
    cpv6_fm_dst=$(cpv6_file_for_name "$cpv6_fm_name") || return 1
    cpv6_fm_kind=$(cpv6_snapshot_kind "$cpv6_fm_dir" "$cpv6_fm_name") || return 1
    if [ "$cpv6_fm_kind" = absent ]; then
        [ ! -e "$cpv6_fm_dst" ]
        return
    fi
    [ -f "$cpv6_fm_dst" ] || return 1
    [ "$(cksum < "$cpv6_fm_dst")" = "$(cat "$cpv6_fm_dir/meta/$cpv6_fm_name.cksum")" ]
}

cpv6_mode_matches() {
    for cpv6_mm_name in carplay_hook.jar smartphone_integrator.json dio_manager.json maneuver_render libcarplay_hook.so flag_atlas.rgba; do
        cpv6_file_matches_mode "$1" "$cpv6_mm_name" || return 1
    done
    return 0
}

cpv6_stop_all() {
    [ -x "$CPV6_ALT/bin/mirror/stop_vehicle.sh" ] &&
        /bin/sh "$CPV6_ALT/bin/mirror/stop_vehicle.sh" >/dev/null 2>&1 || true
    if [ -n "$CPV6_VOLUME" ] && [ -f "$CPV6_VOLUME/Toolbox/scripts/stop_mmi_mirror_toolbox.sh" ]; then
        /bin/sh "$CPV6_VOLUME/Toolbox/scripts/stop_mmi_mirror_toolbox.sh" >/dev/null 2>&1 || true
    fi
    if [ "$CPV6_TESTING" != 1 ] && command -v slay >/dev/null 2>&1; then
        slay -f -v mmi-mirror-display >/dev/null 2>&1 || true
    fi
    rm -f "$CPV6_ROOT/tmp/mmi-altscreen-active" \
          "$CPV6_ROOT/tmp/mmi-altscreen-basevideo.ready" \
          "$CPV6_ROOT/tmp/mmi-mirror-active" \
          "$CPV6_ROOT/tmp/mmi-mirror-basevideo.ready" \
          "$CPV6_ROOT/tmp/mmi-mirror-stage1.pid" 2>/dev/null || true
    return 0
}

cpv6_usage() {
    cat <<'USAGE'
usage: carplay_mode.sh snapshot <alt|mirror>
       carplay_mode.sh apply <alt|mirror>
       carplay_mode.sh status
       carplay_mode.sh stop-all

  alt    CarPlay direct display / AltScreen
  mirror MMI Mirror
USAGE
}

CPV6_ACTION=${1:-status}
case "$CPV6_ACTION" in
    snapshot)
        CPV6_MODE=${2:-}
        case "$CPV6_MODE" in alt|mirror) ;; *) cpv6_usage >&2; exit 2 ;; esac
        [ -s "$CPV6_JAR" ] || { echo "FAILED: HMI JAR is missing: $CPV6_JAR"; exit 1; }
        [ -s "$CPV6_SI" ] || { echo "FAILED: smartphone_integrator.json is missing"; exit 1; }
        [ -s "$CPV6_DIO" ] || { echo "FAILED: dio_manager.json is missing"; exit 1; }
        cpv6_mount_rw || { echo "FAILED: cannot make persistent storage writable"; exit 1; }
        CPV6_DIR=$(cpv6_mode_dir "$CPV6_MODE")
        if ! cpv6_ensure_dirs "$CPV6_DIR/files" "$CPV6_DIR/meta"; then
            cpv6_mount_ro
            echo "FAILED: cannot create mode snapshot directory: $CPV6_DIR"
            exit 1
        fi
        rm -f "$CPV6_DIR/COMPLETE"
        for CPV6_NAME in carplay_hook.jar smartphone_integrator.json dio_manager.json maneuver_render libcarplay_hook.so flag_atlas.rgba; do
            cpv6_snapshot_file "$CPV6_NAME" "$CPV6_DIR" || {
                cpv6_mount_ro
                echo "FAILED: cannot snapshot $CPV6_NAME"
                exit 1
            }
        done
        if ! printf '%s\n' "$CPV6_MODE" > "$CPV6_DIR/MODE"; then
            cpv6_mount_ro
            echo "FAILED: cannot write mode metadata"
            exit 1
        fi
        date > "$CPV6_DIR/CREATED_AT" 2>/dev/null || true
        sync >/dev/null 2>&1 || true
        if ! touch "$CPV6_DIR/COMPLETE"; then
            cpv6_mount_ro
            echo "FAILED: cannot complete mode snapshot"
            exit 1
        fi
        cpv6_mount_ro
        cpv6_validate_mode "$CPV6_MODE" || {
            rm -f "$CPV6_DIR/COMPLETE" 2>/dev/null || true
            echo "FAILED: snapshot verification failed"
            exit 1
        }
        echo "MODE_SNAPSHOT=PASS mode=$CPV6_MODE path=$CPV6_DIR"
        ;;
    apply)
        CPV6_MODE=${2:-}
        case "$CPV6_MODE" in alt|mirror) ;; *) cpv6_usage >&2; exit 2 ;; esac
        CPV6_HOT_MODE=
        for cpv6_hot_candidate in \
            /eso/hmi/engdefs/scripts/mqb/carplay_hot_mode.sh \
            /mnt/app/eso/hmi/engdefs/scripts/mqb/carplay_hot_mode.sh \
            "$CPV6_VOLUME/Toolbox/scripts/carplay_hot_mode.sh"; do
            [ -n "$cpv6_hot_candidate" ] && [ -s "$cpv6_hot_candidate" ] || continue
            CPV6_HOT_MODE=$cpv6_hot_candidate
            break
        done
        if [ "${CARPLAY_MODE_FORCE_FULL:-0}" != 1 ] &&
           [ -s "$CPV6_HOT_MODE" ] && [ -f "$CPV6_STORE/HOT_MODE_ENABLED" ]; then
            exec env \
                CARPLAY_HOT_MODE_TESTING="$CPV6_TESTING" \
                CARPLAY_HOT_MODE_ROOT="$CPV6_ROOT" \
                CARPLAY_HOT_MODE_STORE="$CPV6_STORE" \
                /bin/sh "$CPV6_HOT_MODE" switch "$CPV6_MODE"
        fi
        cpv6_validate_mode "$CPV6_MODE" || {
            echo "FAILED: mode snapshot is missing or damaged: $CPV6_MODE"
            echo "Run INSTALL both modes again before switching."
            exit 1
        }
        CPV6_DIR=$(cpv6_mode_dir "$CPV6_MODE")
        echo "Switching to $CPV6_MODE; the current display will be stopped."
        cpv6_stop_all
        cpv6_mount_rw || { echo "FAILED: cannot make persistent storage writable"; exit 1; }
        for CPV6_NAME in carplay_hook.jar smartphone_integrator.json dio_manager.json maneuver_render libcarplay_hook.so flag_atlas.rgba; do
            cpv6_restore_file "$CPV6_NAME" "$CPV6_DIR" || {
                cpv6_mount_ro
                echo "FAILED: cannot restore $CPV6_NAME"
                exit 1
            }
        done
        cpv6_ensure_dirs "$CPV6_ALT/state" "$CPV6_MIRROR" \
            "$(dirname -- "$CPV6_MIRROR_MARKER")" "$CPV6_STORE" \
            "$(dirname -- "$CPV6_PENDING")" || exit 1
        if [ "$CPV6_MODE" = alt ]; then
            touch "$CPV6_ALT_MARKER" || exit 1
            rm -f "$CPV6_MIRROR_MARKER" 2>/dev/null || true
        else
            rm -f "$CPV6_ALT_MARKER" 2>/dev/null || true
            touch "$CPV6_MIRROR_MARKER" || exit 1
        fi
        printf '%s\n' "$CPV6_MODE" > "$CPV6_SELECTED" || exit 1
        printf '%s\n' "$CPV6_MODE" > "$CPV6_PENDING" || exit 1
        sync >/dev/null 2>&1 || true
        cpv6_mount_ro
        echo "MODE_SELECTED=$CPV6_MODE"
        echo "MODE_APPLY=PASS reboot_required=YES"
        echo "The selected mode is written to persistent storage and takes effect after a full reboot."
        ;;
    status)
        CPV6_SELECTED_VALUE=$(cat "$CPV6_SELECTED" 2>/dev/null || true)
        if [ -z "$CPV6_SELECTED_VALUE" ]; then
            if [ -f "$CPV6_MIRROR_MARKER" ]; then
                CPV6_SELECTED_VALUE=mirror
            elif [ -f "$CPV6_ALT_MARKER" ]; then
                CPV6_SELECTED_VALUE=alt
            else
                CPV6_SELECTED_VALUE=unknown
            fi
        fi
        CPV6_EFFECTIVE=unknown
        for CPV6_CHECK in alt mirror; do
            if cpv6_validate_mode "$CPV6_CHECK" >/dev/null 2>&1 &&
               cpv6_mode_matches "$CPV6_CHECK" >/dev/null 2>&1; then
                CPV6_EFFECTIVE=$CPV6_CHECK
                break
            fi
        done
        CPV6_PENDING_VALUE=$(cat "$CPV6_PENDING" 2>/dev/null || true)
        echo "========== CarPlay V6 mode =========="
        echo "selected  : $CPV6_SELECTED_VALUE"
        if [ -n "$CPV6_PENDING_VALUE" ]; then
            echo "in effect : NOT YET - switch to $CPV6_PENDING_VALUE is waiting for a reboot"
        else
            echo "in effect : $CPV6_EFFECTIVE"
        fi
        [ -f "$CPV6_ALT/state/INSTALLED" ] && echo "alt files : INSTALLED" || echo "alt files : not installed"
        [ -x "$CPV6_MIRROR/mmi-mirror-display" ] && echo "mirror    : INSTALLED" || echo "mirror    : not installed"
        [ -f "$CPV6_ALT_MARKER" ] && echo "alt boot  : ON" || echo "alt boot  : off"
        [ -f "$CPV6_MIRROR_MARKER" ] && echo "mirror boot: ON" || echo "mirror boot: off"
        [ -s "$CPV6_JAR" ] && echo "HMI JAR   : $(wc -c < "$CPV6_JAR" | awk '{print $1 + 0}') bytes" || echo "HMI JAR   : missing"
        echo "store     : $CPV6_STORE"
        ;;
    stop-all)
        cpv6_stop_all
        echo "STOP_ALL=PASS"
        ;;
    *)
        cpv6_usage >&2
        exit 2
        ;;
esac
