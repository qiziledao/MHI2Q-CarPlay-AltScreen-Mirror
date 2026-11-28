#!/bin/sh
# Shared logging and result helpers for CarPlay V6.
# This file is sourced by the installer, restore engine and diagnostics tools.

V6_LOG_VOLUME=${V6_VOLUME:-}
if [ -z "$V6_LOG_VOLUME" ]; then
    for v6_log_candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
        if [ -d "$v6_log_candidate/Toolbox" ]; then
            V6_LOG_VOLUME=$v6_log_candidate
            break
        fi
    done
fi

V6_LOG_ROOT=${V6_LOG_ROOT:-${V6_LOG_VOLUME}/MMI-Cockpit-Carplay/logs/v6}

v6_ensure_dirs() {
    for v6_ensure_dir in "$@"; do
        [ -d "$v6_ensure_dir" ] && continue
        mkdir -p "$v6_ensure_dir" || return 1
    done
    return 0
}

# v6_begin_log <install|restore|diagnostics|refused>
v6_begin_log() {
    V6_ACTION=${1:-operation}
    v6_stamp=$(date +%Y%m%d_%H%M%S 2>/dev/null || echo unknown)
    V6_FLAT_TMP_LOGS=0
    if [ -n "$V6_LOG_VOLUME" ] && [ -d /proc/boot ] && [ -d "$V6_LOG_VOLUME" ]; then
        mount -uw "$V6_LOG_VOLUME" >/dev/null 2>&1 || true
    fi
    V6_OPDIR="$V6_LOG_ROOT/${V6_ACTION}_${v6_stamp}_$$"
    V6_LOG="$V6_OPDIR/${V6_ACTION}.log"
    V6_RESULT_FILE="$V6_OPDIR/RESULT.txt"
    V6_RECOVERY_FILE="$V6_OPDIR/RECOVERY.txt"
    if ! v6_ensure_dirs "$V6_OPDIR" 2>/dev/null; then
        # QNX /tmp is commonly a flat shmem namespace: it accepts files but
        # rejects mkdir. Use unique flat files and never create a /tmp directory.
        V6_LOG_ROOT=/tmp
        V6_OPDIR=/tmp
        V6_FLAT_TMP_LOGS=1
        v6_log_key="carplay_v6_${V6_ACTION}_${v6_stamp}_$$"
        V6_LOG="/tmp/${v6_log_key}.log"
        V6_RESULT_FILE="/tmp/${v6_log_key}_RESULT.txt"
        V6_RECOVERY_FILE="/tmp/${v6_log_key}_RECOVERY.txt"
    fi
    # QNX may terminate the shell when a special-builtin redirection fails.
    # Probe the chosen log first; fall back to a flat /tmp file, then to
    # console-only output.
    if ! ( : >> "$V6_LOG" ) 2>/dev/null; then
        V6_LOG_ROOT=/tmp
        V6_OPDIR=/tmp
        V6_FLAT_TMP_LOGS=1
        v6_log_key="carplay_v6_${V6_ACTION}_${v6_stamp}_$$"
        V6_LOG="/tmp/${v6_log_key}.log"
        V6_RESULT_FILE="/tmp/${v6_log_key}_RESULT.txt"
        V6_RECOVERY_FILE="/tmp/${v6_log_key}_RECOVERY.txt"
        if ! ( : >> "$V6_LOG" ) 2>/dev/null; then
            V6_LOG_ACTIVE=0
            exec 3>&1
            echo "WARNING: no writable log path; continuing with console output only" >&2
            return 0
        fi
    fi
    [ "$V6_FLAT_TMP_LOGS" = 1 ] ||
        printf '%s\n' "$V6_OPDIR" > "$V6_LOG_ROOT/latest_${V6_ACTION}.txt" 2>/dev/null || true
    exec 3>&1
    exec >> "$V6_LOG" 2>&1
    V6_LOG_ACTIVE=1
    v6_say "Log file: $V6_LOG"
    return 0
}

v6_say() {
    echo "$*"
    if [ "${V6_LOG_ACTIVE:-0}" = 1 ]; then
        echo "$*" >&3
    fi
}

# POSIX date on QNX may not support %s; awk normalizes a failed result to 0.
_v6_now() { date +%s 2>/dev/null | awk '{print $1+0}'; }

