#!/bin/sh
# Seamless CarPlay AltScreen <-> MMI Mirror mode switch.
#
# Both modes use the already-loaded CarPlay AltScreen HMI JAR and native hook.
# Only the renderer processes and their BaseVideo demand markers change.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/eso/bin
export PATH

TESTING=${CARPLAY_HOT_MODE_TESTING:-0}
PREFIX=${CARPLAY_HOT_MODE_ROOT:-}
TMP_ROOT=${CARPLAY_HOT_MODE_TMP:-$PREFIX/tmp}
if [ "$TESTING" = 1 ]; then
    RUNTIME_DIR=${CARPLAY_HOT_MODE_RUNTIME_DIR:-$TMP_ROOT/runtime}
    LOG_DIR=${CARPLAY_HOT_MODE_LOG_DIR:-$TMP_ROOT/logs}
else
    RUNTIME_DIR=${CARPLAY_HOT_MODE_RUNTIME_DIR:-/ramdisk/var/run}
    LOG_DIR=${CARPLAY_HOT_MODE_LOG_DIR:-/tmp}
fi
ALT_ROOT=${CARPLAY_HOT_MODE_ALT_ROOT:-$PREFIX/mnt/app/root/carplay-altscreen}
MIRROR_ROOT=${CARPLAY_HOT_MODE_MIRROR_ROOT:-$PREFIX/mnt/app/root/mmi-mirror}
MODE_STORE=${CARPLAY_HOT_MODE_STORE:-$PREFIX/mnt/app/root/carplay-mode}
SELECTED=$MODE_STORE/selected
HOT_SELECTED=$MODE_STORE/hot.selected

ALT_START=$ALT_ROOT/bin/mirror/stream_supervisor.sh
ALT_STOP=$ALT_ROOT/bin/mirror/stop_vehicle.sh
MIRROR_START=$MIRROR_ROOT/scripts/start_mmi_mirror.sh

MIRROR_ACTIVE=$TMP_ROOT/mmi-mirror-active
MIRROR_READY=$TMP_ROOT/mmi-mirror-basevideo.ready
ALT_ACTIVE=$TMP_ROOT/mmi-altscreen-active
ALT_READY=$TMP_ROOT/mmi-altscreen-basevideo.ready
ALT_STOP_GUARD=$TMP_ROOT/altscreen_mirror.stop.requested

HOT_MIRROR_PID=$TMP_ROOT/carplay-hot-mirror.pid
HOT_ALT_PID=$TMP_ROOT/carplay-hot-alt.pid
HOT_ALIAS_PID=$TMP_ROOT/carplay-hot-alias.pid
HOT_LOCK=$RUNTIME_DIR/carplay-hot-mode.lock

usage() {
    echo "usage: carplay_hot_mode.sh switch <alt|mirror>"
    echo "       carplay_hot_mode.sh status"
}

say() {
    echo "$*"
}

ensure_runtime_dir() {
    mkdir -p "$RUNTIME_DIR" 2>/dev/null || return 1
    [ -d "$LOG_DIR" ] || mkdir -p "$LOG_DIR" 2>/dev/null || return 1
    return 0
}

is_pid_alive() {
    case "${1:-}" in ''|*[!0-9]*) return 1 ;; esac
    kill -0 "$1" 2>/dev/null
}

read_pid() {
    cat "$1" 2>/dev/null || true
}

current_mode() {
    if [ -f "$HOT_SELECTED" ]; then
        cat "$HOT_SELECTED" 2>/dev/null || true
    elif [ -f "$SELECTED" ]; then
        cat "$SELECTED" 2>/dev/null || true
    fi
}

mode_store_on_device() {
    [ "$TESTING" != 1 ] && [ -z "$PREFIX" ] && [ -d /mnt/app ]
}

mount_mode_store_rw() {
    mode_store_probe=$MODE_STORE/.carplay-hot-write-test.$$
    mkdir -p "$MODE_STORE" 2>/dev/null || return 1
    touch "$mode_store_probe" 2>/dev/null && {
        rm -f "$mode_store_probe" 2>/dev/null || true
        return 0
    }
    mount -uw /mnt/app >/dev/null 2>&1 || true
    touch "$mode_store_probe" 2>/dev/null || return 1
    rm -f "$mode_store_probe" 2>/dev/null || true
    return 0
}

mount_mode_store_ro() {
    mode_store_on_device || return 0
    mount -ur /mnt/app >/dev/null 2>&1 || true
    return 0
}

write_mode() {
    mode=$1
    if mode_store_on_device; then
        mount_mode_store_rw || return 1
        trap 'mount_mode_store_ro' 0 1 2 15
    fi
    mkdir -p "$MODE_STORE" 2>/dev/null || {
        mount_mode_store_ro
        return 1
    }
    printf '%s\n' "$mode" > "$HOT_SELECTED" || {
        mount_mode_store_ro
        return 1
    }
    printf '%s\n' "$mode" > "$SELECTED" || {
        mount_mode_store_ro
        return 1
    }
    sync 2>/dev/null || true
    mount_mode_store_ro
    trap - 0 1 2 15
    return 0
}

