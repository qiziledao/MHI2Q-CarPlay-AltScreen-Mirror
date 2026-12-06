#!/bin/sh
# CarPlay V6 integrated installer.
#
# The two display runtimes replace the same HMI JAR and preload configuration,
# so the safe installation order is:
#   1. install the V4 direct-display runtime from a clean/known state;
#   2. snapshot that complete mode;
#   3. put back the trusted original CarPlay JSON files;
#   4. install CarPlay RGI and MMI Mirror;
#   5. snapshot MMI Mirror;
#   6. select the requested default mode.
#
# Every underlying installer remains transactional.  This top-level orchestration
# is resumable: rerunning it repeats the same order and reuses the trusted stock
# backup saved on the SD card.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/armle/scripts:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/sbin:/mnt/app/armle/usr/bin:/mnt/app/armle/usr/sbin:/eso/bin:/eso/bin/apps
export PATH

CPV6_PREFLIGHT_ONLY=${CARPLAY_V6_PREFLIGHT_ONLY:-0}
CPV6_DEFAULT_MODE=${1:-${CARPLAY_V6_DEFAULT_MODE:-alt}}
CPV6_BUILD_ID=6.2-stable
case "$CPV6_DEFAULT_MODE" in
    alt|mirror) ;;
    *)
        echo "usage: carplay_v6_install.sh [alt|mirror]"
        exit 2
        ;;
esac

CPV6_VOLUME=""
for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    if [ -d "$candidate/Toolbox" ]; then
        CPV6_VOLUME=$candidate
        break
    fi
done
if [ -z "$CPV6_VOLUME" ] && [ -n "${CARPLAY_V6_SD:-}" ]; then
    CPV6_VOLUME=$CARPLAY_V6_SD
fi

if [ -z "$CPV6_VOLUME" ] || [ ! -d "$CPV6_VOLUME/Toolbox" ]; then
    echo "=============================================="
    echo " RESULT: FAILED"
    echo " No SD card containing Toolbox/ was found."
    echo " Nothing was changed."
    echo "=============================================="
    exit 1
fi

CPV6_SCRIPTS=$CPV6_VOLUME/Toolbox/scripts
CPV6_SD=$CPV6_VOLUME/MMI-Cockpit-Carplay
CPV6_STATE=$CPV6_SD/state
CPV6_STORE=/mnt/app/root/carplay-mode
CPV6_ORIGINAL=$CPV6_SD/backup/original/files

cpv6_require() {
    [ -s "$1" ] || {
        echo "FAILED: package file missing or empty: $1"
        return 1
    }
}

cpv6_check_package() {
    CPV6_OK=0
    cpv6_require "$CPV6_SCRIPTS/altscreen_install.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/install_carplay_rgi.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/carplay_rgi_pack_copy.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/install_mmi_mirror.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/carplay_mode.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/altscreen_cfg_ui.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/carplay_apply_runtime.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/carplay_rgi_manifest_ui.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/carplay_startup_logo_ui.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/carplay_startup_voice_ui.sh" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-audi-neon" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-no-logo" || CPV6_OK=1
    for CPV6_VOICE in off sq5 custom; do
        cpv6_require "$CPV6_VOLUME/Toolbox/carplay_alt_screen/startup_voice/$CPV6_VOICE.audio" || CPV6_OK=1
    done
    cpv6_require "$CPV6_SCRIPTS/carplay_v6_common.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/carplay_v6_restore_engine.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/carplay_v6_rescue.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/autostart_mmi_mirror_off.sh" || CPV6_OK=1
    cpv6_require "$CPV6_SCRIPTS/stop_mmi_cockpit_carplay_test.sh" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/carplay_alt_screen/universal/libcarplay_altscreen.so" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/carplay_alt_screen/universal/libmmi_card_reload.so" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/apps/carplay-rgi/carplay_hook.jar" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/apps/carplay-rgi/maneuver_render" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/apps/mmi-mirror/carplay_hook-unified.jar" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/apps/mmi-mirror/mmi-mirror-display" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/apps/mmi-mirror/maneuver_render-rgi98" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/apps/mmi-mirror/scripts/start_mmi_mirror.sh" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/apps/mmi-mirror/scripts/mmi_mirror_zoom_watch.sh" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/apps/mmi-mirror/scripts/libmmi_live_zoom.so" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/apps/mmi-mirror/scripts/bounded_log.sh" || CPV6_OK=1
    cpv6_require "$CPV6_VOLUME/Toolbox/apps/mmi-mirror/scripts/restore_map.sh" || CPV6_OK=1
    [ "$CPV6_OK" = 0 ] || {
        echo "RESULT: FAILED - package incomplete"
        return 1
    }
    for CPV6_SHELL in \
        "$CPV6_SCRIPTS/altscreen_install.sh" \
        "$CPV6_SCRIPTS/install_carplay_rgi.sh" \
        "$CPV6_SCRIPTS/install_mmi_mirror.sh" \
        "$CPV6_SCRIPTS/autostart_mmi_mirror_on.sh" \
        "$CPV6_SCRIPTS/autostart_mmi_mirror_off.sh" \
        "$CPV6_SCRIPTS/carplay_mode.sh" \
        "$CPV6_SCRIPTS/altscreen_cfg_ui.sh" \
        "$CPV6_SCRIPTS/carplay_apply_runtime.sh" \
        "$CPV6_SCRIPTS/carplay_rgi_manifest_ui.sh" \
        "$CPV6_SCRIPTS/carplay_startup_logo_ui.sh" \
        "$CPV6_SCRIPTS/carplay_startup_voice_ui.sh" \
        "$CPV6_SCRIPTS/carplay_v6_common.sh" \
        "$CPV6_SCRIPTS/carplay_v6_restore_engine.sh" \
        "$CPV6_SCRIPTS/carplay_v6_rescue.sh" \
        "$CPV6_SCRIPTS/carplay_v6_center_map.sh" \
        "$CPV6_SCRIPTS/carplay_rgi_offset.sh" \
        "$CPV6_SCRIPTS/carplay_rgi_offset_install.sh" \
        "$CPV6_VOLUME/Toolbox/apps/mmi-mirror/scripts/start_mmi_mirror.sh" \
        "$CPV6_VOLUME/Toolbox/apps/mmi-mirror/scripts/mmi_mirror_zoom_watch.sh" \
        "$CPV6_SCRIPTS/stop_mmi_cockpit_carplay_test.sh"; do
        /bin/sh -n "$CPV6_SHELL" || {
            echo "RESULT: FAILED - shell syntax error: $CPV6_SHELL"
            return 1
        }
    done
    echo "PACKAGE_CHECK=PASS"
    echo "MIRROR_ZOOM_PAYLOAD=PASS patched_renderer=YES watcher=YES live_hook=YES unified_jar=YES"
}

