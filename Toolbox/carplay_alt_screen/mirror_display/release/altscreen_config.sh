#!/bin/sh
# altscreen_config.sh - V4.1 config framework.
#
# Two layers, each with one job:
#   sync     wait for the SD card, copy config.ini verbatim and mirror RGI/ into
#            the car (an AltScreen card without RGI/ clears the in-car packs, see
#            cfg_sync_rgi).  It judges nothing about any feature.
#   modules  altscreen_config_<name>.sh, run in CONFIG_MODULES order.  A module
#            reads only its own config section (and its own SD content) and
#            writes only state/<name>.conf.  It may depend on another module only
#            through that module's published state file, declared in
#            cfg_depends_<name>; modules never call each other.
#
# Shared rules every module follows (helpers below):
#   parse     INI; ";" or "#" starts a comment anywhere on a line; section and key names are
#             case-insensitive; unknown keys are ignored; booleans accept
#             true/false on/off 1/0 yes/no.  An unreadable value keeps the
#             module default and is named in the module's log line.
#   output    state/<name>.conf, key=value lines: module, version, source, the
#             module's own keys, result, and eof=1 last.  Readers treat a file
#             without the final eof=1 as absent and use the same defaults.
#   fallback  a failed module keeps its previous state file; with none, its
#             defaults are written with result=fallback.  Other modules run on.
#   log       one CONFIG_SYNC line per run, one CONFIG_<NAME> line per module.
#   writes    /mnt/app is remounted writable only when a file actually changes.
#
# usage: altscreen_config.sh boot [--then <script>]  wait + sync + modules, then exec <script>
#        altscreen_config.sh resolve                  modules only, no wait or sync
#          (INSTALL runs it in its staging tree: ALT111_RUNTIME_DIR=<stage>,
#           ALT111_RGI_PUBLISH_DIR=<final>/RGI, ALT111_CONFIG_SOURCE=install)
PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/bin:/usr/bin:/mnt/app/armle/bin:/eso/bin
export PATH

HERE=$(CDPATH= cd "${0%/*}" 2>/dev/null && pwd) || exit 2
if [ -n "${ALT111_RUNTIME_DIR:-}" ]; then
  RUNTIME_DIR=$ALT111_RUNTIME_DIR
else
  RUNTIME_DIR=$(CDPATH= cd "$HERE/../.." 2>/dev/null && pwd) || RUNTIME_DIR="$HERE/../.."
fi
CFG="$RUNTIME_DIR/config.ini"
RGI_DIR="$RUNTIME_DIR/RGI"
# Where readers will find RGI/: differs from RGI_DIR only when INSTALL resolves
# inside its staging tree before publishing it.
RGI_PUBLISH_DIR=${ALT111_RGI_PUBLISH_DIR:-$RGI_DIR}
STATE_DIR="$RUNTIME_DIR/state"
TMP_ROOT=${ALT111_MIRROR_TMP_ROOT:-/tmp}
STOP_GUARD="$TMP_ROOT/altscreen_mirror.stop.requested"
PIDFILE="$TMP_ROOT/altscreen_config.pid"
SD_ROOTS="${ALT111_SD_ROOTS:-/net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1}"
SD_WAIT=${ALT111_CONFIG_SD_WAIT:-60}
case "$SD_WAIT" in ''|*[!0-9]*) SD_WAIT=60 ;; esac
# Seconds to look again before an AltScreen SD card without RGI/ clears the
# in-car packs (cfg_sync_rgi).
RGI_RECHECK=${ALT111_CONFIG_RGI_RECHECK_S:-1}
case "$RGI_RECHECK" in ''|*[!0-9]*) RGI_RECHECK=1 ;; esac
CONFIG_MODULES="screen card rgi siri touchpad"

CFG_SD=""
CFG_SOURCE=default
# Modules run in subshells, so "we remounted /mnt/app writable" lives in a flat
# /tmp marker file the parent can see, not in a shell variable.
CFG_RW_MARK="$TMP_ROOT/altscreen_config.rw"

# ---------------------------------------------------------------- mount
# /mnt/app is read-only in operation.  Off the car (host tests) these are no-ops.
cfg_on_car() { [ -z "${ALT111_RUNTIME_DIR:-}" ] && [ -d /proc/boot ] && [ -d /mnt/app ]; }
cfg_need_rw() {
  [ -f "$CFG_RW_MARK" ] && return 0
  if cfg_on_car; then mount -uw /mnt/app 2>/dev/null || return 1; fi
  : > "$CFG_RW_MARK" 2>/dev/null || true
}
cfg_done_rw() {
  [ -f "$CFG_RW_MARK" ] || return 0
  if cfg_on_car; then mount -ur /mnt/app 2>/dev/null || echo "CONFIG_SYNC=WARN stage=mount_ro_restore"; fi
  rm -f "$CFG_RW_MARK" 2>/dev/null || true
}