lock_acquire() {
    if mkdir "$HOT_LOCK" 2>/dev/null; then
        echo "$$" > "$HOT_LOCK/pid" 2>/dev/null || true
        HOT_LOCK_HELD=1
        return 0
    fi
    old=$(read_pid "$HOT_LOCK/pid")
    if is_pid_alive "$old"; then
        say "HOT_SWITCH=REFUSED reason=BUSY pid=$old"
        return 1
    fi
    rm -f "$HOT_LOCK/pid" 2>/dev/null || true
    rmdir "$HOT_LOCK" 2>/dev/null || true
    mkdir "$HOT_LOCK" 2>/dev/null || return 1
    echo "$$" > "$HOT_LOCK/pid" 2>/dev/null || true
    HOT_LOCK_HELD=1
    return 0
}

lock_release() {
    [ "${HOT_LOCK_HELD:-0}" = 1 ] || return 0
    rm -f "$HOT_LOCK/pid" 2>/dev/null || true
    rmdir "$HOT_LOCK" 2>/dev/null || true
    HOT_LOCK_HELD=0
}

stop_alias_watcher() {
    pid=$(read_pid "$HOT_ALIAS_PID")
    if is_pid_alive "$pid"; then kill -TERM "$pid" 2>/dev/null || true; fi
    rm -f "$HOT_ALIAS_PID" "$ALT_ACTIVE" "$ALT_READY" 2>/dev/null || true
}

start_alias_watcher() {
    mirror_pid=$1
    stop_alias_watcher
    (
        while is_pid_alive "$mirror_pid"; do
            if [ -f "$MIRROR_ACTIVE" ]; then
                : > "$ALT_ACTIVE" 2>/dev/null || true
            else
                rm -f "$ALT_ACTIVE" 2>/dev/null || true
            fi
            if [ -f "$MIRROR_READY" ]; then
                : > "$ALT_READY" 2>/dev/null || true
            else
                rm -f "$ALT_READY" 2>/dev/null || true
            fi
            sleep 1
        done
        rm -f "$ALT_ACTIVE" "$ALT_READY" 2>/dev/null || true
    ) > "$LOG_DIR/carplay-hot-alias.log" 2>&1 &
    echo "$!" > "$HOT_ALIAS_PID" 2>/dev/null || true
    [ ! -f "$MIRROR_ACTIVE" ] || : > "$ALT_ACTIVE" 2>/dev/null || true
    [ ! -f "$MIRROR_READY" ] || : > "$ALT_READY" 2>/dev/null || true
}

stop_alt() {
    say "HOT_STOP=ALT"
    if [ -x "$ALT_STOP" ]; then
        /bin/sh "$ALT_STOP" > "$LOG_DIR/carplay-hot-alt-stop.log" 2>&1 || true
    fi
    pid=$(read_pid "$HOT_ALT_PID")
    if is_pid_alive "$pid"; then
        kill -TERM "$pid" 2>/dev/null || true
        sleep 1
        is_pid_alive "$pid" && kill -KILL "$pid" 2>/dev/null || true
    fi
    rm -f "$HOT_ALT_PID" "$ALT_ACTIVE" "$ALT_READY" 2>/dev/null || true
}

start_alt() {
    say "HOT_START=ALT"
    rm -f "$ALT_STOP_GUARD"
    # The AltScreen supervisor normally starts at boot and keeps watching the
    # stop guard. Removing the guard resumes the existing alt display; starting
    # a second supervisor would exit at once and be mistaken for a failure,
    # which used to fall through to the full mode path and a head-unit reboot.
    alt_sup_pid=$(cat "$TMP_ROOT/altscreen_stream_supervisor.pid" 2>/dev/null | head -n 1)
    case "$alt_sup_pid" in ''|*[!0-9]*) alt_sup_pid= ;; esac
    if { [ -n "$alt_sup_pid" ] && is_pid_alive "$alt_sup_pid"; } || [ -f "$ALT_ACTIVE" ]; then
        n=0
        while [ "$n" -lt 8 ]; do
            [ -f "$ALT_ACTIVE" ] && break
            sleep 1
            n=$((n + 1))
        done
        if [ -f "$ALT_ACTIVE" ]; then
            say "HOT_START=ALT action=RESUMED supervisor_pid=${alt_sup_pid:-unknown}"
            return 0
        fi
    fi
    [ -x "$ALT_START" ] || {
        say "HOT_START=FAIL mode=alt reason=supervisor_missing"
        return 1
    }
    (
        exec /bin/sh "$ALT_START" 9>&-
    ) > "$LOG_DIR/carplay-hot-alt-start.log" 2>&1 &
    pid=$!
    echo "$pid" > "$HOT_ALT_PID" 2>/dev/null || true
    n=0
    while [ "$n" -lt 8 ]; do
        [ -f "$ALT_ACTIVE" ] && break
        is_pid_alive "$pid" || break
        sleep 1
        n=$((n + 1))
    done
    if [ -f "$ALT_ACTIVE" ]; then
        say "HOT_START=ALT action=STARTED pid=$pid"
        return 0
    fi
    tail -40 "$LOG_DIR/carplay-hot-alt-start.log" 2>/dev/null || true
    say "HOT_START=FAIL mode=alt reason=startup_probe"
    return 1
}

