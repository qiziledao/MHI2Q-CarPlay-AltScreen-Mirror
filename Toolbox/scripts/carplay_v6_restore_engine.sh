#!/bin/sh
# CarPlay V6 factory restore engine.
#
# Used by both the guarded uninstall entry and the green-menu RESCUE entry.
# It deliberately continues after individual component uninstall failures:
# the trusted V4 original backup is the final authority.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/armle/scripts:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/sbin:/mnt/app/armle/usr/bin:/mnt/app/armle/usr/sbin:/eso/bin:/eso/bin/apps
export PATH

V6_RESTORE_VOLUME=${V6_VOLUME:-}
if [ -z "$V6_RESTORE_VOLUME" ]; then
    for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
        if [ -d "$candidate/Toolbox" ]; then
            V6_RESTORE_VOLUME=$candidate
            break
        fi
    done
fi
if [ -z "$V6_RESTORE_VOLUME" ]; then
    echo "RESULT: FAILED - no Toolbox SD card found."
    echo "The original backup is stored on the V6 SD card, so recovery needs that card."
    exit 1
fi

V6_VOLUME=$V6_RESTORE_VOLUME
. "$V6_VOLUME/Toolbox/scripts/carplay_v6_common.sh"
v6_begin_log restore || exit 1

# Once factory restoration starts, finish it even if GEM repeatedly cancels or
# times out the original installer. Ignored dispositions also pass to child
# commands, preventing a half-run component cleanup.
trap '' 1 2 15
v6_summary recovery_signal_policy IGNORE

V6_DEVICE_ROOT=${CARPLAY_V6_RESTORE_ROOT:-}
case "$V6_DEVICE_ROOT" in
    "") ;;
    /tmp/*|/var/tmp/*) ;;
    *)
        v6_result REFUSED "Invalid CARPLAY_V6_RESTORE_ROOT. No files were changed."
        exit 2
        ;;
esac

v6p() { printf '%s%s\n' "$V6_DEVICE_ROOT" "$1"; }
v6_mount_rw() {
    [ -n "$V6_DEVICE_ROOT" ] && return 0
    mount -uw /mnt/app 2>/dev/null || return 1
    mount -uw /mnt/system 2>/dev/null || return 1
    return 0
}
v6_mount_ro() {
    [ -n "$V6_DEVICE_ROOT" ] && return 0
    mount -ur /mnt/app 2>/dev/null || true
    mount -ur /mnt/system 2>/dev/null || true
    return 0
}

SD=$V6_VOLUME/MMI-Cockpit-Carplay
BACKUP=$SD/backup/original
BACKUP_FILES=$BACKUP/files
STATE=$SD/state
SCRIPTS=$V6_VOLUME/Toolbox/scripts
JAR=$(v6p /mnt/app/eso/hmi/lsd/jars/carplay_hook.jar)
SI=$(v6p /mnt/system/etc/eso/production/smartphone_integrator.json)
DIO=$(v6p /mnt/system/etc/eso/production/dio_manager.json)
STARTUP=$(v6p /mnt/system/etc/boot/startup.sh)
ALT=$(v6p /mnt/app/root/carplay-altscreen)
MIRROR=$(v6p /mnt/app/root/mmi-mirror)
MODE=$(v6p /mnt/app/root/carplay-mode)
HOOKS=$(v6p /mnt/app/root/hooks)
MMI_MARKER=$(v6p /eso/hmi/engdefs/scripts/mqb/.mmi_mirror_autostart)

v6_summary version 6.1
v6_summary reason "${V6_RESTORE_REASON:-operator_request}"
v6_summary volume "$V6_VOLUME"
v6_summary backup "$BACKUP"

v6_restore_say() { v6_say "$@"; }

v6_has_any_v6_state() {
    [ -d "$BACKUP" ] && return 0
    [ -e "$JAR" ] && return 0
    [ -d "$ALT" ] && return 0
    [ -d "$MIRROR" ] && return 0
    [ -d "$MODE" ] && return 0
    [ -e "$HOOKS/libcarplay_hook.so" ] && return 0
    [ -e "$HOOKS/maneuver_render" ] && return 0
    [ -e "$MMI_MARKER" ] && return 0
    [ -f "$SI" ] && grep -q -E 'libcarplay_altscreen\.so|libcarplay_hook\.so' "$SI" 2>/dev/null && return 0
    [ -f "$STARTUP" ] && grep -q -E 'ALT111 BASEVIDEO3 AUTOSTART|MMI MIRROR V2.2 AUTOSTART' "$STARTUP" 2>/dev/null && return 0
    return 1
}

if ! v6_has_any_v6_state; then
    v6_summary verification PASS
    v6_summary no_v6_state found
    V6_REBOOT_OVERRIDE=NO
    v6_result SUCCESS "No CarPlay V6 production state was found. Nothing needed restoration."
    exit 0
fi

v6_safe_rm_file() {
    [ -e "$1" ] || return 0
    rm -f "$1" || return 1
}

v6_copy_verified() {
    v6_cp_src=$1
    v6_cp_dst=$2
    v6_cp_mode=$3
    v6_ensure_dirs "$(dirname -- "$v6_cp_dst")" || return 1
    v6_cp_tmp=$v6_cp_dst.carplay-v6.restore.tmp
    rm -f "$v6_cp_tmp" 2>/dev/null || true
    cp "$v6_cp_src" "$v6_cp_tmp" || return 1
    chmod "$v6_cp_mode" "$v6_cp_tmp" || return 1
    [ "$(cksum < "$v6_cp_src")" = "$(cksum < "$v6_cp_tmp")" ] || return 1
    mv "$v6_cp_tmp" "$v6_cp_dst" || return 1
    return 0
}

v6_files_key() {
    v6_fk_rest=$1
    v6_fk_out=
    while :; do
        case "$v6_fk_rest" in
            */*)
                v6_fk_out="$v6_fk_out${v6_fk_rest%%/*}_"
                v6_fk_rest=${v6_fk_rest#*/}
                ;;
            *)
                v6_fk_out="$v6_fk_out$v6_fk_rest"
                break
                ;;
        esac
    done
    printf '%s\n' "$v6_fk_out"
}

