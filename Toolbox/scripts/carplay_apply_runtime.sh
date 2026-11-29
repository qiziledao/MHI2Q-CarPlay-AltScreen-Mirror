#!/bin/sh
# V6.2: apply runtime-owned settings from the native MMI settings page.
#
# This covers frame rate and RGI. Card/resolution/physical-size are written to
# state now but the CarPlay hook reads them when a new phone session starts.
# Siri remains HMI-owned and is not live-reloaded in this step.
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

# Runtime settings must not depend on the SD card: prefer the scripts installed
# on the head unit, and use the SD only for install/rollback or as a fallback.
V6_SCRIPTS=
for candidate in \
    /eso/hmi/engdefs/scripts/mqb \
    /mnt/app/eso/hmi/engdefs/scripts/mqb \
    "${V6_VOLUME:+$V6_VOLUME/Toolbox/scripts}"; do
    [ -n "$candidate" ] && [ -s "$candidate/carplay_v6_common.sh" ] || continue
    V6_SCRIPTS=$candidate
    break
done
if [ -z "$V6_SCRIPTS" ]; then
    echo "RESULT: FAILED - no CarPlay V6 runtime scripts found (car or SD). Nothing was changed."
    exit 1
fi

. "$V6_SCRIPTS/carplay_v6_common.sh"
v6_begin_log hotapply || exit 1

APPLY_PREFIX=${CARPLAY_APPLY_PREFIX:-}
RUNTIME=$APPLY_PREFIX/mnt/app/root/carplay-altscreen
MIRROR_RUNTIME=$RUNTIME/bin/mirror
STATE=$RUNTIME/state
MODE=$RUNTIME/../carplay-mode/selected
APPLY_TMP=$APPLY_PREFIX/tmp
STOP_GUARD=$APPLY_TMP/altscreen_mirror.stop.requested
SUPERVISOR_PID=$APPLY_TMP/altscreen_stream_supervisor.pid
APPLY_WAIT_SECONDS=${CARPLAY_APPLY_WAIT_SECONDS:-15}
CHANGED_INDEX=${1:-}
case "$CHANGED_INDEX" in
    ''|*[!0-9]*) CHANGED_INDEX="" ;;
esac
case "$APPLY_WAIT_SECONDS" in
    ''|*[!0-9]*) APPLY_WAIT_SECONDS=15 ;;
esac
[ "$APPLY_WAIT_SECONDS" -ge 1 ] 2>/dev/null || APPLY_WAIT_SECONDS=15
[ "$APPLY_WAIT_SECONDS" -le 60 ] 2>/dev/null || APPLY_WAIT_SECONDS=15

v6_summary mode_file "$MODE"
mode=$(cat "$MODE" 2>/dev/null || true)
if [ "$mode" != alt ]; then
    v6_result REFUSED "Runtime hot apply is currently supported only in CarPlay direct-display mode. Current mode: ${mode:-unknown}."
    exit 1
fi

for f in \
    "$MIRROR_RUNTIME/altscreen_config.sh" \
    "$MIRROR_RUNTIME/stop_vehicle.sh" \
    "$MIRROR_RUNTIME/stream_supervisor.sh"; do
    [ -s "$f" ] || {
        v6_result FAILED "Required runtime file is missing: $f"
        exit 1
    }
done

v6_say "V6.2 runtime hot apply"
v6_say "Mode: CarPlay direct display"

# Keep the previous state for a clear before/after summary.
v6_say "Runtime state: $STATE"
if [ -f "$STATE/screen.conf" ]; then
    v6_say "Previous state file: $(wc -c < "$STATE/screen.conf" 2>/dev/null || echo unknown) bytes"
else
    v6_say "Previous state file: MISSING"
fi
old_screen=$(cat "$STATE/screen.conf" 2>/dev/null || true)
old_rgi=$(cat "$STATE/rgi.conf" 2>/dev/null || true)
old_card=$(cat "$STATE/card.conf" 2>/dev/null || true)
old_siri=$(cat "$STATE/siri.conf" 2>/dev/null || true)

state_value() {
    printf '%s\n' "$1" | awk -F= -v key="$2" '$1 == key { print $2; exit }'
}
old_fps=$(state_value "$old_screen" fps)
old_resolution=$(state_value "$old_screen" resolution)
old_physical=$(state_value "$old_screen" physical_size)
old_card_enable=$(state_value "$old_card" enable)
old_card_position=$(state_value "$old_card" position)
old_siri_value=$(state_value "$old_siri" short_press)