cpv6_check_package || exit 1

if [ "$CPV6_PREFLIGHT_ONLY" = 1 ]; then
    echo "V6_INSTALL_PREFLIGHT=PASS default_mode=$CPV6_DEFAULT_MODE production_changed=NO"
    exit 0
fi

. "$CPV6_SCRIPTS/util_info.sh"
. "$CPV6_SCRIPTS/util_mountsd.sh"
[ -n "${VOLUME:-}" ] || {
    echo "RESULT: FAILED - util_mountsd.sh did not select the Toolbox SD card"
    exit 1
}
CPV6_VOLUME=$VOLUME
V6_VOLUME=$CPV6_VOLUME
. "$CPV6_SCRIPTS/carplay_v6_common.sh"
v6_begin_log install || exit 1
V6_STEP=preflight
V6_PRODUCTION_STARTED=0
V6_AUTO_ROLLBACK=${CARPLAY_V6_AUTO_ROLLBACK:-1}
V6_INSTALL_START=$(_v6_now)
V6_STEP_START=$V6_INSTALL_START

cpv6_step() {
    cpv6_now=$(_v6_now)
    if [ "${V6_STEP_START:-0}" -gt 0 ] && [ "$cpv6_now" -gt 0 ] && [ "$cpv6_now" -ge "$V6_STEP_START" ]; then
        v6_say "===== $1 (prev $((cpv6_now - V6_STEP_START))s) ====="
    else
        v6_say "===== $1 ====="
    fi
    V6_STEP_START=$cpv6_now
}