v6_restore_manifest_files() {
    [ -f "$BACKUP/manifest.txt" ] || return 1
    while IFS= read -r v6_manifest_rel; do
        case "$v6_manifest_rel" in ""|\#*) continue ;; /*) ;; *) return 1 ;; esac
        v6_manifest_member=$BACKUP_FILES/$(v6_files_key "$v6_manifest_rel")
        [ -s "$v6_manifest_member" ] || return 1
        [ -f "$v6_manifest_member.cksum" ] &&
            [ "$(cksum < "$v6_manifest_member")" = "$(cat "$v6_manifest_member.cksum")" ] || return 1
        v6_manifest_mode=755
        case "$v6_manifest_rel" in *.json) v6_manifest_mode=644 ;; esac
        v6_copy_verified "$v6_manifest_member" "$(v6p "$v6_manifest_rel")" "$v6_manifest_mode" || return 1
    done < "$BACKUP/manifest.txt"
    return 0
}

v6_restore_overlay_files() {
    [ -f "$BACKUP/overlay_dir.txt" ] || return 0
    v6_overlay_dir=$(cat "$BACKUP/overlay_dir.txt" 2>/dev/null) || return 1
    case "$v6_overlay_dir" in /mnt/app/root/lib-target|/mnt/app/root/lib-target/) ;; *) return 1 ;; esac
    while IFS= read -r v6_overlay_name; do
        [ -n "$v6_overlay_name" ] || continue
        case "$v6_overlay_name" in *[!A-Za-z0-9._-]*) return 1 ;; esac
        v6_overlay_src=$BACKUP_FILES/overlay_$v6_overlay_name
        [ -s "$v6_overlay_src" ] || return 1
        v6_copy_verified "$v6_overlay_src" "$(v6p "$v6_overlay_dir/$v6_overlay_name")" 755 || return 1
    done < "$BACKUP/overlay_present.txt"
    return 0
}