# ---------------------------------------------------------------- shared helpers
# Case mapping uses awk, never tr: on the car the tr found first in PATH
# (/mnt/app/armle/usr/bin/tr) intermittently dies with SIGSEGV ("Memory fault",
# 2026-11-03 logs), which silently turned a section/key name into "" and made
# that setting fall back to its default.
cfg_lower() { printf '%s\n' "$1" | awk '{ printf "%s", tolower($0) }'; }

# cfg_ini <section> <key>: the last value of <key> in [<section>] of the in-car
# config.ini, trimmed; prints nothing when the file, section or key is absent.
# Same rules as the native reader it replaced (secure/alt_config.c up to V4.1):
# ';' or '#' anywhere starts a comment, names are trimmed and case-insensitive.
cfg_ini() {
  [ -f "$CFG" ] || return 0
  awk -v sec="$(cfg_lower "$1")" -v key="$(cfg_lower "$2")" '
    BEGIN { cur = ""; val = ""; hit = 0 }
    {
      line = $0
      c = index(line, ";"); if (c > 0) line = substr(line, 1, c - 1)
      c = index(line, "#"); if (c > 0) line = substr(line, 1, c - 1)
      sub(/\r$/, "", line); sub(/^[ \t\r]+/, "", line); sub(/[ \t\r]+$/, "", line)
      if (line == "") next
      if (substr(line, 1, 1) == "[") {
        cur = tolower(substr(line, 2)); sub(/\].*$/, "", cur)
        sub(/^[ \t]+/, "", cur); sub(/[ \t]+$/, "", cur)
        next
      }
      if (cur != sec) next
      eq = index(line, "="); if (eq == 0) next
      k = tolower(substr(line, 1, eq - 1)); sub(/^[ \t]+/, "", k); sub(/[ \t]+$/, "", k)
      if (k != key) next
      v = substr(line, eq + 1); sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v)
      val = v; hit = 1
    }
    END { if (hit) print val }' "$CFG" 2>/dev/null
}

# cfg_ini_alias <section> <key> <old_section> <old_key>: like cfg_ini, but when
# the new key is absent the V4.0 name is still accepted.  Returns 3 when the
# value came from the old name (modules list those keys as alias= in their log).
cfg_ini_alias() {
  cfg_alias_v=$(cfg_ini "$1" "$2")
  if [ -n "$cfg_alias_v" ]; then printf '%s\n' "$cfg_alias_v"; return 0; fi
  cfg_alias_v=$(cfg_ini "$3" "$4")
  [ -n "$cfg_alias_v" ] || return 0
  printf '%s\n' "$cfg_alias_v"
  return 3
}

# cfg_bool <raw> <default>: prints 1 or 0.  Returns 2 when <raw> is present but
# unreadable (the default is printed and the caller names the key in its log).
cfg_bool() {
  case "$(cfg_lower "$1")" in
    '') echo "$2"; return 0 ;;
    1|true|on|yes) echo 1; return 0 ;;
    0|false|off|no) echo 0; return 0 ;;
    *) echo "$2"; return 2 ;;
  esac
}

# State file writer.  The candidate is built in flat /tmp (written directly, no
# rename there), compared with the published file, and only copied into
# state/ (via .new + mv, which /mnt/app supports) when it differs.
cfg_state_begin() {
  CFG_STATE_MODULE=$1
  CFG_STATE_TMP="$TMP_ROOT/altscreen_config_$1.conf"
  { printf 'module=%s\n' "$1"; printf 'version=1\n'; printf 'source=%s\n' "$CFG_SOURCE"; } > "$CFG_STATE_TMP" || return 1
}
cfg_state_put() { printf '%s=%s\n' "$1" "$2" >> "$CFG_STATE_TMP"; }
cfg_state_commit() {
  printf 'result=%s\neof=1\n' "$1" >> "$CFG_STATE_TMP" || return 1
  cfg_publish "$CFG_STATE_TMP" "$STATE_DIR/$CFG_STATE_MODULE.conf"
  cfg_publish_rc=$?
  rm -f "$CFG_STATE_TMP" 2>/dev/null || true
  return "$cfg_publish_rc"
}
# cfg_publish <src> <dst>: copy only when different; 0 = in place.
cfg_publish() {
  if [ -f "$2" ] && cmp -s "$1" "$2"; then return 0; fi
  cfg_need_rw || return 1
  [ -d "${2%/*}" ] || mkdir -p "${2%/*}" 2>/dev/null || return 1
  cp "$1" "$2.new" 2>/dev/null && mv "$2.new" "$2" 2>/dev/null && return 0
  rm -f "$2.new" 2>/dev/null || true
  return 1
}
# cfg_marker <path> <present 1|0>: keep a flag file in step, writing only on change.
cfg_marker() {
  if [ "$2" = 1 ]; then
    [ -f "$1" ] && return 0
    cfg_need_rw || return 1
    [ -d "${1%/*}" ] || mkdir -p "${1%/*}" 2>/dev/null || return 1
    : > "$1" 2>/dev/null
  else
    [ -e "$1" ] || return 0
    cfg_need_rw || return 1
    rm -f "$1" 2>/dev/null
  fi
}
# cfg_state_valid <module>: the published state file ends with eof=1.
cfg_state_valid() { [ -f "$STATE_DIR/$1.conf" ] && [ "$(tail -n 1 "$STATE_DIR/$1.conf" 2>/dev/null)" = "eof=1" ]; }