cpv6_fail() {
    # A GEM cancel/timeout can repeat SIGTERM while automatic recovery is
    # running. Ignore further termination requests so restoration can finish.
    trap '' 1 2 15
    cpv6_failure_reason=$1
    cpv6_failure_phase=$V6_STEP
    v6_summary failed_phase "$cpv6_failure_phase"
    v6_summary failed_reason "$cpv6_failure_reason"
    if [ -n "${V6_RESULT_FILE:-}" ]; then
        printf 'V6_INSTALL_OK=NO\n' >> "$V6_RESULT_FILE" 2>/dev/null || true
    fi
    if [ -n "${CPV6_STATE:-}" ] && [ -d "$CPV6_STATE" ]; then
        {
            echo "version=6.2"
            echo "build=$CPV6_BUILD_ID"
            echo "step=$cpv6_failure_phase"
            echo "default_mode=$CPV6_DEFAULT_MODE"
            printf 'V6_INSTALL_OK=NO phase=%s reason=%s\n' \
                "$cpv6_failure_phase" "$cpv6_failure_reason"
        } > "$CPV6_STATE/V6-INSTALL-STATE.txt" 2>/dev/null || true
        sync >/dev/null 2>&1 || true
    fi
    v6_say ""
    v6_say "INSTALL FAILED at phase: $cpv6_failure_phase"
    v6_say "Reason: $cpv6_failure_reason"
    v6_say "V6_INSTALL_OK=NO phase=$cpv6_failure_phase reason=$cpv6_failure_reason"
    cpv6_now=$(_v6_now)
    cpv6_elapsed=unknown
    [ "${V6_INSTALL_START:-0}" -gt 0 ] && [ "$cpv6_now" -ge "$V6_INSTALL_START" ] &&
        cpv6_elapsed=$((cpv6_now - V6_INSTALL_START))
    v6_say "Elapsed: ${cpv6_elapsed}s"
    v6_say "SAFE_ROLLBACK same SD card > Green Menu > MQBCoding > Customization > CarPlay V6 > UNINSTALL / RESTORE FACTORY (press twice)."
    if [ -n "${V6_LAST_STEP_LOG:-}" ] && [ -s "$V6_LAST_STEP_LOG" ]; then
        v6_say "Last step log: $V6_LAST_STEP_LOG"
        v6_say "----- last 20 lines -----"
        tail -n 20 "$V6_LAST_STEP_LOG" >&3 2>/dev/null || true
        v6_say "----- end last step log -----"
    fi
    if [ "$V6_PRODUCTION_STARTED" = 1 ] && [ "$V6_AUTO_ROLLBACK" = 1 ]; then
        v6_say "Automatic factory recovery is starting now."
        v6_say "Keep the SD card inserted and do not remove power."
        cpv6_auto_log=$V6_OPDIR/automatic_factory_restore.log
        env V6_VOLUME="$CPV6_VOLUME" \
            V6_RESTORE_REASON="install_failed:${cpv6_failure_phase}:${cpv6_failure_reason}" \
            /bin/sh "$CPV6_SCRIPTS/carplay_v6_restore_engine.sh" > "$cpv6_auto_log" 2>&1
        cpv6_auto_rc=$?
        cat "$cpv6_auto_log" >> "$V6_LOG" 2>/dev/null || true
        tail -n 30 "$cpv6_auto_log" >&3 2>/dev/null || true
        if [ "$cpv6_auto_rc" = 0 ]; then
            v6_summary automatic_recovery PASS
            v6_result FAILED_ROLLED_BACK "Installation failed at ${cpv6_failure_phase}; factory CarPlay was restored. Fully reboot before using CarPlay."
            v6_say "V6_INSTALL_OK=NO phase=$cpv6_failure_phase automatic_recovery=PASS"
            exit 1
        fi
        v6_summary automatic_recovery FAILED
        v6_result RECOVERY_REQUIRED "Installation failed at ${cpv6_failure_phase}; automatic recovery also failed. Use CarPlay V6 > RESCUE immediately."
        v6_say "V6_INSTALL_OK=NO phase=$cpv6_failure_phase automatic_recovery=FAILED"
        exit 1
    fi
    v6_result FAILED "Installation failed at ${cpv6_failure_phase}. No automatic recovery was attempted."
    v6_say "V6_INSTALL_OK=NO phase=$cpv6_failure_phase automatic_recovery=NOT_ATTEMPTED"
    exit 1
}

cpv6_mark() {
    V6_STEP=$1
    v6_summary phase "$V6_STEP"
    mkdir -p "$CPV6_SD" || return 1
    mkdir -p "$CPV6_STATE" || return 1
    {
        echo "version=6.2"
        echo "build=$CPV6_BUILD_ID"
        echo "step=$1"
        echo "default_mode=$CPV6_DEFAULT_MODE"
        date
    } > "$CPV6_SD/V6-INSTALL-STATE.txt" || return 1
    {
        echo "version=6.2"
        echo "build=$CPV6_BUILD_ID"
        echo "step=$1"
        echo "default_mode=$CPV6_DEFAULT_MODE"
        echo "V6_INSTALL_OK=PENDING"
    } > "$CPV6_STATE/V6-INSTALL-STATE.txt" || return 1
    # Per-step syncs cost seconds each on the SD card; the terminal success
    # marker and the component transactions still sync their own data.
}