v6_restore_firewall_backup() {
    v6_fw_dir=$SD/backup/firewall-original
    [ -f "$v6_fw_dir/pf.conf" ] || return 0
    v6_fw_path=$(cat "$v6_fw_dir/path" 2>/dev/null) || return 1
    case "$v6_fw_path" in /mnt/system/etc/pf.conf|/etc/pf.conf) ;; *) return 1 ;; esac
    v6_copy_verified "$v6_fw_dir/pf.conf" "$(v6p "$v6_fw_path")" 644 || return 1
    v6_fw_variants=$SD/backup/firewall-variants-original
    if [ -f "$v6_fw_variants/list" ]; then
        while IFS= read -r v6_fw_name; do
            [ -n "$v6_fw_name" ] || continue
            case "$v6_fw_name" in *[!A-Za-z0-9._-]*) return 1 ;; esac
            [ -s "$v6_fw_variants/$v6_fw_name" ] || return 1
            v6_copy_verified "$v6_fw_variants/$v6_fw_name" "$(v6p "/mnt/system/etc/$v6_fw_name")" "$(cat "$v6_fw_variants/$v6_fw_name.mode" 2>/dev/null || echo 644)" || return 1
        done < "$v6_fw_variants/list"
    fi
    return 0
}

v6_restore_universal_backup() {
    v6_uni_dir=$SD/backup/universal-hook-original
    [ -f "$v6_uni_dir/present" ] || return 0
    v6_uni_present=$(cat "$v6_uni_dir/present" 2>/dev/null) || return 1
    v6_uni_path=$(cat "$v6_uni_dir/path" 2>/dev/null || echo /mnt/app/root/carplay-altscreen/lib/libcarplay_altscreen.so)
    case "$v6_uni_path" in
        /mnt/app/root/carplay-altscreen/lib/libcarplay_altscreen.so|/mnt/app/root/hooks/libcarplay_altscreen.so) ;;
        *) return 1 ;;
    esac
    if [ "$v6_uni_present" = 1 ]; then
        v6_copy_verified "$v6_uni_dir/libcarplay_altscreen.so" "$(v6p "$v6_uni_path")" 755 || return 1
    else
        rm -f "$(v6p "$v6_uni_path")" "$(v6p /mnt/app/root/hooks/libcarplay_altscreen.so)" || return 1
    fi
    return 0
}

v6_restore_original_pair() {
    [ -f "$BACKUP_FILES/_mnt_system_etc_eso_production_smartphone_integrator.json" ] || return 1
    [ -f "$BACKUP_FILES/_mnt_system_etc_eso_production_dio_manager.json" ] || return 1
    if [ -f "$BACKUP_FILES/_mnt_system_etc_eso_production_smartphone_integrator.json.cksum" ]; then
        [ "$(cksum < "$BACKUP_FILES/_mnt_system_etc_eso_production_smartphone_integrator.json")" = "$(cat "$BACKUP_FILES/_mnt_system_etc_eso_production_smartphone_integrator.json.cksum")" ] || return 1
    fi
    if [ -f "$BACKUP_FILES/_mnt_system_etc_eso_production_dio_manager.json.cksum" ]; then
        [ "$(cksum < "$BACKUP_FILES/_mnt_system_etc_eso_production_dio_manager.json")" = "$(cat "$BACKUP_FILES/_mnt_system_etc_eso_production_dio_manager.json.cksum")" ] || return 1
    fi
    v6_copy_verified "$BACKUP_FILES/_mnt_system_etc_eso_production_smartphone_integrator.json" "$SI" 644 || return 1
    v6_copy_verified "$BACKUP_FILES/_mnt_system_etc_eso_production_dio_manager.json" "$DIO" 644 || return 1
    v6_restore_manifest_files || return 1
    v6_restore_overlay_files || return 1
    v6_restore_firewall_backup || return 1
    v6_restore_universal_backup || return 1
    return 0
}

