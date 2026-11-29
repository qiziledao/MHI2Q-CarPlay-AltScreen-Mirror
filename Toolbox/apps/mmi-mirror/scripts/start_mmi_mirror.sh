#!/bin/sh
# MMI Mirror V2.2 production launcher.
# Final contract: Java owns terminal1/ctx80; Native renders displayable3 pixels only.
# Keep QNX /bin/sh compatibility: no set -e/set -u.

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || fail "Could not resolve script directory"
[ -n "$SCRIPT_DIR" ] || fail "Could not resolve script directory"
ROOT_DIR=$(dirname "$SCRIPT_DIR") || fail "Could not resolve runtime directory"

BIN="${MMI_MIRROR_BIN:-$ROOT_DIR/mmi-mirror-display}"
LOG="${MMI_MIRROR_LOG:-/tmp/mmi-mirror-display.log}"
LOG_MAX_BYTES="${MMI_MIRROR_LOG_MAX_BYTES:-524288}"
ACTIVE_MARKER="/tmp/mmi-mirror-active"
READY_MARKER="/tmp/mmi-mirror-basevideo.ready"
ZOOM_STATE="${MMI_MIRROR_ZOOM_STATE:-/tmp/mmi-mirror-zoom.state}"
ZOOM_RESTART="${MMI_MIRROR_ZOOM_RESTART:-/tmp/mmi-mirror-zoom.restart}"
ZOOM_STOP="${MMI_MIRROR_ZOOM_STOP:-/tmp/mmi-mirror-zoom.stop}"
ZOOM_LOG="${MMI_MIRROR_ZOOM_LOG:-/tmp/mmi-mirror-zoom.log}"
ZOOM_WATCHER="$SCRIPT_DIR/mmi_mirror_zoom_watch.sh"
CHILD_STATUS="${MMI_MIRROR_CHILD_STATUS:-/tmp/mmi-mirror-child.$$.status}"
LIVE_ZOOM_LIB="$SCRIPT_DIR/libmmi_live_zoom.so"
LIVE_ZOOM=0
[ ! -f "$LIVE_ZOOM_LIB" ] || LIVE_ZOOM=1
case "${MMI_MIRROR_LIVE_ZOOM:-auto}" in
    1) LIVE_ZOOM=1 ;;
    0) LIVE_ZOOM=0 ;;
esac
LIVE_ZOOM_PRELOAD=${MMI_MIRROR_LIVE_ZOOM_PRELOAD:-1}

if [ ! -x "$BIN" ] && [ -x "$ROOT_DIR/build/mmi-mirror-display" ]; then
    BIN="$ROOT_DIR/build/mmi-mirror-display"
fi
[ -x "$BIN" ] || fail "executable not found: $BIN"

if [ -f "$ROOT_DIR/config.local" ]; then
    . "$ROOT_DIR/config.local" || fail "Could not load $ROOT_DIR/config.local"
fi

# Wheel zoom mapping. steps = accumulate wheel steps (RC4-RC7 default);
# absolute = map the OEM magnification axis onto the local scale.
ZOOM_MAP=${MMI_MIRROR_ZOOM_MAP:-absolute}
case "$ZOOM_MAP" in absolute|steps) ;; *) ZOOM_MAP=steps ;; esac
ZOOM_STEP=${MMI_MIRROR_ZOOM_STEP:-0.04}
ZOOM_DEFAULT=${MMI_MIRROR_ZOOM_DEFAULT:-0.65}
ZOOM_MIN=${MMI_MIRROR_ZOOM_MIN:-0.10}
ZOOM_MAX=${MMI_MIRROR_ZOOM_MAX:-1.50}
ZOOM_MAG_MAX=${MMI_MIRROR_ZOOM_MAG_MAX:-2500}

export IPL_CONFIG_DIR="${IPL_CONFIG_DIR:-/etc/eso/production}"
export LD_LIBRARY_PATH="/mnt/app/eso/lib:/eso/lib:/mnt/app/root/lib-target:/mnt/app/usr/lib:/mnt/app/armle/lib:/mnt/app/armle/lib/dll:/mnt/app/armle/usr/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

MMI_CAPTURE_FPS="${MMI_CAPTURE_FPS:-30}"
MMI_CAPTURE_RECOVER_MS="${MMI_CAPTURE_RECOVER_MS:-3000}"
MMI_HMI_POLL_MS="${MMI_HMI_POLL_MS:-100}"

