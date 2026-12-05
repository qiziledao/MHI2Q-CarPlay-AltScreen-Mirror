# altscreen_config_rgi.sh - RGI config module (sourced by altscreen_config.sh).
#
# Reads: config.ini [rgi] custom_pack, enable, black_frame, opacity;
#        the in-car RGI/ packs.
# Writes: state/rgi.conf
#   mode        off | builtin | builtin_noframe | pack_kdk | pack_glass   (A | B | C | D | E)
#   pack        directory of the chosen pack (pack modes only)
#   kdk_window  show | hide   whether the cluster's KDK window (black frame) may open
#   opacity     0.000-1.000   black base under the built-in arrow (builtin modes only)
# and keeps the legacy state/rgi.disabled flag in step (present when mode=off);
# only rgi_native's log line still reads that flag.
#
# custom_pack=off ignores the packs and uses the built-in RGI settings.
# Otherwise a custom pack switches RGI on and makes enable/opacity/frame irrelevant.
# Pack choice follows the renderer's own rule: sub-folders sorted by name,
# skipping hidden ones and tools/, the first with manifest.ini whose [pack]
# enabled is not off and whose format is 1 or 2.
cfg_depends_rgi=""

# Prints "<dir>|<format>" for one pack directory, or nothing when the pack is
# skipped (reason on stderr).
cfg_rgi_pack_info() {
  rgi_name=$1
  case "$rgi_name" in ''|.*|tools) return 0 ;; esac
  rgi_dir="$RGI_DIR/$rgi_name"
  [ -d "$rgi_dir" ] && [ -f "$rgi_dir/manifest.ini" ] || return 0
  rgi_out="$RGI_PUBLISH_DIR/$rgi_name"
  rgi_info=$(awk '
    BEGIN { sec = ""; en = 1; fmt = 0 }
    {
      line = $0
      sub(/\r$/, "", line); sub(/^[ \t]+/, "", line); sub(/[ \t]+$/, "", line)
      if (line == "" || substr(line, 1, 1) == ";" || substr(line, 1, 1) == "#") next
      if (substr(line, 1, 1) == "[") { sec = tolower(substr(line, 2)); sub(/\].*$/, "", sec); next }
      if (sec != "pack") next
      eq = index(line, "="); if (eq == 0) next
      k = tolower(substr(line, 1, eq - 1)); sub(/[ \t]+$/, "", k)
      v = tolower(substr(line, eq + 1)); sub(/^[ \t]+/, "", v)
      if (k == "enabled" && (v == "0" || v == "false" || v == "off" || v == "no")) en = 0
      else if (k == "enabled" && (v == "1" || v == "true" || v == "on" || v == "yes")) en = 1
      else if (k == "format") fmt = v + 0
    }
    END { print en, fmt }' "$rgi_dir/manifest.ini" 2>/dev/null)
  set -- $rgi_info
  if [ "${1:-1}" != 1 ]; then echo "CONFIG_RGI_PACK skip=$rgi_name reason=disabled" >&2; return 0; fi
  case "${2:-0}" in
    1|2) printf '%s|%s\n' "$rgi_out" "$2" ;;
    *) echo "CONFIG_RGI_PACK skip=$rgi_name reason=format_${2:-0}" >&2 ;;
  esac
}

# Prints "<dir>|<format>" of the chosen pack; nothing when there is none.
cfg_rgi_pick_pack() {
  [ -d "$RGI_DIR" ] || return 0
  # [rgi] pack names a style explicitly; "auto" (or empty) keeps the old
  # sorted-first rule. A named pack that is missing or disabled falls back to
  # that rule instead of silently dropping RGI. The in-car override file written
  # by the menu wins over config.ini, so a stale SD copy cannot pin the style.
  rgi_want=$(cat "$STATE_DIR/rgi-pack.want" 2>/dev/null || true)
  [ -n "$rgi_want" ] || rgi_want=$(cfg_ini rgi pack)
  rgi_want=$(cfg_lower "$rgi_want")
  case "$rgi_want" in ''|auto|first) rgi_want="" ;; esac
  if [ -n "$rgi_want" ]; then
    rgi_pick=$(cfg_rgi_pack_info "$rgi_want")
    if [ -n "$rgi_pick" ]; then
      printf '%s\n' "$rgi_pick"
      return 0
    fi
    echo "CONFIG_RGI_PACK fallback=first reason=wanted_unusable_$rgi_want" >&2
  fi
  for rgi_entry in "$RGI_DIR"/*; do
    [ -e "$rgi_entry" ] && printf '%s\n' "${rgi_entry##*/}"
  done | LC_ALL=C sort | while IFS= read -r rgi_name; do
    rgi_pick=$(cfg_rgi_pack_info "$rgi_name")
    if [ -n "$rgi_pick" ]; then
      printf '%s\n' "$rgi_pick"
      exit 0
    fi
  done
}