v6_strip_v6_boot_blocks() {
    v6_boot_input=$1
    v6_boot_output=$2
    awk '
      $0 == "# BEGIN ALT111 BASEVIDEO3 AUTOSTART" { skip=1; next }
      $0 == "# END ALT111 BASEVIDEO3 AUTOSTART" { skip=0; next }
      $0 == "# MMI MIRROR V2.2 AUTOSTART BEGIN" { skip=1; next }
      $0 == "# MMI MIRROR V2.2 AUTOSTART END" { skip=0; next }
      !skip { print }
    ' "$v6_boot_input" > "$v6_boot_output"
}

v6_clean_known_residue() {
    v6_residue_rc=0
    v6_mount_rw || v6_residue_rc=1

    # These are project-owned destinations. The V4 original backup is kept;
    # only runtime/state/configuration files are removed.
    v6_safe_rm_file "$JAR" || v6_residue_rc=1
    v6_safe_rm_file "$HOOKS/libcarplay_hook.so" || v6_residue_rc=1
    v6_safe_rm_file "$HOOKS/maneuver_render" || v6_residue_rc=1
    v6_safe_rm_file "$HOOKS/flag_atlas.rgba" || v6_residue_rc=1
    v6_safe_rm_file "$MMI_MARKER" || v6_residue_rc=1
    v6_safe_rm_file "$ALT/state/basevideo3.enabled" || v6_residue_rc=1
    rm -rf "$(v6p /mnt/app/root/.carplay-altscreen.new)" \
           "$(v6p /mnt/app/root/.carplay-altscreen.previous)" \
           "$(v6p /mnt/app/root/mmi-mirror.new)" \
           "$(v6p /mnt/app/root/mmi-mirror.rollback)" 2>/dev/null || v6_residue_rc=1
    rm -f "$JAR".carplay-*.tmp "$JAR".mmi-mirror.tmp "$JAR".mmi-mirror.rollback.tmp \
          "$HOOKS/maneuver_render".mmi-mirror.tmp "$HOOKS/maneuver_render".mmi-mirror.rollback.tmp \
          "$SI".v33-rgi.* "$DIO".v33-rgi.* "$SI".carplay-rgi.tmp "$DIO".carplay-rgi.tmp \
          "$STARTUP".carplay-v6.clean.* 2>/dev/null || true

    if [ -d "$MIRROR" ] &&
       { [ -f "$MIRROR/INSTALL_INFO.txt" ] && grep -q 'MMI Mirror' "$MIRROR/INSTALL_INFO.txt" 2>/dev/null ||
         [ -x "$MIRROR/mmi-mirror-display" ]; }; then
        rm -rf "$MIRROR" || v6_residue_rc=1
    fi
    if [ -d "$MODE" ]; then
        rm -rf "$MODE" || v6_residue_rc=1
    fi
    if [ -d "$ALT" ]; then
        # carplay-altscreen is project-owned. Remove it only after the original
        # configuration has been restored or as a final residue fallback.
        rm -rf "$ALT" || v6_residue_rc=1
    fi
    if [ -f "$SD/backup/universal-hook-original/present" ]; then
        v6_restore_universal_backup || v6_residue_rc=1
    fi
    rmdir "$HOOKS" 2>/dev/null || true

    rm -f /tmp/.carplay_mode.pending /tmp/.carplay_v6_rescue.armed \
          /tmp/mmi-altscreen-active /tmp/mmi-altscreen-basevideo.ready \
          /tmp/mmi-mirror-active /tmp/mmi-mirror-basevideo.ready \
          /tmp/mmi-mirror-stage1.pid 2>/dev/null || true
    sync >/dev/null 2>&1 || true
    v6_mount_ro
    return "$v6_residue_rc"
}