# ---------------------------------------------------------------- sync
cfg_sd_root() {
  for cfg_cand in $SD_ROOTS; do
    if [ -d "$cfg_cand/Toolbox" ]; then printf '%s\n' "$cfg_cand"; return 0; fi
  done
  return 1
}

# Returns 0 with CFG_SD set, 1 on timeout, 2 when a STOP was requested.
cfg_wait_sd() {
  CFG_WAITED=0
  while :; do
    CFG_SD=$(cfg_sd_root) && return 0
    [ -f "$STOP_GUARD" ] && return 2
    [ "$CFG_WAITED" -ge "$SD_WAIT" ] && return 1
    sleep 1
    CFG_WAITED=$((CFG_WAITED + 1))
  done
}

cfg_sync_config() {
  if [ ! -f "$CFG_SD/config.ini" ]; then CFG_SYNC_CONFIG=no_sd_config; return 0; fi
  if [ -f "$CFG" ] && cmp -s "$CFG_SD/config.ini" "$CFG"; then CFG_SYNC_CONFIG=same; return 0; fi
  if cfg_publish "$CFG_SD/config.ini" "$CFG"; then CFG_SYNC_CONFIG=copied; else CFG_SYNC_CONFIG=fail; fi
}

# relpath|cksum for every file, sorted: structure + content fingerprint.  find's
# exit status is ignored on purpose: on PC-copied FAT folders QNX find reports a
# parent entry error but still lists the whole tree.
cfg_tree_manifest() {
  ( cd "$1" 2>/dev/null || exit 0
    find . -type f -print 2>/dev/null | LC_ALL=C sort | while IFS= read -r cfg_f; do
      printf '%s|%s\n' "$cfg_f" "$(cksum < "$cfg_f" 2>/dev/null)"
    done )
}
# File-by-file copy (cp -R fails on those FAT folders); $2 must not exist.
cfg_copy_tree() {
  mkdir -p "$2" 2>/dev/null || return 1
  ( cd "$1" 2>/dev/null && find . -type d -print 2>/dev/null ) | while IFS= read -r cfg_d; do
    mkdir -p "$2/$cfg_d" 2>/dev/null || exit 1
  done || return 1
  ( cd "$1" 2>/dev/null && find . -type f -print 2>/dev/null ) | while IFS= read -r cfg_f; do
    cp "$1/$cfg_f" "$2/$cfg_f" 2>/dev/null || exit 1
  done
}
# The SD /RGI folder decides when it exists.  Without one:
#   - an AltScreen SD card (it carries Toolbox/carplay_alt_screen, the package
#     INSTALL runs from) means "no custom pack": the in-car packs are removed,
#     exactly what INSTALL from that card leaves behind.  Deleting the whole
#     RGI/ folder therefore returns to the built-in arrow and [rgi].
#   - any other card (a plain Toolbox SD) keeps the in-car packs, as do no card
#     and an SD timeout (sync is not called then): pulling the SD after INSTALL
#     never costs the user a pack.
# The card is looked at again after RGI_RECHECK seconds before anything is
# removed, so a card that is still settling cannot clear the packs.
cfg_sd_is_altscreen() { [ -d "$CFG_SD/Toolbox/carplay_alt_screen" ]; }
cfg_sync_rgi() {
  if [ ! -d "$CFG_SD/RGI" ] && [ -e "$RGI_DIR" ] && cfg_sd_is_altscreen; then
    sleep "$RGI_RECHECK" 2>/dev/null || true
    if [ ! -d "$CFG_SD/RGI" ] && cfg_sd_is_altscreen; then
      if cfg_need_rw && rm -rf "$RGI_DIR" "$RGI_DIR.new" 2>/dev/null && [ ! -e "$RGI_DIR" ]; then
        CFG_SYNC_RGI=cleared
      else
        CFG_SYNC_RGI=fail
      fi
      return 0
    fi
  fi
  if [ ! -d "$CFG_SD/RGI" ]; then CFG_SYNC_RGI=no_sd_rgi; return 0; fi
  cfg_sd_manifest=$(cfg_tree_manifest "$CFG_SD/RGI")
  if [ -d "$RGI_DIR" ] && [ "$cfg_sd_manifest" = "$(cfg_tree_manifest "$RGI_DIR")" ]; then
    CFG_SYNC_RGI=same; return 0
  fi
  if ! cfg_need_rw; then CFG_SYNC_RGI=fail; return 0; fi
  rm -rf "$RGI_DIR.new" 2>/dev/null || true
  if cfg_copy_tree "$CFG_SD/RGI" "$RGI_DIR.new" &&
     [ "$cfg_sd_manifest" = "$(cfg_tree_manifest "$RGI_DIR.new")" ]; then
    rm -rf "$RGI_DIR" 2>/dev/null || true
    if mv "$RGI_DIR.new" "$RGI_DIR" 2>/dev/null; then CFG_SYNC_RGI=copied; return 0; fi
  fi
  rm -rf "$RGI_DIR.new" 2>/dev/null || true
  CFG_SYNC_RGI=fail
}