v6_say "1/4 Resolve config.ini into runtime state"
if ! v6_run resolve_config /bin/sh "$MIRROR_RUNTIME/altscreen_config.sh" resolve; then
    V6_REBOOT_OVERRIDE=NO
    v6_result FAILED "Could not resolve config.ini. Current display was not stopped."
    exit 1
fi

state_ok=1
for state_name in screen card rgi siri; do
    if [ ! -s "$STATE/$state_name.conf" ] ||
       [ "$(tail -n 1 "$STATE/$state_name.conf" 2>/dev/null)" != "eof=1" ]; then
        v6_say "Missing or incomplete resolved state: $STATE/$state_name.conf"
        state_ok=0
    fi
done
if [ "$state_ok" != 1 ]; then
    V6_REBOOT_OVERRIDE=NO
    v6_result FAILED "config.ini did not produce a complete runtime state. Current display was not stopped."
    exit 1
fi

new_screen=$(cat "$STATE/screen.conf" 2>/dev/null || true)
new_rgi=$(cat "$STATE/rgi.conf" 2>/dev/null || true)
new_card=$(cat "$STATE/card.conf" 2>/dev/null || true)
new_siri=$(cat "$STATE/siri.conf" 2>/dev/null || true)
new_fps=$(state_value "$new_screen" fps)
new_resolution=$(state_value "$new_screen" resolution)
new_physical=$(state_value "$new_screen" physical_size)
new_card_enable=$(state_value "$new_card" enable)
new_card_position=$(state_value "$new_card" position)
new_siri_value=$(state_value "$new_siri" short_press)

v6_say "Before -> after:"
v6_say "  fps           ${old_fps:-?} -> ${new_fps:-?}"
v6_say "  resolution    ${old_resolution:-?} -> ${new_resolution:-?}"
v6_say "  physical_size ${old_physical:-?} -> ${new_physical:-?}"
v6_say "  card          ${old_card_enable:-?}/${old_card_position:-?} -> ${new_card_enable:-?}/${new_card_position:-?}"
v6_say "  siri          ${old_siri_value:-?} -> ${new_siri_value:-?}"

if [ -n "$CHANGED_INDEX" ]; then
    rgi_reload=0
    case "$CHANGED_INDEX" in
        6|7|8|10|11|12|13|14|15|16|17) rgi_reload=1 ;;
    esac
    [ "$old_rgi" != "$new_rgi" ] && rgi_reload=1

    if [ "$rgi_reload" = 1 ]; then
        v6_say "2/2 Reload RGI renderer only"
        RGI_HOT_RELOAD=$V6_SCRIPTS/carplay_rgi_hot_reload.sh
        [ -s "$RGI_HOT_RELOAD" ] ||
            RGI_HOT_RELOAD=${V6_VOLUME:+$V6_VOLUME/Toolbox/scripts/carplay_rgi_hot_reload.sh}
        if ! v6_run reload_rgi /bin/sh "$RGI_HOT_RELOAD"; then
            V6_REBOOT_OVERRIDE=NO
            v6_result FAILED "RGI settings were saved, but the RGI renderer could not be reloaded. The second screen was not stopped."
            exit 1
        fi
    else
        v6_say "2/2 No display runner restart required"
    fi

    reconnect_needed=0
    [ "$old_resolution" != "$new_resolution" ] && reconnect_needed=1
    [ "$old_physical" != "$new_physical" ] && reconnect_needed=1
    [ "$old_fps" != "$new_fps" ] && reconnect_needed=1

    v6_say "Second screen runner restarted: NO"
    v6_say "RGI renderer reloaded: $([ "$rgi_reload" = 1 ] && echo YES || echo NO)"
    if [ "$reconnect_needed" = 1 ]; then
        v6_say "Reconnect CarPlay once to apply resolution/physical-size/FPS changes."
    fi
    v6_summary hot_apply_scope "state,rgi-renderer"
    v6_summary second_screen_restarted NO
    v6_summary carplay_reconnect_required "$([ "$reconnect_needed" = 1 ] && echo YES || echo NO)"
    v6_summary hmi_restart_required NO
    V6_REBOOT_OVERRIDE=NO
    v6_result SUCCESS "Settings applied without restarting the second screen. Card changes apply in the current session; reconnect CarPlay for resolution, physical size or FPS changes."
    exit 0