# Keep the three V1 aliases as compatibility fallbacks for an existing config.local.
LEGACY_SCALE="${MMI_CONTENT_SCALE:-0.80}"
LEGACY_X="${MMI_OFFSET_X:-0}"
LEGACY_Y="${MMI_OFFSET_Y:-0}"
MMI_CLASSIC_FULL_SCALE="${MMI_CLASSIC_FULL_SCALE:-$LEGACY_SCALE}"
MMI_CLASSIC_FULL_OFFSET_X="${MMI_CLASSIC_FULL_OFFSET_X:-$LEGACY_X}"
MMI_CLASSIC_FULL_OFFSET_Y="${MMI_CLASSIC_FULL_OFFSET_Y:-$LEGACY_Y}"
MMI_CLASSIC_SMALL_SCALE="${MMI_CLASSIC_SMALL_SCALE:-$LEGACY_SCALE}"
MMI_CLASSIC_SMALL_OFFSET_X="${MMI_CLASSIC_SMALL_OFFSET_X:-$LEGACY_X}"
MMI_CLASSIC_SMALL_OFFSET_Y="${MMI_CLASSIC_SMALL_OFFSET_Y:-$LEGACY_Y}"
MMI_SPORT_FULL_SCALE="${MMI_SPORT_FULL_SCALE:-$LEGACY_SCALE}"
MMI_SPORT_FULL_OFFSET_X="${MMI_SPORT_FULL_OFFSET_X:-$LEGACY_X}"
MMI_SPORT_FULL_OFFSET_Y="${MMI_SPORT_FULL_OFFSET_Y:-$LEGACY_Y}"
MMI_SPORT_SMALL_SCALE="${MMI_SPORT_SMALL_SCALE:-$LEGACY_SCALE}"
MMI_SPORT_SMALL_OFFSET_X="${MMI_SPORT_SMALL_OFFSET_X:-$LEGACY_X}"
MMI_SPORT_SMALL_OFFSET_Y="${MMI_SPORT_SMALL_OFFSET_Y:-$LEGACY_Y}"

read_zoom_factor() {
    ZOOM_FACTOR=$(sed -n 's/^scale=//p' "$ZOOM_STATE" 2>/dev/null | tail -n 1)
    case "$ZOOM_FACTOR" in
        ''|.|*[!0-9.]*|*.*.*) ZOOM_FACTOR=1.000 ;;
    esac
    ZOOM_FACTOR=$(awk -v factor="$ZOOM_FACTOR" 'BEGIN {
        value = factor + 0;
        if (value < 0.65) value = 0.65;
        if (value > 1.50) value = 1.50;
        printf "%.3f", value;
    }')
}

scaled_value() {
    awk -v value="$1" -v factor="$ZOOM_FACTOR" \
        'BEGIN { printf "%.3f", value * factor }'
}

log_size() {
    [ -f "$LOG" ] || { echo 0; return 0; }
    wc -c < "$LOG" 2>/dev/null | awk '{print $1+0}'
}

rotate_log() {
    [ -f "$LOG" ] || return 0
    size=$(log_size)
    [ "${size:-0}" -lt "$LOG_HARD_MAX_BYTES" ] && return 0
    mv -f "$LOG" "$LOG.1" 2>/dev/null || : > "$LOG"
}

# The renderer keeps its own file descriptor, so the only safe way to bound a
# long-running log without a pipe is to restart the renderer past this limit.
# The default equals LOG_MAX_BYTES; verbose diagnostics are opt-in.
LOG_HARD_MAX_BYTES=${MMI_MIRROR_LOG_HARD_MAX_BYTES:-$LOG_MAX_BYTES}
case "$LOG_HARD_MAX_BYTES" in
    ''|*[!0-9]*) LOG_HARD_MAX_BYTES=$LOG_MAX_BYTES ;;
esac
# Keep the cap above one header block so a small override cannot restart in a
# tight loop.
[ "$LOG_HARD_MAX_BYTES" -lt 16384 ] && LOG_HARD_MAX_BYTES=16384
VERBOSE_FLAG=""
[ "${MMI_MIRROR_VERBOSE:-0}" = 1 ] && VERBOSE_FLAG=--verbose