cpv6_mark_success() {
    cpv6_success_fp=$(cpv6_artifact_cksum \
        "$CPV6_VOLUME/V6-PACKAGE-FINGERPRINT.txt")
    {
        echo "version=6.2"
        echo "build=$CPV6_BUILD_ID"
        echo "step=complete"
        echo "default_mode=$CPV6_DEFAULT_MODE"
        echo "package_fingerprint_cksum=$cpv6_success_fp"
        cpv6_runtime_artifacts | while read cpv6_sa_label cpv6_sa_path; do
            [ -n "$cpv6_sa_label" ] || continue
            printf 'installed_%s_cksum=%s\n' "$cpv6_sa_label" \
                "$(cpv6_artifact_cksum "$cpv6_sa_path")"
        done
        printf 'V6_INSTALL_OK=YES version=6.2 build=%s mode=%s reboot_required=YES\n' \
            "$CPV6_BUILD_ID" "$CPV6_DEFAULT_MODE"
    } > "$CPV6_STATE/V6-INSTALL-STATE.txt" || return 1
    sync >/dev/null 2>&1 || true
}

cpv6_enable_hot_mode() {
    # carplay_mode.sh deliberately leaves /mnt/app read-only after selecting a
    # mode.  The old installer then used a redirection to create this marker;
    # QNX /bin/sh can terminate on that failed special-builtin redirection even
    # when it appears inside an `if`.  Mount first and use touch as a regular
    # command so a failure is returned instead of terminating the installer.
    mount -uw /mnt/app >/dev/null 2>&1 || true
    mkdir -p "$CPV6_STORE" || {
        mount -ur /mnt/app >/dev/null 2>&1 || true
        return 1
    }
    if ! touch "$CPV6_STORE/HOT_MODE_ENABLED"; then
        mount -ur /mnt/app >/dev/null 2>&1 || true
        return 1
    fi
    sync >/dev/null 2>&1 || true
    mount -ur /mnt/app >/dev/null 2>&1 || true
    [ -f "$CPV6_STORE/HOT_MODE_ENABLED" ]
}

cpv6_copy_verified() {
    cp "$1" "$2" || return 1
    [ "$(cksum < "$1")" = "$(cksum < "$2")" ] || {
        rm -f "$2" 2>/dev/null || true
        return 1
    }
    return 0
}

cpv6_copy_if_changed() {
    if [ -f "$2" ] && [ "$(cksum < "$1")" = "$(cksum < "$2")" ]; then
        return 0
    fi
    cpv6_copy_verified "$1" "$2"
}

cpv6_install_startup_payloads() {
    # Daily operations must work without the SD: stage the startup-logo
    # variants and startup-voice payloads on the head unit so the menu helpers
    # can select them later. Runtime-only; skipped outside the car.
    [ -d /mnt/app/root ] || return 0
    cpv6_logo_src=$CPV6_VOLUME/Toolbox/carplay_alt_screen/startup_logo
    cpv6_stock_src=$CPV6_VOLUME/Toolbox/carplay_alt_screen/mirror_display/release/carplay-alt111-mirror-display
    cpv6_voice_src=$CPV6_VOLUME/Toolbox/carplay_alt_screen/startup_voice
    cpv6_logo_dst=/mnt/app/root/carplay-altscreen/startup_logo
    cpv6_voice_dst=/mnt/app/root/carplay-altscreen/startup_voice
    mount -uw /mnt/app >/dev/null 2>&1 || true
    if ! mkdir -p "$cpv6_logo_dst" "$cpv6_voice_dst"; then
        mount -ur /mnt/app >/dev/null 2>&1 || true
        return 1
    fi
    for cpv6_name in carplay-alt111-mirror-display-audi-neon carplay-alt111-mirror-display-tech carplay-alt111-mirror-display-no-logo; do
        if ! cpv6_copy_if_changed "$cpv6_logo_src/$cpv6_name" "$cpv6_logo_dst/$cpv6_name"; then
            mount -ur /mnt/app >/dev/null 2>&1 || true
            return 1
        fi
        chmod 755 "$cpv6_logo_dst/$cpv6_name" 2>/dev/null || true
    done
    if ! cpv6_copy_if_changed "$cpv6_stock_src" "$cpv6_logo_dst/carplay-alt111-mirror-display-stock"; then
        mount -ur /mnt/app >/dev/null 2>&1 || true
        return 1
    fi
    chmod 755 "$cpv6_logo_dst/carplay-alt111-mirror-display-stock" 2>/dev/null || true
    for cpv6_name in off.audio sq5.audio custom.audio; do
        [ -s "$cpv6_voice_src/$cpv6_name" ] || continue
        if ! cpv6_copy_if_changed "$cpv6_voice_src/$cpv6_name" "$cpv6_voice_dst/$cpv6_name"; then
            mount -ur /mnt/app >/dev/null 2>&1 || true
            return 1
        fi
    done
    sync >/dev/null 2>&1 || true
    mount -ur /mnt/app >/dev/null 2>&1 || true
    echo "STARTUP_PAYLOADS=CAR_COPY_PASS"
    return 0
}