# v6_run <tag> <command...>
# Each command gets its own step log. The persistent main log receives the full
# step output, while the Green Menu only sees a short failure tail.
v6_run() {
    v6_run_tag=$1
    shift
    if [ "${V6_FLAT_TMP_LOGS:-0}" = 1 ]; then
        v6_run_file="/tmp/${v6_log_key}_${v6_run_tag}.log"
    else
        v6_run_file="$V6_OPDIR/${v6_run_tag}.log"
    fi
    v6_run_start=$(_v6_now)
    "$@" > "$v6_run_file" 2>&1
    v6_run_rc=$?
    v6_run_elapsed=unknown
    v6_run_end=$(_v6_now)
    if [ "$v6_run_start" -gt 0 ] && [ "$v6_run_end" -ge "$v6_run_start" ]; then
        v6_run_elapsed=$((v6_run_end - v6_run_start))
    fi
    {
        echo
        echo "===== STEP $v6_run_tag rc=$v6_run_rc elapsed=${v6_run_elapsed}s log=$v6_run_file ====="
        # The full step output already lives in $v6_run_file. Keeping a second
        # copy in the main log doubles SD writes; only failures need a tail here.
        [ "$v6_run_rc" -eq 0 ] || tail -n 120 "$v6_run_file"
        echo "===== END STEP $v6_run_tag ====="
    } >> "$V6_LOG"
    # Keep the Green Menu to one line per step; the full output stays in the
    # persistent log. Only a failure shows a short tail on screen.
    if [ "$v6_run_rc" -ne 0 ] && [ -s "$v6_run_file" ]; then
        echo "----- $v6_run_tag failed; last 12 lines -----" >&3
        tail -n 12 "$v6_run_file" >&3
        echo "----- end $v6_run_tag -----" >&3
    fi
    V6_LAST_STEP_LOG=$v6_run_file
    V6_LAST_STEP_RC=$v6_run_rc
    return "$v6_run_rc"
}

v6_summary() {
    printf '%s=%s\n' "$1" "$2" >> "$V6_RESULT_FILE"
}

v6_write_recovery() {
    {
        echo "CarPlay V6 recovery required"
        echo "time=$(date 2>/dev/null || echo unknown)"
        echo "reason=${1:-unknown}"
        echo "operation_log=$V6_LOG"
        echo
        echo "Green menu recovery:"
        echo "1. Insert the same V6 Toolbox SD card."
        echo "2. Open MQBCoding > Customization > CarPlay V6."
        echo "3. Press 'RESCUE - restore factory CarPlay' twice."
        echo "4. Wait for RESULT: SUCCESS."
        echo "5. Fully reboot the head unit."
        echo
        echo "Alternative full uninstall:"
        echo "Create MMI-Cockpit-Carplay/UNINSTALL on the SD card,"
        echo "then use 'UNINSTALL both - restore factory CarPlay'."
        echo
        echo "Do not repeatedly install or switch modes before recovery."
    } > "$V6_RECOVERY_FILE"
    chmod 644 "$V6_RECOVERY_FILE" 2>/dev/null || true
}

# v6_result <SUCCESS|FAILED_ROLLED_BACK|RECOVERY_REQUIRED|REFUSED> <text...>
v6_result() {
    v6_result_status=$1
    shift
    case "${v6_result_status}:${V6_ACTION:-operation}" in
        REFUSED:*|SUCCESS:diagnostics) v6_reboot_required=NO ;;
        *) v6_reboot_required=YES ;;
    esac
    if [ -n "${V6_REBOOT_OVERRIDE:-}" ]; then
        v6_reboot_required=$V6_REBOOT_OVERRIDE
    fi
    if [ "$v6_result_status" = SUCCESS ] &&
       [ "$v6_reboot_required" = YES ] &&
       [ "${V6_ACTION:-}" != install ] &&
       [ -d /proc/boot ]; then
        : > /tmp/.carplay_v6_restore_pending_boot 2>/dev/null || true
    fi
    {
        echo "result=$v6_result_status"
        echo "action=$V6_ACTION"
        echo "time=$(date 2>/dev/null || echo unknown)"
        echo "reason=$*"
        echo "log=$V6_LOG"
        echo "reboot_required=$v6_reboot_required"
    } >> "$V6_RESULT_FILE"
    v6_say ""
    v6_say "=============================================="
    v6_say " RESULT: $v6_result_status"
    v6_say " $*"
    v6_say " Log: $V6_LOG"
    if [ -s "$V6_RESULT_FILE" ]; then
        v6_say "----------------------------------------------"
        while IFS= read -r v6_result_line; do
            v6_say "$v6_result_line"
        done < "$V6_RESULT_FILE"
    fi
    if [ "$v6_result_status" = RECOVERY_REQUIRED ]; then
        v6_write_recovery "$*"
        v6_say " Recovery: $V6_RECOVERY_FILE"
    fi
    v6_say "=============================================="
}