# Old config.local files may still contain retired routing/seam variables.
# V2.2 intentionally ignores them: the binary has no Native context-routing path
# and the Java/Native seam paths are fixed.
rm -f "$READY_MARKER" 2>/dev/null || true
echo "$$" > "$ACTIVE_MARKER" 2>/dev/null || true
CHILD_PID=""
WATCHER_PID=""
cleanup_zoom_runner() {
    : > "$ZOOM_STOP" 2>/dev/null || true
    [ -z "$CHILD_PID" ] || kill -TERM "$CHILD_PID" 2>/dev/null || true
    [ -z "$WATCHER_PID" ] || kill -TERM "$WATCHER_PID" 2>/dev/null || true
    # A new mirror session starts unzoomed. Java resets the bridge calibration
    # at session end, so the local factor must not outlive that session.
    rm -f "$ACTIVE_MARKER" "$READY_MARKER" "$ZOOM_RESTART" "$ZOOM_STOP" \
          "$ZOOM_STATE" "$ZOOM_STATE.tmp.$$" "$CHILD_STATUS" 2>/dev/null || true
}
trap 'cleanup_zoom_runner' 0
trap 'cleanup_zoom_runner; exit 143' 1 2 15

rm -f "$ZOOM_STOP" "$ZOOM_RESTART" "$ZOOM_STATE" 2>/dev/null || true
if [ -x "$ZOOM_WATCHER" ]; then
    : > "$ZOOM_LOG" 2>/dev/null || true
    MMI_MIRROR_ZOOM_STATE="$ZOOM_STATE" \
    MMI_MIRROR_ZOOM_RESTART="$ZOOM_RESTART" \
    MMI_MIRROR_ZOOM_STOP="$ZOOM_STOP" \
    MMI_MIRROR_ZOOM_LOG="$ZOOM_LOG" \
    MMI_MIRROR_ZOOM_STEP="$ZOOM_STEP" \
    MMI_MIRROR_ZOOM_DEFAULT="$ZOOM_DEFAULT" \
    MMI_MIRROR_ZOOM_MIN="$ZOOM_MIN" \
    MMI_MIRROR_ZOOM_MAX="$ZOOM_MAX" \
    MMI_MIRROR_ZOOM_MAP="$ZOOM_MAP" \
    MMI_MIRROR_ZOOM_MAG_MAX="$ZOOM_MAG_MAX" \
        /bin/sh "$ZOOM_WATCHER" >/dev/null 2>&1 &
    WATCHER_PID=$!
fi

