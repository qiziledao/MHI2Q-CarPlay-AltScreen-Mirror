#!/bin/sh
# altscreen_cfg_ui.sh - CarPlay V6 config UI: config.ini on the green menu.
#
# The native MMI CarPlay page calls this shared writer with one explicit value.
#
# V6.2 uses this file as the shared writer behind the native MMI CarPlay page.
# That page invokes carplay_apply_runtime.sh after a successful save.
#
# Writes go to the SD card's config.ini when a card with the package is present
# (that copy is what the next boot syncs into the car, and the only one that
# survives a reboot) and to the in-car copy as well, so the current boot's log
# and the SHOW row agree.
#
# usage: altscreen_cfg_ui.sh show
#        altscreen_cfg_ui.sh toggle <section> <key>
#        altscreen_cfg_ui.sh cycle  <section> <key> <value> [<value>...]
#        altscreen_cfg_ui.sh reset
PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/bin:/usr/bin:/mnt/app/armle/bin:/eso/bin
export PATH

TMP_ROOT=${ALT111_MIRROR_TMP_ROOT:-/tmp}
SD_ROOTS=${ALT111_SD_ROOTS:-/fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1 /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1}
COCKPIT=${ALT111_COCKPIT_DIR:-/mnt/app/root/carplay-altscreen}
CFG_CAR="$COCKPIT/config.ini"
RW_MARK="$TMP_ROOT/altscreen_cfg_ui.rw"

# ---------------------------------------------------------------- helpers
cfg_lower() { printf '%s\n' "$1" | awk '{ printf "%s", tolower($0) }'; }

# cfg_on_car: the QNX target, where /mnt/app has to be remounted to write.
cfg_on_car() { [ -z "${ALT111_COCKPIT_DIR:-}" ] && [ -d /proc/boot ] && [ -d /mnt/app ]; }
cfg_need_rw() {
  [ -f "$RW_MARK" ] && return 0
  if cfg_on_car; then mount -uw /mnt/app 2>/dev/null || return 1; fi
  : > "$RW_MARK" 2>/dev/null || true
}
cfg_done_rw() {
  [ -f "$RW_MARK" ] || return 0
  if cfg_on_car; then mount -ur /mnt/app 2>/dev/null || true; fi
  rm -f "$RW_MARK" 2>/dev/null || true
}

# cfg_sd_root: the card holding the package (a Toolbox/ folder), as at boot.
cfg_sd_root() {
  for cfg_cand in $SD_ROOTS; do
    if [ -d "$cfg_cand/Toolbox" ] || [ -f "$cfg_cand/config.ini" ]; then
      printf '%s\n' "$cfg_cand"
      return 0
    fi
  done
  return 1
}

# cfg_get <file> <section> <key>: the last value of <key> in [<section>], with
# the parsing rules of altscreen_config.sh (';'/'#' anywhere starts a comment,
# names trimmed and case-insensitive).
cfg_get() {
  [ -f "$1" ] || return 0
  awk -v sec="$(cfg_lower "$2")" -v key="$(cfg_lower "$3")" '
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
    END { if (hit) print val }' "$1" 2>/dev/null
}

# cfg_read <section> <key>: the SD card's copy is the one the next boot uses, so
# it wins whenever it exists; the in-car copy answers only without a card.
cfg_read() {
  if [ -n "$CFG_SD" ] && [ -f "$CFG_SD/config.ini" ]; then
    cfg_get "$CFG_SD/config.ini" "$1" "$2"
  else
    cfg_get "$CFG_CAR" "$1" "$2"
  fi
}

