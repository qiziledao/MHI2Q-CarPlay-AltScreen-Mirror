#!/bin/sh
# Control the live offset applied by libmmi_rgi_offset.so.
#
# The library shifts the custom-RGI renderer's GL viewport every frame by the
# values in /tmp/rgi-offset.state, so the card moves without a renderer restart.
#
# Usage:
#   carplay_rgi_offset.sh nudge x|y <steps>   (5 px per step, sign allowed)
#   carplay_rgi_offset.sh set <dx> <dy>
#   carplay_rgi_offset.sh reset
#   carplay_rgi_offset.sh show
set -u

STATE=${ALT111_RGI_OFFSET_STATE:-/tmp/rgi-offset.state}
STEP_PX=5

read_state() {
    ox=0
    oy=0
    [ -f "$STATE" ] || return 0
    while IFS='=' read -r k v; do
        case "$k" in
            dx) ox=${v:-0} ;;
            dy) oy=${v:-0} ;;
        esac
    done < "$STATE" 2>/dev/null
    case "$ox" in ''|*[!0-9-]*) ox=0 ;; esac
    case "$oy" in ''|*[!0-9-]*) oy=0 ;; esac
}

write_state() {
    printf 'dx=%s\ndy=%s\n' "$1" "$2" > "$STATE.new" 2>/dev/null || return 1
    mv -f "$STATE.new" "$STATE" 2>/dev/null || { rm -f "$STATE.new"; return 1; }
    return 0
}

case "${1:-}" in
    nudge)
        axis=${2:-x}
        steps=${3:-0}
        case "$steps" in ''|*[!0-9-]*) echo "RGI_OFFSET=FAILED reason=bad_steps"; exit 2 ;; esac
        read_state
        delta=$((steps * STEP_PX))
        case "$axis" in
            x) ox=$((ox + delta)) ;;
            y) oy=$((oy + delta)) ;;
            *) echo "RGI_OFFSET=FAILED reason=bad_axis"; exit 2 ;;
        esac
        write_state "$ox" "$oy" || { echo "RGI_OFFSET=FAILED reason=write"; exit 1; }
        echo "RGI_OFFSET=dx=$ox dy=$oy"
        ;;
    set)
        dx=${2:-0}; dy=${3:-0}
        case "$dx$dy" in *[!0-9-]*) echo "RGI_OFFSET=FAILED reason=bad_value"; exit 2 ;; esac
        write_state "$dx" "$dy" || { echo "RGI_OFFSET=FAILED reason=write"; exit 1; }
        echo "RGI_OFFSET=dx=$dx dy=$dy"
        ;;
    reset)
        rm -f "$STATE" 2>/dev/null || true
        echo "RGI_OFFSET=RESET"
        ;;
    show)
        read_state
        echo "RGI_OFFSET=dx=$ox dy=$oy"
        ;;
    *)
        echo "usage: $0 nudge x|y <steps> | set <dx> <dy> | reset | show"
        exit 2
        ;;
esac
