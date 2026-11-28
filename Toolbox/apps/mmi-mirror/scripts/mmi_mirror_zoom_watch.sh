#!/bin/sh
# Translate steering-wheel zoom events into a local MMI Mirror zoom factor.
# The launcher reads this factor and restarts the renderer once the input burst
# settles. WheelZoomBridge emits lines such as:
#   WHEEL_ZOOM_INPUT magnification=14 delta=-1 action=ZOOM_IN ... steps=1 ...
# The steps= field is authoritative; count one step when it is absent.

WHEEL_LOG=${MMI_MIRROR_WHEEL_LOG:-/tmp/mmi-mirror-wheel-zoom.log}
STATE=${MMI_MIRROR_ZOOM_STATE:-/tmp/mmi-mirror-zoom.state}
RESTART=${MMI_MIRROR_ZOOM_RESTART:-/tmp/mmi-mirror-zoom.restart}
STOP=${MMI_MIRROR_ZOOM_STOP:-/tmp/mmi-mirror-zoom.stop}
ZOOM_LOG=${MMI_MIRROR_ZOOM_LOG:-/tmp/mmi-mirror-zoom.log}
CHUNK=${MMI_MIRROR_ZOOM_CHUNK:-/tmp/mmi-mirror-zoom.chunk.$$}
STEP=${MMI_MIRROR_ZOOM_STEP:-0.04}
MIN_SCALE=${MMI_MIRROR_ZOOM_MIN:-0.65}
MAX_SCALE=${MMI_MIRROR_ZOOM_MAX:-1.50}

valid_number() {
    case "$1" in
        ''|.|*[!0-9.]*|*.*.*) return 1 ;;
    esac
    return 0
}

cleanup() {
    rm -f "$CHUNK" "$STATE.tmp.$$" 2>/dev/null || true
}
trap 'cleanup' 0
trap 'cleanup; exit 143' 1 2 15

read_factor() {
    factor=$(sed -n 's/^scale=//p' "$STATE" 2>/dev/null | tail -n 1)
    valid_number "$factor" || factor=1.000
}

write_factor() {
    printf 'scale=%s\n' "$factor" > "$STATE.tmp.$$" 2>/dev/null &&
        mv -f "$STATE.tmp.$$" "$STATE" 2>/dev/null ||
        printf 'scale=%s\n' "$factor" > "$STATE" 2>/dev/null || true
    : > "$RESTART" 2>/dev/null || true
    printf '%s MMI_MIRROR_LOCAL_ZOOM net_steps=%s scale=%s renderer_restart=requested\n' \
        "$(date '+%Y-%m-%d %H:%M:%S')" "$n" "$factor" >> "$ZOOM_LOG" 2>/dev/null || true
}

read_factor
offset=0
[ ! -f "$WHEEL_LOG" ] || offset=$(wc -c < "$WHEEL_LOG" 2>/dev/null | awk '{print $1+0}')
printf '%s MMI_MIRROR_LOCAL_ZOOM watcher=started scale=%s wheel_log=%s\n' \
    "$(date '+%Y-%m-%d %H:%M:%S')" "$factor" "$WHEEL_LOG" >> "$ZOOM_LOG" 2>/dev/null || true

while [ ! -f "$STOP" ]; do
    [ -f "$WHEEL_LOG" ] || { sleep 1; continue; }
    size=$(wc -c < "$WHEEL_LOG" 2>/dev/null | awk '{print $1+0}')
    [ "${size:-0}" -ge "$offset" ] || offset=0
    if [ "${size:-0}" -gt "$offset" ]; then
        tail -c "+$((offset + 1))" "$WHEEL_LOG" > "$CHUNK" 2>/dev/null || {
            offset=$size
            sleep 1
            continue
        }
        parsed=$(awk '
            /WHEEL_LIFECYCLE carplay_session=0/ { n = 0; reset = 1; saw = 1 }
            /WHEEL_LIFECYCLE carplay_session=1/ { reset = 0 }
            /WHEEL_ZOOM_INPUT/ {
                if (reset) next
                steps = 1
                if (match($0, /steps=[0-9]+/)) {
                    steps = substr($0, RSTART + 6, RLENGTH - 6) + 0
                    if (steps < 1) steps = 1
                    if (steps > 16) steps = 16
                }
                if ($0 ~ /action=ZOOM_IN/) n += steps
                else if ($0 ~ /action=ZOOM_OUT/) n -= steps
            }
            END { print n + 0, reset + 0, saw + 0 }' "$CHUNK" 2>/dev/null)
        offset=$size
        set -- $parsed
        n=${1:-0}
        reset=${2:-0}
        saw=${3:-0}
        case "$n" in ''|*[!0-9-]*) n=0 ;; esac
        case "$reset:$saw" in [01]:[01]) ;; *) reset=0; saw=0 ;; esac
        if [ "$reset" = 1 ] || [ "$saw" = 1 ]; then
            if [ "$factor" != "1.000" ]; then
                factor=1.000
                write_factor
            fi
        fi
        if [ "$reset" = 0 ] && [ "$n" -ne 0 ]; then
            next=$(awk -v f="$factor" -v n="$n" -v step="$STEP" \
                -v lo="$MIN_SCALE" -v hi="$MAX_SCALE" 'BEGIN {
                    f += n * step;
                    if (f < lo) f = lo;
                    if (f > hi) f = hi;
                    printf "%.3f", f;
                }')
            if [ "$next" != "$factor" ]; then
                factor=$next
                write_factor
            fi
        fi
    fi
    sleep 1
done

cleanup
rm -f "$RESTART" 2>/dev/null || true