# cfg_put <file> <section> <key> <value>: rewrite one value, keeping every other
# byte of the file (comments, order, unknown keys, CRLF style).  A missing key is
# inserted after the section's last line, a missing section appended at the end.
cfg_put() {
  cfg_pf=$1 cfg_ps=$2 cfg_pk=$3 cfg_pv=$4
  [ -f "$cfg_pf" ] || return 1
  cfg_pt="$cfg_pf.cfgui.$$"
  awk -v sec="$cfg_ps" -v key="$cfg_pk" -v val="$cfg_pv" '
    { line[NR] = $0 }
    END {
      n = NR; sl = tolower(sec); kl = tolower(key)
      cr = 0
      for (i = 1; i <= n; i++) if (line[i] ~ /\r$/) { cr = 1; break }
      eol = cr ? "\r" : ""
      cur = ""; sechdr = 0; klast = 0; kline = 0
      for (i = 1; i <= n; i++) {
        s = line[i]
        sub(/\r$/, "", s)
        c = index(s, ";"); if (c > 0) s = substr(s, 1, c - 1)
        c = index(s, "#"); if (c > 0) s = substr(s, 1, c - 1)
        t = s; sub(/^[ \t]+/, "", t); sub(/[ \t]+$/, "", t)
        if (t != "" && substr(t, 1, 1) == "[") {
          h = tolower(substr(t, 2)); sub(/\].*$/, "", h)
          sub(/^[ \t]+/, "", h); sub(/[ \t]+$/, "", h)
          cur = h
          if (cur == sl) { sechdr = i; klast = 0 }
          continue
        }
        if (cur != sl || sechdr == 0) continue
        if (t == "") continue
        e = index(t, "="); if (e == 0) continue
        k = tolower(substr(t, 1, e - 1)); sub(/^[ \t]+/, "", k); sub(/[ \t]+$/, "", k)
        klast = i
        if (k == kl && kline == 0) kline = i
      }
      if (kline) {
        ind = line[kline]; sub(/[^ \t].*$/, "", ind)
        for (i = 1; i <= n; i++) {
          if (i == kline) printf "%s%s = %s%s\n", ind, key, val, eol
          else printf "%s\n", line[i]
        }
        exit
      }
      if (sechdr) {
        kpos = klast ? klast : sechdr
        for (i = 1; i <= n; i++) {
          printf "%s\n", line[i]
          if (i == kpos) printf "%s = %s%s\n", key, val, eol
        }
        exit
      }
      for (i = 1; i <= n; i++) printf "%s\n", line[i]
      if (n > 0) printf "%s\n", eol
      printf "[%s]%s\n%s = %s%s\n", sec, eol, key, val, eol
    }' "$cfg_pf" > "$cfg_pt" 2>/dev/null || { rm -f "$cfg_pt" 2>/dev/null; return 1; }
  if cat "$cfg_pt" > "$cfg_pf" 2>/dev/null; then rm -f "$cfg_pt" 2>/dev/null; return 0; fi
  rm -f "$cfg_pt" 2>/dev/null
  return 1
}

# cfg_write <section> <key> <value>: every copy we can write, SD first.
cfg_write() {
  CFG_WROTE=""
  if [ -n "$CFG_SD" ] && [ -f "$CFG_SD/config.ini" ] && cfg_put "$CFG_SD/config.ini" "$1" "$2" "$3"; then
    CFG_WROTE="sd"
  fi
  # The in-car copy is what a late-booting SD falls back to, so a menu change
  # must never leave it stale. Seed it from the SD copy when the installer
  # never placed one.
  if [ ! -f "$CFG_CAR" ] && [ -n "$CFG_SD" ] && [ -f "$CFG_SD/config.ini" ]; then
    cp "$CFG_SD/config.ini" "$CFG_CAR" 2>/dev/null || true
  fi
  if [ -f "$CFG_CAR" ] && cfg_put "$CFG_CAR" "$1" "$2" "$3"; then
    CFG_WROTE="${CFG_WROTE:+$CFG_WROTE,}car"
  fi
  [ -n "$CFG_WROTE" ]
}

# cfg_bool_of <raw>: 1 unless the value says otherwise (the module default).
cfg_bool_of() {
  case "$(cfg_lower "$1")" in
    ''|1|true|on|yes) echo 1 ;;
    *) echo 0 ;;
  esac
}
cfg_bool_text() { if [ "$1" = 1 ]; then echo true; else echo false; fi; }

# cfg_apply_hint <section> <key>: tell the user the smallest action that can
# make a change take effect. Keep this wording aligned with
# scripts/carplay_apply_runtime.sh and README-V6.2.md.
cfg_apply_hint() {
  case "$1.$2" in
    screen.fps|rgi.*)
      echo "The native MMI page applies this change automatically."
      ;;
    card.*)
      echo "The native MMI page restarts the second screen once; reconnect CarPlay if it does not apply."
      ;;
    screen.resolution|screen.physical_size)
      echo "The native MMI page applies this; reconnect CarPlay once."
      ;;
    siri.*)
      echo "Siri still requires an HMI restart."
      ;;
    touchpad.speed)
      echo "Pointer speed applies on the next CarPlay session; reconnect CarPlay once."
      ;;
    touchpad.*)
      echo "Touchpoint is installed when the HMI starts; reboot the head unit and reconnect CarPlay once."
      ;;
    *)
      echo "The native MMI page applies this change automatically."
      ;;
  esac
}

# cfg_cycle <current> <values...>: the value after <current>, wrapping at the
# end.  An unknown or absent current value starts again at the first value.
cfg_cycle() {
  cfg_want=$(cfg_lower "$1"); shift
  cfg_first=""; cfg_hit=0
  for cfg_c in "$@"; do
    [ -n "$cfg_first" ] || cfg_first=$cfg_c
    if [ "$cfg_hit" = 1 ]; then printf '%s\n' "$cfg_c"; return 0; fi
    if [ "$cfg_want" = "$(cfg_lower "$cfg_c")" ]; then cfg_hit=1; fi
  done
  printf '%s\n' "$cfg_first"
}