cpv6_restore_original_configs() {
    CPV6_ORIG_SI=$CPV6_ORIGINAL/_mnt_system_etc_eso_production_smartphone_integrator.json
    CPV6_ORIG_DIO=$CPV6_ORIGINAL/_mnt_system_etc_eso_production_dio_manager.json
    [ -s "$CPV6_ORIG_SI" ] || {
        echo "FAILED: trusted original smartphone_integrator.json is missing"
        return 1
    }
    [ -s "$CPV6_ORIG_DIO" ] || {
        echo "FAILED: trusted original dio_manager.json is missing"
        return 1
    }
    for CPV6_PAIR in \
        "$CPV6_ORIG_SI:/mnt/system/etc/eso/production/smartphone_integrator.json" \
        "$CPV6_ORIG_DIO:/mnt/system/etc/eso/production/dio_manager.json"; do
        CPV6_SRC=${CPV6_PAIR%%:*}
        CPV6_DST=${CPV6_PAIR#*:}
        CPV6_CKSUM_FILE=$CPV6_SRC.cksum
        if [ -s "$CPV6_CKSUM_FILE" ]; then
            [ "$(cksum < "$CPV6_SRC")" = "$(cat "$CPV6_CKSUM_FILE")" ] || {
                echo "FAILED: trusted original backup checksum mismatch: $CPV6_SRC"
                return 1
            }
        fi
        mkdir -p "$(dirname -- "$CPV6_DST")" || return 1
        cpv6_copy_verified "$CPV6_SRC" "$CPV6_DST.carplay-v6.tmp" || return 1
        chmod 644 "$CPV6_DST.carplay-v6.tmp" || return 1
        mv "$CPV6_DST.carplay-v6.tmp" "$CPV6_DST" || return 1
    done
    sync >/dev/null 2>&1 || true
    v6_say "ORIGINAL_CONFIG_RESTORE=PASS source=$CPV6_ORIGINAL"
    return 0
}

cpv6_verify_recovery_ready() {
    cpv6_recovery_error=""
    [ -f "$CPV6_SD/backup/original/COMPLETE" ] || cpv6_recovery_error="original backup completion marker missing"
    [ -n "$cpv6_recovery_error" ] || [ -s "$CPV6_SD/backup/original/manifest.txt" ] || cpv6_recovery_error="original file manifest missing"
    [ -n "$cpv6_recovery_error" ] || [ -s "$CPV6_SD/backup/original/files/_mnt_system_etc_eso_production_smartphone_integrator.json" ] || cpv6_recovery_error="original smartphone_integrator.json missing"
    [ -n "$cpv6_recovery_error" ] || [ -s "$CPV6_SD/backup/original/files/_mnt_system_etc_eso_production_dio_manager.json" ] || cpv6_recovery_error="original dio_manager.json missing"
    if [ -n "$cpv6_recovery_error" ]; then
        v6_say "RECOVERY_PRECHECK=FAIL reason=$cpv6_recovery_error"
        v6_summary recovery_ready FAILED
        return 1
    fi
    v6_say "RECOVERY_PRECHECK=PASS trusted_original_backup=$CPV6_SD/backup/original"
    v6_summary recovery_ready PASS
    return 0
}

cpv6_state_value() {
    cpv6_sv_key=$1
    cpv6_sv_file=$2
    [ -f "$cpv6_sv_file" ] || return 1
    sed -n "s/^${cpv6_sv_key}=//p" "$cpv6_sv_file" | tail -n 1
}

cpv6_artifact_cksum() {
    [ -f "$1" ] || { echo missing; return 0; }
    cksum < "$1" 2>/dev/null | awk '{print $1 ":" $2}'
}

cpv6_runtime_artifacts() {
    cat <<'ARTIFACTS'
jar /mnt/app/eso/hmi/lsd/jars/carplay_hook.jar
native /mnt/app/root/carplay-altscreen/lib/libcarplay_altscreen.so
card_reload /mnt/app/root/carplay-altscreen/lib/libmmi_card_reload.so
mirror /mnt/app/root/mmi-mirror/mmi-mirror-display
rgi /mnt/app/root/hooks/maneuver_render
alt_snap_jar /mnt/app/root/carplay-mode/modes/alt/carplay_hook.jar
alt_snap_rgi /mnt/app/root/carplay-mode/modes/alt/maneuver_render
mirror_snap_jar /mnt/app/root/carplay-mode/modes/mirror/carplay_hook.jar
mirror_snap_rgi /mnt/app/root/carplay-mode/modes/mirror/maneuver_render
logo_audi /mnt/app/root/carplay-altscreen/startup_logo/carplay-alt111-mirror-display-audi-neon
logo_tech /mnt/app/root/carplay-altscreen/startup_logo/carplay-alt111-mirror-display-tech
logo_nologo /mnt/app/root/carplay-altscreen/startup_logo/carplay-alt111-mirror-display-no-logo
logo_stock /mnt/app/root/carplay-altscreen/startup_logo/carplay-alt111-mirror-display-stock
voice_off /mnt/app/root/carplay-altscreen/startup_voice/off.audio
voice_sq5 /mnt/app/root/carplay-altscreen/startup_voice/sq5.audio
voice_custom /mnt/app/root/carplay-altscreen/startup_voice/custom.audio
ARTIFACTS
}

cpv6_fast_path_ok() {
    [ "${CARPLAY_V6_FORCE_FULL:-0}" = 1 ] && return 1
    [ -s "$CPV6_VOLUME/V6-PACKAGE-FINGERPRINT.txt" ] || return 1
    [ -f "$CPV6_STATE/V6-INSTALL-STATE.txt" ] || return 1
    [ ! -f "$CPV6_STATE/RESTORE_PENDING_REBOOT" ] || return 1
    cpv6_fp_state=$CPV6_STATE/V6-INSTALL-STATE.txt
    case "$(cpv6_state_value V6_INSTALL_OK "$cpv6_fp_state")" in
        YES*) ;;
        *) return 1 ;;
    esac
    [ "$(cpv6_state_value step "$cpv6_fp_state")" = complete ] || return 1
    [ "$(cpv6_state_value build "$cpv6_fp_state")" = "$CPV6_BUILD_ID" ] || return 1
    [ "$(cpv6_state_value default_mode "$cpv6_fp_state")" = "$CPV6_DEFAULT_MODE" ] || return 1
    [ "$(cat "$CPV6_STORE/selected" 2>/dev/null)" = "$CPV6_DEFAULT_MODE" ] || return 1
    cpv6_fp_package=$(cpv6_artifact_cksum "$CPV6_VOLUME/V6-PACKAGE-FINGERPRINT.txt")
    [ "$(cpv6_state_value package_fingerprint_cksum "$cpv6_fp_state")" = "$cpv6_fp_package" ] || return 1
    cpv6_runtime_artifacts | while read cpv6_fa_label cpv6_fa_path; do
        [ -n "$cpv6_fa_label" ] || continue
        cpv6_fa_now=$(cpv6_artifact_cksum "$cpv6_fa_path")
        cpv6_fa_want=$(cpv6_state_value "installed_${cpv6_fa_label}_cksum" "$cpv6_fp_state")
        [ -n "$cpv6_fa_want" ] && [ "$cpv6_fa_now" != missing ] &&
            [ "$cpv6_fa_now" = "$cpv6_fa_want" ] || exit 1
    done || return 1
    return 0
}

