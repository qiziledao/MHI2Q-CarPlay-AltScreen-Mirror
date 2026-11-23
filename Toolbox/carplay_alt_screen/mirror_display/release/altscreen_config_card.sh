# altscreen_config_card.sh - phone card module (sourced by altscreen_config.sh).
#
# Reads: config.ini [card] enable, position.  The V4.0 names [second_screen]
#        card / card_position are still accepted; the new key wins when both
#        are set.
# Writes: state/card.conf
#   enable    on | off              iPhone draws its own maneuver card in the
#                                   second-screen map (default on)
#   position  left | right | top    (default left; an unknown value means left)
# Readers:
#   - state/card.conf is the consolidated V6 state;
#   - state/card.enabled and state/cluster-card-layout.txt are the proven
#     legacy files polled by the native private111 monitor every 100 ms.
# Writing both lets the current CarPlay session re-send showUI and switch the
# card without a reconnect or second-screen restart.
#
# The card is the user's choice alone: it is never switched by the RGI mode,
# whatever RGI draws (user decision 2026-11-02).
cfg_depends_card=""

cfg_module_card() {
  card_bad=""; card_alias=""
  card_raw=$(cfg_ini_alias card enable second_screen card)
  [ $? = 3 ] && card_alias="$card_alias,enable"
  card_on=$(cfg_bool "$card_raw" 1) || card_bad="$card_bad,enable"
  card_pos_raw=$(cfg_ini_alias card position second_screen card_position)
  [ $? = 3 ] && card_alias="$card_alias,position"
  case "$(cfg_lower "$card_pos_raw")" in
    ''|left) card_pos=left ;;
    right) card_pos=right ;;
    top) card_pos=top ;;
    *) card_pos=left; card_bad="$card_bad,position" ;;
  esac
  if [ "$card_on" = 1 ]; then card_en=on; else card_en=off; fi

  cfg_state_begin card || return 1
  cfg_state_put enable "$card_en"
  cfg_state_put position "$card_pos"
  cfg_state_commit ok || return 1
  if [ "$card_en" = on ]; then
    cfg_marker "$STATE_DIR/card.enabled" 1 || return 1
  else
    cfg_marker "$STATE_DIR/card.enabled" 0 || return 1
  fi
  card_layout="$STATE_DIR/cluster-card-layout.txt"
  if [ ! -f "$card_layout" ] || [ "$(cat "$card_layout" 2>/dev/null)" != "$card_pos" ]; then
    cfg_need_rw || return 1
    printf '%s\n' "$card_pos" > "$card_layout.new" || return 1
    mv "$card_layout.new" "$card_layout" || return 1
  fi
  echo "CONFIG_CARD result=ok enable=$card_en position=$card_pos alias=${card_alias#,} bad=${card_bad#,}"
}

cfg_defaults_card() {
  cfg_state_begin card || return 1
  cfg_state_put enable on
  cfg_state_put position left
  cfg_state_commit fallback
  cfg_marker "$STATE_DIR/card.enabled" 1
  cfg_need_rw || return 1
  printf 'left\n' > "$STATE_DIR/cluster-card-layout.txt.new" || return 1
  mv "$STATE_DIR/cluster-card-layout.txt.new" "$STATE_DIR/cluster-card-layout.txt"
}