# ---------------------------------------------------------------- modules
cfg_upper() { printf '%s\n' "$1" | awk '{ printf "%s", toupper($0) }'; }

cfg_run_modules() {
  CFG_DONE=" "
  for cfg_m in $CONFIG_MODULES; do
    cfg_tag="CONFIG_$(cfg_upper "$cfg_m")"
    cfg_file="$HERE/altscreen_config_$cfg_m.sh"
    if [ ! -f "$cfg_file" ]; then
      echo "$cfg_tag result=skip reason=module_missing"
      continue
    fi
    . "$cfg_file"
    eval "cfg_deps=\${cfg_depends_$cfg_m:-}"
    cfg_missing=""
    for cfg_d in $cfg_deps; do
      case "$CFG_DONE" in *" $cfg_d "*) ;; *) cfg_missing="$cfg_missing $cfg_d" ;; esac
    done
    if [ -z "$cfg_missing" ] && ( "cfg_module_$cfg_m" ); then
      CFG_DONE="$CFG_DONE$cfg_m "
      continue
    fi
    if [ -n "$cfg_missing" ]; then cfg_why="dependency_missing:${cfg_missing# }"; else cfg_why=module_failed; fi
    if cfg_state_valid "$cfg_m"; then
      echo "$cfg_tag result=fallback reason=$cfg_why kept=previous"
    elif ( "cfg_defaults_$cfg_m" ); then
      echo "$cfg_tag result=fallback reason=$cfg_why wrote=defaults"
    else
      echo "$cfg_tag result=fail reason=$cfg_why"
    fi
    CFG_DONE="$CFG_DONE$cfg_m "
  done
}

# ---------------------------------------------------------------- entry
cfg_mode=${1:-}
case "$cfg_mode" in
  boot)
    printf '%s\n' "$$" > "$PIDFILE" 2>/dev/null || true
    rm -f "$CFG_RW_MARK" 2>/dev/null || true
    cfg_wait_sd
    cfg_wait_rc=$?
    CFG_SYNC_CONFIG=skipped; CFG_SYNC_RGI=skipped
    if [ "$cfg_wait_rc" = 0 ]; then
      cfg_sync_config
      cfg_sync_rgi
    fi
    case "$CFG_SYNC_CONFIG" in
      copied|same) CFG_SOURCE=sd ;;
      *) if [ -f "$CFG" ]; then CFG_SOURCE=incar; else CFG_SOURCE=default; fi ;;
    esac
    case "$cfg_wait_rc" in 0) cfg_sd_state=found ;; 2) cfg_sd_state=stop ;; *) cfg_sd_state=timeout ;; esac
    echo "CONFIG_SYNC sd=$cfg_sd_state waited_s=$CFG_WAITED sd_root=${CFG_SD:--} config=$CFG_SYNC_CONFIG rgi=$CFG_SYNC_RGI source=$CFG_SOURCE"
    if [ "$cfg_wait_rc" != 2 ]; then cfg_run_modules; fi
    cfg_done_rw
    rm -f "$PIDFILE" 2>/dev/null || true
    if [ "${2:-}" = --then ] && [ -n "${3:-}" ] && [ ! -f "$STOP_GUARD" ]; then
      exec /bin/sh "$3"
    fi
    ;;
  resolve)
    rm -f "$CFG_RW_MARK" 2>/dev/null || true
    if [ -f "$CFG" ]; then CFG_SOURCE=${ALT111_CONFIG_SOURCE:-incar}; fi
    cfg_run_modules
    cfg_done_rw
    ;;
  *)
    echo "usage: $0 boot [--then <script>] | resolve" >&2
    exit 2
    ;;
esac
exit 0