trap 'cpv6_fail "installation interrupted by a signal"' 1 2 15

if cpv6_fast_path_ok; then
    v6_say "FAST_PATH=REUSE package unchanged; no production files changed."
    v6_summary fast_path REUSE
    v6_summary verification PASS
    printf 'V6_INSTALL_OK=YES version=6.2 build=%s mode=%s reboot_required=NO\n' \
        "$CPV6_BUILD_ID" "$CPV6_DEFAULT_MODE" >> "$V6_RESULT_FILE" 2>/dev/null || true
    v6_result SUCCESS "No changes detected. Existing CarPlay V6 installation was verified and reused; reboot not required."
    exit 0
fi

cpv6_mark preflight

# A successful factory restore leaves RESTORE_PENDING_REBOOT on the SD card.
# A volatile marker identifies the boot in which that restore happened. After
# the required reboot the volatile marker is gone, so the persistent marker can
# be cleared safely on the next install attempt.
if [ -f "$CPV6_STATE/RESTORE_PENDING_REBOOT" ]; then
    if [ -f /tmp/.carplay_v6_restore_pending_boot ]; then
        cpv6_fail "the previous restore still requires a full head-unit reboot"
    fi
    rm -f "$CPV6_STATE/RESTORE_PENDING_REBOOT" ||
        cpv6_fail "could not clear the completed restore marker"
    v6_say "RESTORE_PENDING_REBOOT=CLEARED reboot_seen=YES"
fi

v6_say ""
v6_say "MIRROR_ZOOM=YES; keep the SD card inserted and do not cut power until RESULT: SUCCESS."
v6_say "SAFE_ROLLBACK: Green Menu > MQBCoding > Customization > CarPlay V6 > UNINSTALL / RESTORE FACTORY (press twice)."
cpv6_step "0/9 Refresh the green-menu scripts from the SD card"
# The toolbox updater overwrites its own file while running, so a failed update
# can leave a broken copy behind. Re-sync from the SD card first; this step only
# writes files, never the running installer.
if ! v6_run green_menu /bin/sh "$CPV6_SCRIPTS/repair_green_menu.sh"; then
    v6_say "WARNING: green-menu scripts were not refreshed; the installed menu is unchanged."