# ---------------------------------------------------------------- rows
cfg_show() {
    echo "========== CarPlay V6 direct-display config =========="
  if [ -n "$CFG_SD" ]; then
    echo "Source: SD card config.ini (survives reboot)"
    echo "Card  : $CFG_SD"
  else
    echo "Source: in-car copy only, NO SD card found."
    echo "WARNING: a change is lost at the next boot"
    echo "that sees an SD card with the package."
  fi
  echo "----------------------------------------------"
  cfg_row card   enable
  cfg_row card   position
  cfg_row screen resolution
  cfg_row screen fps
  cfg_row screen physical_size
  cfg_row rgi    custom_pack
  cfg_row rgi    enable
  cfg_row rgi    opacity
  cfg_row rgi    black_frame
  cfg_row siri   short_press
  cfg_row touchpad touchpoint
  cfg_row touchpad speed
  cfg_row startup_logo enabled
  cfg_row startup_logo animation
  echo "----------------------------------------------"
  echo "FPS/RGI       : native MMI page applies automatically"
  echo "Card/res/size : native MMI page applies; reconnect CarPlay"
  echo "Siri/mode     : HMI restart still required"
}

cfg_row() { # <section> <key>
  cfg_v=$(cfg_read "$1" "$2")
  [ -n "$cfg_v" ] || cfg_v="(default)"
  printf '%-8s %-14s %s\n' "$1" "$2" "$cfg_v"
}

cfg_toggle() { # <section> <key>
  cfg_cur=$(cfg_bool_of "$(cfg_read "$1" "$2")")
  if [ "$cfg_cur" = 1 ]; then cfg_new=0; else cfg_new=1; fi
  if cfg_write "$1" "$2" "$(cfg_bool_text "$cfg_new")"; then
    echo "$1.$2 = $(cfg_bool_text "$cfg_new")  ($CFG_WROTE)"
    cfg_apply_hint "$1" "$2"
  else
    echo "FAILED: config.ini is not writable"
    return 1
  fi
}

# The native polls state/card.enabled + state/cluster-card-layout.txt every
# 100 ms. Without card.enabled it reports "no card" whatever the position says,
# so a position change alone never reaches the phone. Write the state files
# straight from the values just saved, instead of hoping a later resolve reads
# the same config.ini copy.
cfg_sync_card_state() {
  cfg_sd=$COCKPIT/state
  [ -d "$cfg_sd" ] || mkdir -p "$cfg_sd" 2>/dev/null || return 0
  cfg_en=$(cfg_bool_of "$(cfg_read card enable)")
  cfg_pos=$(cfg_lower "$(cfg_read card position)")
  case "$cfg_pos" in left|right|top) ;; *) cfg_pos=left ;; esac
  if [ "$cfg_en" = 1 ]; then
    : > "$cfg_sd/card.enabled" 2>/dev/null || true
    cfg_en_text=on
  else
    rm -f "$cfg_sd/card.enabled" 2>/dev/null || true
    cfg_en_text=off
  fi
  if printf 'enable=%s\nposition=%s\neof=1\n' "$cfg_en_text" "$cfg_pos" > "$cfg_sd/card.conf.new" 2>/dev/null &&
     cat "$cfg_sd/card.conf.new" > "$cfg_sd/card.conf" 2>/dev/null; then
    rm -f "$cfg_sd/card.conf.new" 2>/dev/null
  fi
  if printf '%s\n' "$cfg_pos" > "$cfg_sd/cluster-card-layout.txt.new" 2>/dev/null; then
    mv -f "$cfg_sd/cluster-card-layout.txt.new" "$cfg_sd/cluster-card-layout.txt" 2>/dev/null || true
  fi
  echo "CARD_STATE sync enable=$cfg_en_text position=$cfg_pos"
}

# The chosen RGI style is mirrored into the runtime state dir: altscreen_config
# prefers that file over config.ini, so a stale SD copy cannot pin the style to
# the first folder while the menu shows a different one.
cfg_sync_rgi_pack() {
  cfg_st=$COCKPIT/state
  [ -d "$cfg_st" ] || mkdir -p "$cfg_st" 2>/dev/null || return 0
  cfg_v=$(cfg_read rgi pack)
  [ -n "$cfg_v" ] || return 0
  if printf '%s\n' "$cfg_v" > "$cfg_st/rgi-pack.want.new" 2>/dev/null; then
    mv -f "$cfg_st/rgi-pack.want.new" "$cfg_st/rgi-pack.want" 2>/dev/null || true
  fi
  echo "RGI_PACK_WANT=$cfg_v"
}