v6_clean_startup_fallback() {
    [ -f "$STARTUP" ] || return 0
    if ! grep -q -E 'ALT111 BASEVIDEO3 AUTOSTART|MMI MIRROR V2.2 AUTOSTART' "$STARTUP" 2>/dev/null; then
        return 0
    fi
    [ -n "$V6_DEVICE_ROOT" ] || mount -uw /mnt/system 2>/dev/null || return 1
    v6_startup_tmp=$STARTUP.carplay-v6.clean.$$
    v6_strip_v6_boot_blocks "$STARTUP" "$v6_startup_tmp" || {
        rm -f "$v6_startup_tmp" 2>/dev/null || true
        [ -n "$V6_DEVICE_ROOT" ] || mount -ur /mnt/system 2>/dev/null || true
        return 1
    }
    sh -n "$v6_startup_tmp" >/dev/null 2>&1 || {
        rm -f "$v6_startup_tmp" 2>/dev/null || true
        [ -n "$V6_DEVICE_ROOT" ] || mount -ur /mnt/system 2>/dev/null || true
        return 1
    }
    mv "$v6_startup_tmp" "$STARTUP" || {
        rm -f "$v6_startup_tmp" 2>/dev/null || true
        [ -n "$V6_DEVICE_ROOT" ] || mount -ur /mnt/system 2>/dev/null || true
        return 1
    }
    sync >/dev/null 2>&1 || true
    [ -n "$V6_DEVICE_ROOT" ] || mount -ur /mnt/system 2>/dev/null || true
    return 0
}

v6_verify_trusted_backup_files() {
    if [ -f "$BACKUP/manifest.txt" ]; then
        while IFS= read -r v6_verify_rel; do
            case "$v6_verify_rel" in ""|\#*) continue ;; /*) ;; *) return 1 ;; esac
            v6_verify_member=$BACKUP_FILES/$(v6_files_key "$v6_verify_rel")
            [ -f "$(v6p "$v6_verify_rel")" ] || return 1
            [ "$(cksum < "$v6_verify_member")" = "$(cksum < "$(v6p "$v6_verify_rel")")" ] || return 1
        done < "$BACKUP/manifest.txt"
    fi
    if [ -f "$BACKUP/overlay_dir.txt" ]; then
        v6_verify_overlay_dir=$(cat "$BACKUP/overlay_dir.txt" 2>/dev/null) || return 1
        while IFS= read -r v6_verify_overlay_name; do
            [ -n "$v6_verify_overlay_name" ] || continue
            [ "$(cksum < "$BACKUP_FILES/overlay_$v6_verify_overlay_name")" = "$(cksum < "$(v6p "$v6_verify_overlay_dir/$v6_verify_overlay_name")")" ] || return 1
        done < "$BACKUP/overlay_present.txt"
    fi
    v6_verify_fw=$SD/backup/firewall-original
    if [ -f "$v6_verify_fw/pf.conf" ]; then
        v6_verify_fw_path=$(cat "$v6_verify_fw/path" 2>/dev/null) || return 1
        [ "$(cksum < "$v6_verify_fw/pf.conf")" = "$(cksum < "$(v6p "$v6_verify_fw_path")")" ] || return 1
    fi
    v6_verify_uni=$SD/backup/universal-hook-original
    if [ -f "$v6_verify_uni/present" ]; then
        v6_verify_uni_present=$(cat "$v6_verify_uni/present" 2>/dev/null) || return 1
        v6_verify_uni_path=$(cat "$v6_verify_uni/path" 2>/dev/null || echo /mnt/app/root/carplay-altscreen/lib/libcarplay_altscreen.so)
        if [ "$v6_verify_uni_present" = 1 ]; then
            [ "$(cksum < "$v6_verify_uni/libcarplay_altscreen.so")" = "$(cksum < "$(v6p "$v6_verify_uni_path")")" ] || return 1
        else
            [ ! -e "$(v6p "$v6_verify_uni_path")" ] || return 1
        fi
    fi
    return 0
}