STATUS=0
while :; do
    if [ "$LIVE_ZOOM" = 1 ]; then
        # The preload hook applies the zoom per frame; keep the startup scales
        # at their configured base values.
        ZOOM_FACTOR=1.000
        APPLIED_ZOOM="live"
        CF=$MMI_CLASSIC_FULL_SCALE
        CS=$MMI_CLASSIC_SMALL_SCALE
        SF=$MMI_SPORT_FULL_SCALE
        SS=$MMI_SPORT_SMALL_SCALE
    else
        read_zoom_factor
        APPLIED_ZOOM="$ZOOM_FACTOR"
        CF=$(scaled_value "$MMI_CLASSIC_FULL_SCALE")
        CS=$(scaled_value "$MMI_CLASSIC_SMALL_SCALE")
        SF=$(scaled_value "$MMI_SPORT_FULL_SCALE")
        SS=$(scaled_value "$MMI_SPORT_SMALL_SCALE")
    fi
    rotate_log
    {
        echo ""
        echo "===== $(date) MMI MIRROR V2.2 / JAVA80 FINAL ====="
        echo "capture=1024x480 format=BGRA fps=$MMI_CAPTURE_FPS recover_ms=$MMI_CAPTURE_RECOVER_MS"
        echo "displayable=3 output=1440x455 native_context_routing=removed image_zoom=$ZOOM_FACTOR live_zoom=$LIVE_ZOOM"
        echo "zoom_control=/tmp/mmi-mirror-wheel-zoom.log zoom_log=$ZOOM_LOG zoom_map=$ZOOM_MAP"
        if [ "$LIVE_ZOOM" = 1 ]; then
            echo "zoom_apply=live_glviewport_hook lib=$LIVE_ZOOM_LIB"
        else
            echo "zoom_restart_policy=debounced_after_input_settles"
        fi
        echo "zoom_restart_preserves_ready=yes zoom_reset_on_exit=yes"
        echo "hmi_state=/tmp/mmi-mirror-hmi.state hmi_poll_ms=$MMI_HMI_POLL_MS basevideo_ready=$READY_MARKER"
        echo "context_owner=JAVA ctx80={98,101,102,3}"
        echo "profiles: CF=${CF}@(${MMI_CLASSIC_FULL_OFFSET_X},${MMI_CLASSIC_FULL_OFFSET_Y}) CS=${CS}@(${MMI_CLASSIC_SMALL_OFFSET_X},${MMI_CLASSIC_SMALL_OFFSET_Y}) SF=${SF}@(${MMI_SPORT_FULL_OFFSET_X},${MMI_SPORT_FULL_OFFSET_Y}) SS=${SS}@(${MMI_SPORT_SMALL_OFFSET_X},${MMI_SPORT_SMALL_OFFSET_Y})"
        echo "Starting V2.2 foreground MMI mirror."
        echo "Log: $LOG (bound ${LOG_HARD_MAX_BYTES} bytes per run; one .1 copy on restart)"
    } >> "$LOG" 2>&1
    rm -f "$CHILD_STATUS" 2>/dev/null || true
    (
        mirror_bin_pid=""
        if [ "$LIVE_ZOOM" = 1 ] && [ "$LIVE_ZOOM_PRELOAD" = 1 ]; then
            LD_PRELOAD="$LIVE_ZOOM_LIB${LD_PRELOAD:+:$LD_PRELOAD}"
            export LD_PRELOAD
        fi
        trap 'if [ -n "$mirror_bin_pid" ]; then kill -TERM "$mirror_bin_pid" 2>/dev/null || true; fi; exit 143' 1 2 15
        "$BIN" \
            --mmi \
            --capture-recover-ms "$MMI_CAPTURE_RECOVER_MS" \
            --fps "$MMI_CAPTURE_FPS" \
            --hmi-poll-ms "$MMI_HMI_POLL_MS" \
            --classic-full-scale "$CF" \
            --classic-full-offset-x "$MMI_CLASSIC_FULL_OFFSET_X" \
            --classic-full-offset-y "$MMI_CLASSIC_FULL_OFFSET_Y" \
            --classic-small-scale "$CS" \
            --classic-small-offset-x "$MMI_CLASSIC_SMALL_OFFSET_X" \
            --classic-small-offset-y "$MMI_CLASSIC_SMALL_OFFSET_Y" \
            --sport-full-scale "$SF" \
            --sport-full-offset-x "$MMI_SPORT_FULL_OFFSET_X" \
            --sport-full-offset-y "$MMI_SPORT_FULL_OFFSET_Y" \
            --sport-small-scale "$SS" \
            --sport-small-offset-x "$MMI_SPORT_SMALL_OFFSET_X" \
            --sport-small-offset-y "$MMI_SPORT_SMALL_OFFSET_Y" \
            $VERBOSE_FLAG "$@" >> "$LOG" 2>&1 &
        mirror_bin_pid=$!
        wait "$mirror_bin_pid"
        child_rc=$?
        printf '%s\n' "$child_rc" > "$CHILD_STATUS" 2>/dev/null || true
    ) >/dev/null 2>&1 &
    CHILD_PID=$!
    RESTART_REASON=""
    PENDING_ZOOM=""
    # A status file avoids treating a zombie child as alive and lets a crash
    # exit the launcher promptly for the supervisor to restart it.
    while :; do
        if [ -f "$CHILD_STATUS" ]; then
            break
        fi
        if [ "$LIVE_ZOOM" != 1 ]; then
            read_zoom_factor
            if [ "$ZOOM_FACTOR" != "$APPLIED_ZOOM" ]; then
                # Fallback only: apply a zoom after one quiet poll, so a
                # continuous wheel burst produces one renderer restart.
                if [ "$PENDING_ZOOM" = "$ZOOM_FACTOR" ]; then
                    RESTART_REASON=zoom
                    break
                fi
                PENDING_ZOOM="$ZOOM_FACTOR"
            else
                PENDING_ZOOM=""
            fi
        fi
        if [ "$(log_size)" -ge "$LOG_HARD_MAX_BYTES" ]; then
            RESTART_REASON=log
            break
        fi
        sleep 1
    done
    if [ -n "$RESTART_REASON" ]; then
        kill -TERM "$CHILD_PID" 2>/dev/null || true
        wait "$CHILD_PID" 2>/dev/null || true
        CHILD_PID=""
        rm -f "$CHILD_STATUS" 2>/dev/null || true
        continue
    fi
    wait "$CHILD_PID" 2>/dev/null || true
    STATUS=$(cat "$CHILD_STATUS" 2>/dev/null || echo 1)
    case "$STATUS" in ''|*[!0-9]*) STATUS=1 ;; esac
    CHILD_PID=""
    break
done

trap - 0 1 2 15
cleanup_zoom_runner
exit "$STATUS"
