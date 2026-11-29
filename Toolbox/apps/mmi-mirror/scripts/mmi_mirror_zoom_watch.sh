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
DEFAULT_SCALE=${MMI_MIRROR_ZOOM_DEFAULT:-0.65}
MIN_SCALE=${MMI_MIRROR_ZOOM_MIN:-0.10}
MAX_SCALE=${MMI_MIRROR_ZOOM_MAX:-1.50}
# absolute: map the OEM magnification axis [0, MAG_MAX] onto [MAX_SCALE, MIN_SCALE],
#           anchored at the first wheel event of the session so the image does
#           not jump. MAG_MAX is the OEM zoom-list endstop (2500 = most zoomed out).
#           This is the default; set MMI_MIRROR_ZOOM_MAP=steps for the old mode.
MAP=${MMI_MIRROR_ZOOM_MAP:-absolute}
MAG_MAX=${MMI_MIRROR_ZOOM_MAG_MAX:-2500}
case "$MAP" in absolute|steps) ;; *) MAP=steps ;; esac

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
    valid_number "$factor" || factor=$DEFAULT_SCALE
}

write_factor() {
    printf 'scale=%.3f\n' "$factor" > "$STATE.tmp.$$" 2>/dev/null &&
        mv -f "$STATE.tmp.$$" "$STATE" 2>/dev/null ||
        printf 'scale=%.3f\n' "$factor" > "$STATE" 2>/dev/null || true
    last_written_factor=$factor
    : > "$RESTART" 2>/dev/null || true
    printf '%s MMI_MIRROR_LOCAL_ZOOM net_steps=%s scale=%s map=%s mag=%s anchor=%s zoom_apply=state\n' \
        "$(date '+%Y-%m-%d %H:%M:%S')" "$n" "$factor" "$MAP" "${mag:--1}" "${mag_anchor:-none}" >> "$ZOOM_LOG" 2>/dev/null || true
}

read_factor
last_written_factor=$factor
mag=-1
mag_anchor=""
anchor_scale=$factor
offset=0
[ ! -f "$WHEEL_LOG" ] || offset=$(wc -c < "$WHEEL_LOG" 2>/dev/null | awk '{print $1+0}')
printf '%s MMI_MIRROR_LOCAL_ZOOM watcher=started scale=%s wheel_log=%s\n' \
    "$(date '+%Y-%m-%d %H:%M:%S')" "$factor" "$WHEEL_LOG" >> "$ZOOM_LOG" 2>/dev/null || true

# Prefer a 200ms tick so the viewport hook tracks the wheel closely; fall back
# to one second when the QNX image has no usleep utility. The probe runs after
# the initial offset is captured, so wheel events written during the probe are
# still processed.
TICK_CMD="sleep 1"
if command -v usleep >/dev/null 2>&1; then
    TICK_CMD="usleep 200000"
else
    tick_start=$(date +%s 2>/dev/null | awk '{print $1+0}')
    tick_i=0
    while [ "$tick_i" -lt 10 ]; do
        sleep 0.2 2>/dev/null || true
        tick_i=$((tick_i + 1))
    done
    tick_end=$(date +%s 2>/dev/null | awk '{print $1+0}')
    if [ "${tick_start:-0}" -gt 0 ] && [ "${tick_end:-0}" -gt "${tick_start:-0}" ]; then
        TICK_CMD="sleep 0.2"
    fi
fi

while [ ! -f "$STOP" ]; do
    [ -f "$WHEEL_LOG" ] || { $TICK_CMD; continue; }
    size=$(wc -c < "$WHEEL_LOG" 2>/dev/null | awk '{print $1+0}')
    [ "${size:-0}" -ge "$offset" ] || offset=0
    if [ "${size:-0}" -gt "$offset" ]; then
        tail -c "+$((offset + 1))" "$WHEEL_LOG" > "$CHUNK" 2>/dev/null || {
            offset=$size
            $TICK_CMD
            continue
        }
        parsed=$(awk '
            BEGIN { first_mag = -1; last_mag = -1 }
            /WHEEL_LIFECYCLE carplay_session=0/ { n = 0; reset = 1; saw = 1; first_mag = -1; last_mag = -1 }
            /WHEEL_LIFECYCLE carplay_session=1/ { reset = 0 }
            /WHEEL_ZOOM_INPUT/ {
                if (reset) next
                steps = 1
                if (match($0, /steps=[0-9]+/)) {
                    steps = substr($0, RSTART + 6, RLENGTH - 6) + 0
                    if (steps < 1) steps = 1
                    if (steps > 16) steps = 16
                }
                if (match($0, /magnification=[0-9]+/)) {
                    last_mag = substr($0, RSTART + 14, RLENGTH - 14) + 0
                    if (first_mag < 0) first_mag = last_mag
                }
                if ($0 ~ /action=ZOOM_IN/) n += steps
                else if ($0 ~ /action=ZOOM_OUT/) n -= steps
            }
            END { print n + 0, reset + 0, saw + 0, first_mag + 0, last_mag + 0 }' "$CHUNK" 2>/dev/null)
        offset=$size
        set -- $parsed
        n=${1:-0}
        reset=${2:-0}
        saw=${3:-0}
        first_mag=${4:--1}
        last_mag=${5:--1}
        case "$n" in ''|*[!0-9-]*) n=0 ;; esac
        case "$first_mag" in ''|*[!0-9-]*) first_mag=-1 ;; esac
        case "$last_mag" in ''|*[!0-9-]*) last_mag=-1 ;; esac
        case "$reset:$saw" in [01]:[01]) ;; *) reset=0; saw=0 ;; esac
        read_factor
        if [ -n "$last_written_factor" ] && [ "$factor" != "$last_written_factor" ]; then
            # The MMI menu wrote a local scale: re-anchor the wheel map there.
            mag_anchor=""
            anchor_scale=$factor
            last_written_factor=$factor
        fi
        mag=$last_mag
        if [ "$reset" = 1 ] || [ "$saw" = 1 ]; then
            mag_anchor=""
            anchor_scale=$DEFAULT_SCALE
            if [ "$factor" != "$DEFAULT_SCALE" ]; then
                factor=$DEFAULT_SCALE
                write_factor
            fi
        fi
        if [ "$MAP" = absolute ]; then
            if [ "$reset" = 0 ] && [ "$last_mag" -ge 0 ]; then
                if [ -z "$mag_anchor" ] || [ "$mag_anchor" -lt 0 ]; then
                    mag_anchor=$first_mag
                    [ "$mag_anchor" -ge 0 ] || mag_anchor=$last_mag
                    anchor_scale=$factor
                fi
                next=$(awk -v mag="$last_mag" -v a="$mag_anchor" -v base="${anchor_scale:-$DEFAULT_SCALE}" \
                    -v lo="$MIN_SCALE" -v hi="$MAX_SCALE" -v mmax="$MAG_MAX" 'BEGIN {
                        if (mag >= a) {
                            den = mmax - a;
                            if (den <= 0) f = base;
                            else f = base + (mag - a) / den * (lo - base);
                        } else {
                            den = a;
                            if (den <= 0) f = base;
                            else f = base + (a - mag) / den * (hi - base);
                        }
                        if (f < lo) f = lo;
                        if (f > hi) f = hi;
                        printf "%.3f", f;
                    }')
                if [ "$next" != "$factor" ]; then
                    factor=$next
                    write_factor
                fi
            fi
        elif [ "$reset" = 0 ] && [ "$n" -ne 0 ]; then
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
    $TICK_CMD
done

cleanup
rm -f "$RESTART" 2>/dev/null || true