v6_verify_factory() {
    v6_verify_ok=1
    [ -f "$BACKUP_FILES/_mnt_system_etc_eso_production_smartphone_integrator.json" ] || v6_verify_ok=0
    [ -f "$BACKUP_FILES/_mnt_system_etc_eso_production_dio_manager.json" ] || v6_verify_ok=0
    if [ "$v6_verify_ok" = 1 ]; then
        [ "$(cksum < "$BACKUP_FILES/_mnt_system_etc_eso_production_smartphone_integrator.json")" = "$(cksum < "$SI")" ] || v6_verify_ok=0
        [ "$(cksum < "$BACKUP_FILES/_mnt_system_etc_eso_production_dio_manager.json")" = "$(cksum < "$DIO")" ] || v6_verify_ok=0
    fi
    [ ! -e "$JAR" ] || v6_verify_ok=0
    [ ! -e "$HOOKS/libcarplay_hook.so" ] || v6_verify_ok=0
    [ ! -e "$HOOKS/maneuver_render" ] || v6_verify_ok=0
    [ ! -e "$HOOKS/flag_atlas.rgba" ] || v6_verify_ok=0
    [ ! -e "$MODE" ] || v6_verify_ok=0
    [ ! -e "$MIRROR/mmi-mirror-display" ] || v6_verify_ok=0
    [ ! -e "$ALT/bin/mirror/stream_supervisor.sh" ] || v6_verify_ok=0
    [ ! -e "$MMI_MARKER" ] || v6_verify_ok=0
    [ ! -e "$ALT/state/basevideo3.enabled" ] || v6_verify_ok=0
    [ ! -e "$(v6p /mnt/app/root/.carplay-altscreen.new)" ] || v6_verify_ok=0
    [ ! -e "$(v6p /mnt/app/root/.carplay-altscreen.previous)" ] || v6_verify_ok=0
    [ ! -e "$(v6p /mnt/app/root/mmi-mirror.new)" ] || v6_verify_ok=0
    [ ! -e "$(v6p /mnt/app/root/mmi-mirror.rollback)" ] || v6_verify_ok=0
    v6_verify_trusted_backup_files || v6_verify_ok=0
    [ -f "$STARTUP" ] || v6_verify_ok=0
    if [ -f "$STARTUP" ]; then
        grep -q -E 'ALT111 BASEVIDEO3 AUTOSTART|MMI MIRROR V2.2 AUTOSTART' "$STARTUP" 2>/dev/null && v6_verify_ok=0
        sh -n "$STARTUP" >/dev/null 2>&1 || v6_verify_ok=0
    fi
    [ "$v6_verify_ok" = 1 ]
}