fi

v6_say "2/4 Stop current direct-display runtime"
if ! v6_run stop_display /bin/sh "$MIRROR_RUNTIME/stop_vehicle.sh"; then
    v6_result FAILED "Could not stop the current display runtime cleanly. Reboot the head unit before retrying."
    exit 1
fi

# Explicit STOP publishes this guard. Runtime apply is not an explicit user
# stop, so clear it before relaunching.
rm -f "$STOP_GUARD" 2>/dev/null || true

v6_say "3/4 Restart stream supervisor and runtime"
hot_apply_log=$APPLY_TMP/carplay-v6-hotapply.log
: > "$hot_apply_log" 2>/dev/null || true
if command -v nohup >/dev/null 2>&1; then
    nohup /bin/sh "$MIRROR_RUNTIME/stream_supervisor.sh" >> "$hot_apply_log" 2>&1 &
else
    /bin/sh "$MIRROR_RUNTIME/stream_supervisor.sh" >> "$hot_apply_log" 2>&1 &
fi
launch_pid=$!

wait_n=0
supervisor_ok=0
while [ "$wait_n" -lt "$APPLY_WAIT_SECONDS" ]; do
    live_pid=$(cat "$SUPERVISOR_PID" 2>/dev/null || true)
    case "$live_pid" in
        ''|*[!0-9]*) ;;
        *) if kill -0 "$live_pid" 2>/dev/null; then supervisor_ok=1; break; fi ;;
    esac
    if ! kill -0 "$launch_pid" 2>/dev/null && [ "$supervisor_ok" = 0 ]; then
        # The supervisor may have exec'd its lease binary and changed identity;
        # give the published pidfile one final check below.
        :
    fi
    sleep 1
    wait_n=$((wait_n + 1))
done

if [ "$supervisor_ok" != 1 ]; then
    [ -s "$hot_apply_log" ] && tail -n 40 "$hot_apply_log" >&3
    v6_result FAILED "Runtime state was updated, but the display supervisor did not restart. Reboot the head unit."
    exit 1
fi

# Require two live checks with the same published PID. This catches a supervisor
# that starts, publishes its PID and exits immediately.
sleep 1
final_pid=$(cat "$SUPERVISOR_PID" 2>/dev/null || true)
if [ "$final_pid" != "$live_pid" ] || ! kill -0 "$final_pid" 2>/dev/null; then
    [ -s "$hot_apply_log" ] && tail -n 40 "$hot_apply_log" >&3
    v6_result FAILED "Display supervisor exited during startup. Reboot the head unit before retrying."
    exit 1
fi
live_pid=$final_pid

v6_say "Runtime supervisor restarted: pid=$live_pid"
v6_say "4/4 Verify state and report apply scope"

fps_applied=0
[ "$old_fps" != "$new_fps" ] && fps_applied=1
rgi_applied=0
[ "$old_rgi" != "$new_rgi" ] && rgi_applied=1

v6_say "FPS/display state : $([ "$fps_applied" = 1 ] && echo APPLIED || echo UNCHANGED)"
v6_say "RGI state         : $([ "$rgi_applied" = 1 ] && echo APPLIED || echo UNCHANGED)"

reconnect_needed=0
[ "$old_card_enable" != "$new_card_enable" ] && reconnect_needed=1
[ "$old_card_position" != "$new_card_position" ] && reconnect_needed=1
[ "$old_resolution" != "$new_resolution" ] && reconnect_needed=1
[ "$old_physical" != "$new_physical" ] && reconnect_needed=1
if [ "$reconnect_needed" = 1 ]; then
    v6_say "Card/resolution/physical size: reconnect CarPlay once (unplug/replug iPhone)."
fi
if [ "$old_siri_value" != "$new_siri_value" ]; then
    v6_say "Siri change: still requires an HMI restart; it is not live-reloaded in step 1."
fi

v6_summary hot_apply_scope "fps,rgi,runtime"
v6_summary carplay_reconnect_required "$([ "$reconnect_needed" = 1 ] && echo YES || echo NO)"
v6_summary hmi_restart_required "$([ "$old_siri_value" != "$new_siri_value" ] && echo YES || echo NO)"
V6_REBOOT_OVERRIDE=NO
v6_result SUCCESS "Runtime settings applied without a head-unit reboot. Reconnect CarPlay if card/resolution/physical-size changed."
exit 0
