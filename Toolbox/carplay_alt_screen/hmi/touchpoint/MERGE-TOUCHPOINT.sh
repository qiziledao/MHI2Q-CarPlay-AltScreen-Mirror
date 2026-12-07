#!/bin/sh
# Merge the donated touchpoint (触控点) classes into a V6 HMI JAR.
#
# The classes come from carplay_hook-touchpoint-donor.jar, the V4.2 tree's
# carplay_hook-basevideo3.jar built from the donated source
# (MHI2Q_INSIDE_5_0_8_BRANCH_TOUCHBUTTON_0E906D3_DONATED_TOUCHCURSOR_R7,
# see README.md).
#
# Modes:
#   (default)  the direct-display JAR shares the donor's HMI baseline.  Every
#              donor class outside the port set must be byte-identical, and the
#              donor CarPlayHook (which already drives the engine) is used.
#   --overlay  the MMI Mirror / RGI JARs are older HMI builds.  Only the
#              dependency classes are checked, the port set also carries the
#              framework classes those builds lack (Log, StateFile), and the
#              target's own CarPlayHook is kept; the build then adds the
#              lifecycle calls with OldHookTouchpointPatch.
#
# Usage: sh MERGE-TOUCHPOINT.sh [--overlay] [target.jar]
set -eu
LC_ALL=C
export LC_ALL
TZ=UTC
export TZ

MODE=full
if [ "${1:-}" = "--overlay" ]; then
    MODE=overlay
    shift
fi

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 2
ROOT=$(CDPATH= cd -- "$HERE/../../../.." && pwd) || exit 2
DONOR=${TOUCHPOINT_DONOR_JAR:-$HERE/carplay_hook-touchpoint-donor.jar}
TARGET=${1:-$ROOT/Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar}
JAR=${JAR:-}

if [ -z "$JAR" ]; then
    if [ -z "${JAVA8_HOME:-}" ]; then
        JAVA8_HOME=$(CDPATH= cd -- "$(dirname -- "$(command -v javac)")/.." && pwd)
    fi
    if [ -x "$JAVA8_HOME/bin/jar" ]; then
        JAR="$JAVA8_HOME/bin/jar"
    elif command -v jar >/dev/null 2>&1; then
        JAR=jar
    else
        echo "FAIL: jar tool not found (set JAVA8_HOME)" >&2
        exit 1
    fi
fi

[ -s "$DONOR" ] || { echo "FAIL: donor jar missing: $DONOR" >&2; exit 1; }
[ -s "$TARGET" ] || { echo "FAIL: target jar missing: $TARGET" >&2; exit 1; }

WORK=$(mktemp -d "${TMPDIR:-/tmp}/cpv6-touchpoint.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' 0 1 2 15
mkdir -p "$WORK/donor" "$WORK/target"
(cd "$WORK/donor" && "$JAR" xf "$DONOR")
(cd "$WORK/target" && "$JAR" xf "$TARGET")

is_port_class() {
    case "$1" in
        ./com/luka/carplay/touchpoint/*.class) return 0 ;;
        ./com/luka/carplay/cursor/CursorController.class) return 0 ;;
        ./com/luka/carplay/cursor/CursorController\$PointerInput.class) return 0 ;;
        ./com/luka/carplay/framework/Log.class) return 0 ;;
        ./com/luka/carplay/framework/StateFile.class) return 0 ;;
        ./com/luka/carplay/framework/StateFile\$Entry.class) return 0 ;;
        ./com/luka/carplay/framework/StateFile\$1.class) return 0 ;;
    esac
    if [ "$MODE" = full ]; then
        case "$1" in
            ./com/luka/carplay/CarPlayHook.class) return 0 ;;
            ./com/luka/carplay/CarPlayHook\$2.class) return 0 ;;
            ./com/luka/carplay/CarPlayHook\$3.class) return 0 ;;
        esac
    fi
    return 1
}

if [ "$MODE" = full ]; then
    # The donor may only differ in the port set; anything else means a
    # different HMI baseline and would silently regress other hooks.
    MISMATCH="$WORK/mismatch"
    : > "$MISMATCH"
    (
        cd "$WORK/donor"
        find . -name '*.class' | while IFS= read -r rel; do
            is_port_class "$rel" && continue
            [ -f "$WORK/target/$rel" ] && cmp -s "$rel" "$WORK/target/$rel" && continue
            printf '%s\n' "$rel" >> "$MISMATCH"
        done
    )
    if [ -s "$MISMATCH" ]; then
        echo "FAIL: donor and target HMI baselines differ:" >&2
        sed -n '1,10p' "$MISMATCH" >&2
        exit 1
    fi
else
    # Overlay: the touchpad event relay must be the same class the donor was
    # built against, and the target hook must expose getFrameworkAccess().
    for rel in \
        ./de/audi/app/terminalmode/dsi/carplay/CarplayDSILifecycleController\$TerminalModeDSIKeyEventsController.class \
        ./de/audi/app/terminalmode/dsi/carplay/CarplayDSILifecycleController\$TerminalModeDSIKeyEventsController\$1.class \
        ./com/luka/carplay/CarPlayHook.class
    do
        [ -f "$WORK/target/$rel" ] ||
            { echo "FAIL: overlay target lacks $rel" >&2; exit 1; }
    done
    for rel in \
        ./de/audi/app/terminalmode/dsi/carplay/CarplayDSILifecycleController\$TerminalModeDSIKeyEventsController.class \
        ./de/audi/app/terminalmode/dsi/carplay/CarplayDSILifecycleController\$TerminalModeDSIKeyEventsController\$1.class
    do
        cmp -s "$WORK/donor/$rel" "$WORK/target/$rel" ||
            { echo "FAIL: touchpad event relay differs: $rel" >&2; exit 1; }
    done
fi

count=0
(
    cd "$WORK/donor"
    find . -name '*.class' | while IFS= read -r rel; do
        is_port_class "$rel" || continue
        mkdir -p "$WORK/target/$(dirname "$rel")"
        cp "$rel" "$WORK/target/$rel"
    done
)
count=$(cd "$WORK/donor" && find . -name '*.class' | while IFS= read -r rel; do is_port_class "$rel" && echo x; done | wc -l | awk '{print $1+0}')

(
    cd "$WORK/target"
    find . -exec touch -t 198001010000.00 {} +
    "$JAR" cf "$TARGET.new" .
)
mv -f "$TARGET.new" "$TARGET"

if [ "$MODE" = overlay ]; then
    echo "MERGE_TOUCHPOINT_OVERLAY=PASS classes=$count target=$(basename "$TARGET")"
else
    echo "MERGE_TOUCHPOINT=PASS classes=$count target=$(basename "$TARGET")"
fi