cfg_cycle_key() { # <section> <key> <values...>
  cfg_sec=$1; cfg_key=$2; shift 2
  cfg_cur=$(cfg_read "$cfg_sec" "$cfg_key")
  cfg_new=$(cfg_cycle "$cfg_cur" "$@")
  if cfg_write "$cfg_sec" "$cfg_key" "$cfg_new"; then
    echo "$cfg_sec.$cfg_key = $cfg_new  ($CFG_WROTE)"
    cfg_apply_hint "$cfg_sec" "$cfg_key"
    # Keep these as if-blocks: a trailing `cond && cmd` would make the whole
    # function return 1 whenever the condition is false, so the caller would
    # treat a successful write as a failure and skip the hot apply.
    if [ "$cfg_sec" = card ]; then cfg_sync_card_state; fi
    if [ "$cfg_sec" = rgi ] && [ "$cfg_key" = pack ]; then cfg_sync_rgi_pack; fi
    return 0
  else
    echo "FAILED: config.ini is not writable"
    return 1
  fi
}

cfg_set_key() { # <section> <key> <value>
  cfg_sec=$1; cfg_key=$2; cfg_val=$3
  if cfg_write "$cfg_sec" "$cfg_key" "$cfg_val"; then
    echo "$cfg_sec.$cfg_key = $cfg_val  ($CFG_WROTE)"
    cfg_apply_hint "$cfg_sec" "$cfg_key"
    if [ "$cfg_sec" = card ]; then cfg_sync_card_state; fi
    if [ "$cfg_sec" = rgi ] && [ "$cfg_key" = pack ]; then cfg_sync_rgi_pack; fi
    return 0
  else
    echo "FAILED: config.ini is not writable"
    return 1
  fi
}

cfg_reset() {
  cfg_ok=1
  cfg_write card   enable        true     || cfg_ok=0
  cfg_write card   position      left     || cfg_ok=0
  cfg_write screen resolution    1440x455 || cfg_ok=0
  cfg_write screen fps           30       || cfg_ok=0
  cfg_write screen physical_size 200x75   || cfg_ok=0
  cfg_write rgi    custom_pack   auto     || cfg_ok=0
  cfg_write rgi    enable        false    || cfg_ok=0
  cfg_write rgi    opacity       1.0      || cfg_ok=0
  cfg_write rgi    black_frame   1        || cfg_ok=0
  cfg_write siri   short_press   true     || cfg_ok=0
  cfg_write startup_logo enabled  true    || cfg_ok=0
  cfg_write startup_logo animation audi   || cfg_ok=0
  cfg_write touchpad touchpoint  true     || cfg_ok=0
  cfg_write touchpad speed       75       || cfg_ok=0
  [ "$cfg_ok" = 1 ] || { echo "FAILED: config.ini is not writable"; return 1; }
  echo "All fourteen values are back at their defaults."
  echo "The native MMI page applies FPS and RGI automatically."
  echo "Card on/off and position restart the second screen once to apply."
  echo "Resolution/physical-size still need one CarPlay reconnect."
  echo "The Siri default will take effect after an HMI restart."
  echo "Touchpoint takes effect after a head-unit reboot and one CarPlay reconnect."
  echo "Touchpoint speed takes effect after one CarPlay reconnect."
}

# ---------------------------------------------------------------- entry
if CFG_SD=$(cfg_sd_root); then :; else CFG_SD=""; fi
# The screen ships with the whole toolbox, so it can be opened on a unit that
# never ran the CarPlay INSTALL. Say so instead of writing nowhere.
if [ ! -f "$CFG_CAR" ] && [ -z "$CFG_SD" ]; then
  echo "CarPlay AltScreen is not installed, and no SD"
  echo "card with config.ini was found."
  echo "Run INSTALL from the green menu first."
  exit 1
fi
cfg_need_rw || { echo "FAILED: /mnt/app is not writable"; exit 1; }

cfg_action=${1:-show}
cfg_rc=0
case "$cfg_action" in
  show)   cfg_show ;;
  reset)  cfg_reset || cfg_rc=1 ;;
  toggle) shift
          if [ $# -ge 2 ]; then cfg_toggle "$1" "$2" || cfg_rc=1
          else echo "usage: toggle <section> <key>"; cfg_rc=2; fi ;;
  cycle)  shift
          if [ $# -ge 3 ]; then cfg_cycle_key "$@" || cfg_rc=1
          else echo "usage: cycle <section> <key> <value>..."; cfg_rc=2; fi ;;
  set)    shift
          if [ $# -ge 3 ]; then cfg_set_key "$1" "$2" "$3" || cfg_rc=1
          else echo "usage: set <section> <key> <value>"; cfg_rc=2; fi ;;
  *)      echo "usage: $0 show | reset | toggle <section> <key> | set <section> <key> <value> | cycle <section> <key> <value>..." >&2
          cfg_rc=2 ;;
esac
cfg_done_rw
exit "$cfg_rc"