v6_has_rgi_backup() {
    for v6_rgi_backup in "$V6_VOLUME"/Backup/*/CarPlayRGI/smartphone_integrator.json; do
        [ -f "$v6_rgi_backup" ] && return 0
    done
    return 1
}

v6_restore_say "CarPlay V6 factory restore started."
v6_restore_say "Reason: ${V6_RESTORE_REASON:-operator_request}"
v6_restore_say "Trusted backup: $BACKUP"

v6_restore_say "1/7 Stop active display runtimes"
if [ "${V6_RESTORE_SKIP_COMPONENTS:-0}" = 1 ]; then
    v6_restore_say "Test mode: component-stop step skipped."
else
    v6_run stop_runtimes /bin/sh "$SCRIPTS/carplay_mode.sh" stop-all >/dev/null 2>&1 || true
fi

v6_restore_say "2/7 Disable MMI Mirror AutoStart"
if [ "${V6_RESTORE_SKIP_COMPONENTS:-0}" = 1 ]; then
    v6_restore_say "Test mode: component AutoStart step skipped."
elif [ -f "$SCRIPTS/autostart_mmi_mirror_off.sh" ]; then
    v6_run disable_mirror_autostart /bin/sh "$SCRIPTS/autostart_mmi_mirror_off.sh" || true
fi

v6_restore_say "3/7 Remove MMI Mirror if present"
if [ "${V6_RESTORE_SKIP_COMPONENTS:-0}" = 1 ]; then
    v6_restore_say "Test mode: component uninstallers skipped."
elif [ -d "$MIRROR" ] || [ -e "$JAR" ]; then
    v6_run uninstall_mmi_mirror /bin/sh "$SCRIPTS/uninstall_mmi_mirror.sh" || \
        v6_restore_say "MMI Mirror cleanup reported a warning; continuing to the trusted backup."
fi

v6_restore_say "4/7 Remove CarPlay RGI if present"
if [ "${V6_RESTORE_SKIP_COMPONENTS:-0}" = 1 ]; then
    v6_restore_say "Test mode: RGI uninstaller skipped."
elif [ -e "$HOOKS/libcarplay_hook.so" ] || [ -e "$HOOKS/maneuver_render" ] || v6_has_rgi_backup; then
    v6_run uninstall_carplay_rgi /bin/sh "$SCRIPTS/uninstall_carplay_rgi.sh" || \
        v6_restore_say "RGI cleanup reported a warning; continuing to the trusted backup."
fi

v6_restore_say "5/7 Restore the V4 trusted original transaction"
if [ "${V6_RESTORE_SKIP_COMPONENTS:-0}" = 1 ]; then
    V6_ALT_RESTORE_FAILED=1
    v6_restore_say "Test mode: V4 restore transaction skipped; fallback test enabled."
else
    v6_run alt_factory_restore env ALTS_OPLOG_CAPTURED=1 /bin/sh "$SCRIPTS/stop_mmi_cockpit_carplay_test.sh" || \
        V6_ALT_RESTORE_FAILED=1
fi

if [ "${V6_ALT_RESTORE_FAILED:-0}" = 1 ] || [ ! -f "$BACKUP/COMPLETE" ]; then
    v6_restore_say "6/7 Full AltScreen restore was unavailable or incomplete; applying trusted fallback"
    [ -n "$V6_DEVICE_ROOT" ] || mount -uw /mnt/system 2>/dev/null || true
    if v6_restore_original_pair; then
        v6_restore_say "Trusted original smartphone_integrator.json and dio_manager.json restored."
    else
        v6_restore_say "WARNING: trusted fallback configuration could not be restored."
        v6_summary fallback_config FAILED
    fi
    v6_clean_startup_fallback || v6_restore_say "WARNING: startup fallback cleanup reported a warning."
    sync >/dev/null 2>&1 || true
    [ -n "$V6_DEVICE_ROOT" ] || mount -ur /mnt/system 2>/dev/null || true
else
    v6_restore_say "6/7 Full AltScreen transaction restore completed"
fi

v6_restore_say "7/7 Remove remaining V6-owned runtime residue"
if ! v6_run clean_residue v6_clean_known_residue; then
    v6_restore_say "WARNING: some optional residue could not be removed."
fi

if v6_verify_factory; then
    v6_summary verification PASS
    v6_summary factory_config restored
    v6_summary runtime_files removed
    v6_summary startup_hooks removed
    v6_result SUCCESS "Factory CarPlay state verified. Reboot the head unit before using CarPlay."
    exit 0
fi

v6_summary verification FAILED
v6_restore_say "Residual check failed. Inspect the step logs before rebooting."
[ -f "$V6_LAST_STEP_LOG" ] && tail -n 40 "$V6_LAST_STEP_LOG" >&3
v6_result RECOVERY_REQUIRED "Factory restore did not fully verify. Do not repeatedly reinstall; collect logs and inspect RECOVERY.txt."
exit 1
