# altscreen_config_touchpad.sh - touchpad config module (sourced by altscreen_config.sh).
#
# Reads: config.ini [touchpad] touchpoint (default false).
# Writes: state/touchpad.conf
#   touchpoint  on | off   on: the MMI touchpad drives an on-screen pointer that
#                          taps CarPlay as a touch screen (触控点; needs the
#                          touch screen negotiated when the phone connects);
#                          off: the touchpad moves CarPlay's focus (as before)
cfg_depends_touchpad=""

cfg_module_touchpad() {
  touchpad_bad=""
  touchpad_on=$(cfg_bool "$(cfg_ini touchpad touchpoint)" 1) || touchpad_bad=touchpoint
  if [ "$touchpad_on" = 1 ]; then touchpad_value=on; else touchpad_value=off; fi
  cfg_state_begin touchpad || return 1
  cfg_state_put touchpoint "$touchpad_value"
  cfg_state_commit ok || return 1
  echo "CONFIG_TOUCHPAD result=ok touchpoint=$touchpad_value bad=$touchpad_bad"
}

cfg_defaults_touchpad() {
  cfg_state_begin touchpad || return 1
  cfg_state_put touchpoint on
  cfg_state_commit fallback
}