fi

cpv6_step "1/9 Stop current display runtimes"
if ! v6_run stop_runtimes /bin/sh "$CPV6_SCRIPTS/carplay_mode.sh" stop-all; then
    cpv6_fail "could not stop the current display runtimes"
fi

if [ -f "$CPV6_STATE/V6-INTEGRATED.INSTALLED" ]; then
    cpv6_step "Recovering the direct-display files before an update"
    if [ -f "$CPV6_STORE/modes/alt/COMPLETE" ]; then
        if ! v6_run recover_alt_mode env CARPLAY_MODE_FORCE_FULL=1 \
            /bin/sh "$CPV6_SCRIPTS/carplay_mode.sh" apply alt; then
            if grep -q 'mode snapshot is missing or damaged' "$V6_LAST_STEP_LOG" 2>/dev/null; then
                v6_summary existing_mode_recovery SKIP
                v6_summary existing_mode_reason SNAPSHOT_UNAVAILABLE
                v6_say "EXISTING_MODE_SNAPSHOT=UNUSABLE action=FULL_REINSTALL"
                rm -f "$CPV6_STATE/V6-INTEGRATED.INSTALLED" ||
                    cpv6_fail "could not clear the stale integrated-install marker"
            else
                cpv6_fail "could not restore the existing direct-display mode before update"
            fi
        fi
    else
        v6_summary existing_mode_recovery SKIP
        v6_summary existing_mode_reason SNAPSHOT_ABSENT
        v6_say "EXISTING_MODE_SNAPSHOT=ABSENT action=FULL_REINSTALL"
        rm -f "$CPV6_STATE/V6-INTEGRATED.INSTALLED" ||
            cpv6_fail "could not clear the stale integrated-install marker"
    fi
fi

cpv6_mark alt_install
cpv6_step "2/9 Install/update CarPlay direct display"
v6_say "PROGRESS=COPYING_DIRECT_DISPLAY please_wait=YES do_not_cancel=YES"
V6_PRODUCTION_STARTED=1
if ! v6_run alt_install env ALTS_OPLOG_CAPTURED=1 /bin/sh "$CPV6_SCRIPTS/install_mmi_cockpit_carplay.sh"; then
    cpv6_fail "CarPlay direct-display install failed; inspect its operation log"
fi
cpv6_verify_recovery_ready ||
    cpv6_fail "trusted factory recovery backup is incomplete; refusing to continue with RGI/MMI Mirror installation"

cpv6_mark startup_logo
cpv6_step "3/9 Select second-screen startup animation and voice"
if ! cpv6_install_startup_payloads; then
    cpv6_fail "could not stage startup-logo/voice payloads on the head unit"
fi
if ! v6_run startup_logo /bin/sh "$CPV6_SCRIPTS/carplay_startup_logo_ui.sh" apply; then
    cpv6_fail "could not apply the configured second-screen startup animation"
fi

cpv6_mark alt_snapshot
cpv6_step "4/9 Save the direct-display mode"
if ! v6_run snapshot_alt /bin/sh "$CPV6_SCRIPTS/carplay_mode.sh" snapshot alt; then
    cpv6_fail "could not save the direct-display mode"
fi

cpv6_mark restore_original
cpv6_step "5/9 Restore trusted original CarPlay configuration"
if ! v6_run mount_system_rw mount -uw /mnt/system; then
    cpv6_fail "could not mount /mnt/system read-write"
fi
cpv6_restore_original_configs || {
    mount -ur /mnt/system 2>/dev/null || true
    cpv6_fail "trusted original CarPlay configuration could not be restored"
}
v6_run mount_system_ro mount -ur /mnt/system || cpv6_fail "could not remount /mnt/system read-only"

cpv6_mark rgi_install
cpv6_step "6/9 Install/update CarPlay RGI"
if ! v6_run rgi_install /bin/sh "$CPV6_SCRIPTS/install_carplay_rgi.sh"; then
    cpv6_fail "CarPlay RGI install failed; inspect Backup/<version>/CarPlayRGI"
fi

cpv6_mark rgi_packs
cpv6_step "6b/9 Copy SD RGI packs to the head unit"
if ! v6_run rgi_packs /bin/sh "$CPV6_SCRIPTS/carplay_rgi_pack_copy.sh" \
    "$CPV6_VOLUME/RGI" "/mnt/app/root/carplay-altscreen/RGI"; then
    v6_say "WARNING: could not copy the SD RGI packs; continuing without the custom pack"