stop_mirror() {
    say "HOT_STOP=MIRROR"
    : > "$ALT_STOP_GUARD" 2>/dev/null || true
    stop_alias_watcher
    pid=$(read_pid "$HOT_MIRROR_PID")
    if command -v slay >/dev/null 2>&1 && [ "$TESTING" != 1 ]; then
        slay -f -v mmi-mirror-display >/dev/null 2>&1 || true
    fi
    if is_pid_alive "$pid"; then
        kill -TERM "$pid" 2>/dev/null || true
        sleep 1
        is_pid_alive "$pid" && kill -KILL "$pid" 2>/dev/null || true
    fi
    rm -f "$HOT_MIRROR_PID" "$MIRROR_ACTIVE" "$MIRROR_READY" \
          "$ALT_ACTIVE" "$ALT_READY" 2>/dev/null || true
}

start_mirror() {
    say "HOT_START=MIRROR"
    rm -f "$ALT_STOP_GUARD"
    [ -x "$MIRROR_START" ] || {
        say "HOT_START=FAIL mode=mirror reason=launcher_missing"
        return 1
    }
    rm -f "$MIRROR_ACTIVE" "$MIRROR_READY" "$ALT_ACTIVE" "$ALT_READY"
    (
        exec /bin/sh "$MIRROR_START"
    ) > "$LOG_DIR/carplay-hot-mirror-start.log" 2>&1 &
    pid=$!
    echo "$pid" > "$HOT_MIRROR_PID" 2>/dev/null || true

    n=0
    while [ "$n" -lt 8 ]; do
        is_pid_alive "$pid" || break
        [ -f "$MIRROR_ACTIVE" ] && break
        sleep 1
        n=$((n + 1))
    done
    if ! is_pid_alive "$pid" || [ ! -f "$MIRROR_ACTIVE" ]; then
        tail -40 "$LOG_DIR/carplay-hot-mirror-start.log" 2>/dev/null || true
        rm -f "$HOT_MIRROR_PID"
        say "HOT_START=FAIL mode=mirror reason=startup_probe"
        return 1
    fi
    start_alias_watcher "$pid"
    say "HOT_RGI=MIRROR_MODE_DISABLED"
    return 0
}

rollback_mode() {
    previous=$1
    say "HOT_ROLLBACK=$previous"
    stop_mirror
    stop_alt
    if [ "$previous" = mirror ]; then
        start_mirror || return 1
    else
        start_alt || return 1
    fi
    write_mode "$previous" || return 1
    return 0
}

switch_mode() {
    target=$1
    case "$target" in alt|mirror) ;; *) usage; return 2 ;; esac
    ensure_runtime_dir || return 1
    lock_acquire || return 1
    previous=$(current_mode)
    [ -n "$previous" ] || previous=alt
    if [ "$previous" = "$target" ]; then
        write_mode "$target" || { lock_release; return 1; }
        say "HOT_SWITCH=PASS from=$previous to=$target action=NOOP"
        lock_release
        return 0
    fi

    if [ "$target" = mirror ]; then
        stop_alt
        if ! start_mirror; then
            rollback_mode "$previous"
            lock_release
            say "HOT_SWITCH=FAIL from=$previous to=$target rollback=$previous"
            return 1
        fi
    else
        stop_mirror
        if ! start_alt; then
            rollback_mode "$previous"
            lock_release
            say "HOT_SWITCH=FAIL from=$previous to=$target rollback=$previous"
            return 1
        fi
    fi

    write_mode "$target" || {
        rollback_mode "$previous"
        lock_release
        return 1
    }
    say "HOT_SWITCH=PASS from=$previous to=$target jar_replaced=NO reboot_required=NO"
    lock_release
    return 0
}

show_status() {
    mode=$(current_mode)
    echo "HOT_MODE_SELECTED=${mode:-unknown}"
    echo "HOT_ALT_SUPERVISOR=$([ -x "$ALT_START" ] && echo INSTALLED || echo MISSING)"
    echo "HOT_MIRROR_LAUNCHER=$([ -x "$MIRROR_START" ] && echo INSTALLED || echo MISSING)"
    echo "HOT_MIRROR_ACTIVE=$([ -f "$MIRROR_ACTIVE" ] && echo YES || echo NO)"
    echo "HOT_ALT_ACTIVE=$([ -f "$ALT_ACTIVE" ] && echo YES || echo NO)"
    echo "HOT_JAR_REPLACED=NO"
    echo "HOT_REBOOT_REQUIRED=NO"
}

case "${1:-}" in
    switch)
        [ $# -eq 2 ] || { usage; exit 2; }
        switch_mode "$2"
        ;;
    status)
        show_status
        ;;
    *)
        usage
        exit 2
        ;;
esac