# Prints the clamped opacity, or nothing when the value is not a number.
cfg_rgi_opacity() {
  awk -v v="$1" 'BEGIN {
    if (v ~ /^[-+]?([0-9]+\.?[0-9]*|\.[0-9]+)/) {
      x = v + 0; if (x < 0) x = 0; if (x > 1) x = 1; printf "%.3f\n", x
    } }'
}

cfg_module_rgi() {
  rgi_bad=""
  rgi_custom_raw=$(cfg_ini rgi custom_pack)
  case "$(cfg_lower "$rgi_custom_raw")" in
    ''|auto|on|true|yes|1) rgi_custom=1 ;;
    off|false|no|0) rgi_custom=0 ;;
    *) rgi_custom=1; rgi_bad="$rgi_bad,custom_pack" ;;
  esac
  rgi_pick=""
  [ "$rgi_custom" = 1 ] && rgi_pick=$(cfg_rgi_pick_pack)
  rgi_pack=""; rgi_fmt=""
  # The "|" is quoted: the car's QNX ksh reads a bare | in a pattern as alternation
  # (pack stayed "<dir>|2", format empty -> every custom pack rejected, 2026-11-04).
  if [ -n "$rgi_pick" ]; then rgi_pack=${rgi_pick%"|"*}; rgi_fmt=${rgi_pick##*"|"}; fi

  rgi_enable=$(cfg_bool "$(cfg_ini rgi enable)" 0) || rgi_bad="$rgi_bad,enable"
  rgi_frame=$(cfg_bool "$(cfg_ini rgi black_frame)" 1) || rgi_bad="$rgi_bad,black_frame"
  rgi_op_raw=$(cfg_ini rgi opacity)
  rgi_opacity=$(cfg_rgi_opacity "$rgi_op_raw")
  if [ -z "$rgi_opacity" ]; then
    [ -n "$rgi_op_raw" ] && rgi_bad="$rgi_bad,opacity"
    rgi_opacity=1.000
  fi

  if [ -n "$rgi_pack" ]; then
    rgi_why=custom_pack
    if [ "$rgi_fmt" = 2 ]; then rgi_mode=pack_glass; rgi_kdk=hide; else rgi_mode=pack_kdk; rgi_kdk=show; fi
  elif [ "$rgi_enable" = 1 ]; then
    rgi_why=config_enable
    if [ "$rgi_frame" = 1 ]; then rgi_mode=builtin; rgi_kdk=show; else rgi_mode=builtin_noframe; rgi_kdk=hide; fi
  else
    rgi_why=config_off; rgi_mode=off; rgi_kdk=hide
  fi

  cfg_state_begin rgi || return 1
  cfg_state_put mode "$rgi_mode"
  [ -n "$rgi_pack" ] && cfg_state_put pack "$rgi_pack"
  cfg_state_put kdk_window "$rgi_kdk"
  case "$rgi_mode" in builtin|builtin_noframe) cfg_state_put opacity "$rgi_opacity" ;; esac
  cfg_state_commit ok || return 1
  if [ "$rgi_mode" = off ]; then cfg_marker "$STATE_DIR/rgi.disabled" 1; else cfg_marker "$STATE_DIR/rgi.disabled" 0; fi

  echo "CONFIG_RGI result=ok mode=$rgi_mode reason=$rgi_why custom_pack=$rgi_custom pack=${rgi_pack##*/} kdk_window=$rgi_kdk opacity=$rgi_opacity bad=${rgi_bad#,}"
}

cfg_defaults_rgi() {
  cfg_state_begin rgi || return 1
  cfg_state_put mode off
  cfg_state_put kdk_window hide
  cfg_state_commit fallback || return 1
  cfg_marker "$STATE_DIR/rgi.disabled" 1
}