fi

cpv6_mark rgi_offset
cpv6_step "6c/9 Install RGI live-offset helper"
if ! v6_run rgi_offset /bin/sh "$CPV6_SCRIPTS/carplay_rgi_offset_install.sh" \
    "$CPV6_VOLUME"; then
    v6_say "WARNING: RGI offset helper not installed; position rows will not move the card"
fi

cpv6_mark mirror_install
cpv6_step "7/9 Install/update MMI Mirror"
v6_say "PROGRESS=INSTALLING_MMI_MIRROR_ZOOM please_wait=YES do_not_cancel=YES"
if ! v6_run mirror_install /bin/sh "$CPV6_SCRIPTS/install_mmi_mirror.sh"; then
    cpv6_fail "MMI Mirror install failed; inspect Backup/<version>/MMIMirror"
fi

# Production files are complete at this point. A late GEM timeout/cancel signal
# must not turn a valid install into a destructive rollback while the remaining
# steps only verify/write mode metadata.
trap '' 1 2 15
v6_summary finalize_signal_policy IGNORE
v6_say "FINALIZE_SIGNAL_POLICY=IGNORE_CANCEL_AND_TIMEOUT"
cpv6_mark mirror_snapshot
cpv6_step "8/9 Save MMI Mirror and enable its boot hook"
if ! v6_run mirror_autostart env MMI_AUTOSTART_IGNORE_TERM=1 \
    /bin/sh "$CPV6_SCRIPTS/autostart_mmi_mirror_on.sh"; then
    cpv6_fail "could not install the MMI Mirror boot hook"
fi
if ! v6_run snapshot_mirror env CARPLAY_MODE_IGNORE_TERM=1 \
    /bin/sh "$CPV6_SCRIPTS/carplay_mode.sh" snapshot mirror; then
    cpv6_fail "could not save the MMI Mirror mode"
fi

cpv6_mark apply_default
cpv6_step "9/9 Select default mode: $CPV6_DEFAULT_MODE"
if ! v6_run apply_default env CARPLAY_MODE_FORCE_FULL=1 CARPLAY_MODE_IGNORE_TERM=1 \
    /bin/sh "$CPV6_SCRIPTS/carplay_mode.sh" apply "$CPV6_DEFAULT_MODE"; then
    cpv6_fail "could not select the default mode"
fi

if ! cpv6_enable_hot_mode; then
    cpv6_fail "could not enable seamless mode switching at $CPV6_STORE"
fi
{
    echo "version=6.2"
    echo "build=$CPV6_BUILD_ID"
    echo "installed=$(date 2>/dev/null || echo unknown)"
    echo "default_mode=$CPV6_DEFAULT_MODE"
    echo "firmware=${VERSION:-unknown}"
    echo "alt_runtime=/mnt/app/root/carplay-altscreen"
    echo "mirror_runtime=/mnt/app/root/mmi-mirror"
    echo "mode_store=/mnt/app/root/carplay-mode"
} > "$CPV6_STATE/V6-INTEGRATED.INSTALLED" || cpv6_fail "could not write the V6 install marker"
sync >/dev/null 2>&1 || true
cpv6_mark complete || cpv6_fail "could not write the final installation state"

trap - 1 2 15
v6_summary verification PASS
v6_summary default_mode "$CPV6_DEFAULT_MODE"
v6_summary auto_recovery ENABLED
printf 'V6_INSTALL_OK=YES version=6.2 build=%s mode=%s reboot_required=YES\n' \
    "$CPV6_BUILD_ID" "$CPV6_DEFAULT_MODE" \
    >> "$V6_RESULT_FILE" 2>/dev/null || true
cpv6_mark_success || cpv6_fail "could not write the final success state"
v6_result SUCCESS "CarPlay direct display and MMI Mirror installed. Default mode: ${CPV6_DEFAULT_MODE}. Fully reboot before use."
v6_say "=============================================="
v6_say " V6 INSTALL SUCCESS"
v6_say " V6_INSTALL_OK=YES version=6.2 build=$CPV6_BUILD_ID mode=$CPV6_DEFAULT_MODE reboot_required=YES"
v6_say " Wheel zoom: MMI Mirror + right wheel roller. Rollback: CarPlay V6 > UNINSTALL (press twice)."
cpv6_now=$(_v6_now)
cpv6_elapsed=unknown
[ "${V6_INSTALL_START:-0}" -gt 0 ] && [ "$cpv6_now" -ge "$V6_INSTALL_START" ] &&
    cpv6_elapsed=$((cpv6_now - V6_INSTALL_START))
v6_say " Elapsed: ${cpv6_elapsed}s"
v6_say " Fully reboot the head unit now."
v6_say "=============================================="
exit 0
