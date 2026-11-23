#!/bin/sh
# Reload only the RGI renderer/overlay. The CarPlay second screen keeps running.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/eso/bin
export PATH

APPLY_PREFIX=${CARPLAY_APPLY_PREFIX:-}
RUNTIME=${CARPLAY_RGI_RUNTIME:-$APPLY_PREFIX/mnt/app/root/carplay-altscreen}
STATE=$RUNTIME/state
SUPERVISOR=$RUNTIME/bin/mirror/rgi_supervisor.sh
TMP_ROOT=${CARPLAY_RGI_TMP:-$APPLY_PREFIX/tmp}
SUP_PIDFILE=$TMP_ROOT/altscreen_rgi_supervisor.pid
CHILD_PIDFILE=$TMP_ROOT/altscreen_rgi_renderer.pid
LOG=$TMP_ROOT/maneuver_render.log
WAIT_SECONDS=${CARPLAY_RGI_RELOAD_WAIT_SECONDS:-8}

pid_alive() {
    case "${1:-}" in ''|*[!0-9]*) return 1 ;; esac
    kill -0 "$1" 2>/dev/null
}

state_value() {
    printf '%s\n' "$1" | awk -F= -v key="$2" '$1 == key { print $2; exit }'
}

rgi_state=$(cat "$STATE/rgi.conf" 2>/dev/null || true)
rgi_mode=$(state_value "$rgi_state" mode)

echo "RGI_HOT_RELOAD=STOP_OLD mode=${rgi_mode:-unknown}"
supervisor_pid=$(cat "$SUP_PIDFILE" 2>/dev/null || true)
child_pid=$(cat "$CHILD_PIDFILE" 2>/dev/null || true)

if pid_alive "$supervisor_pid"; then
    kill -TERM "$supervisor_pid" 2>/dev/null || true
fi

n=0
while pid_alive "$supervisor_pid" && [ "$n" -lt 4 ]; do
    sleep 1
    n=$((n + 1))
done

if pid_alive "$supervisor_pid"; then
    kill -KILL "$supervisor_pid" 2>/dev/null || true
fi
if pid_alive "$child_pid"; then
    kill -TERM "$child_pid" 2>/dev/null || true
fi
rm -f "$SUP_PIDFILE" "$CHILD_PIDFILE"

case "$rgi_mode" in
    ''|off)
        echo "RGI_HOT_RELOAD=PASS mode=off second_screen_restarted=NO"
        exit 0
        ;;
esac

[ -f "$STATE/rgi.disabled" ] && {
    echo "RGI_HOT_RELOAD=PASS mode=disabled second_screen_restarted=NO"
    exit 0
}
[ -x "$SUPERVISOR" ] || {
    echo "RGI_HOT_RELOAD=FAIL reason=supervisor_missing path=$SUPERVISOR"
    exit 1
}

echo "RGI_HOT_RELOAD=START_NEW mode=$rgi_mode"
(
    exec /bin/sh "$SUPERVISOR" 9>&-
) >> "$LOG" 2>&1 &
launch_pid=$!

n=0
while [ "$n" -lt "$WAIT_SECONDS" ]; do
    pid_alive "$launch_pid" || break
    current=$(cat "$SUP_PIDFILE" 2>/dev/null || true)
    pid_alive "$current" && break
    sleep 1
    n=$((n + 1))
done

current=$(cat "$SUP_PIDFILE" 2>/dev/null || true)
if ! pid_alive "$launch_pid"; then
    echo "RGI_HOT_RELOAD=FAIL reason=supervisor_exited"
    tail -n 30 "$LOG" 2>/dev/null || true
    exit 1
fi
echo "RGI_HOT_RELOAD=PASS mode=$rgi_mode pid=${current:-$launch_pid} second_screen_restarted=NO"
exit 0
