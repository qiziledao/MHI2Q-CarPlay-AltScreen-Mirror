# CarPlay V6 MMI Native Settings

This patch replaces the stock `Connection Manager -> Options -> About Apple CarPlay`
page with a V6 settings menu.

It covers the complete normal `config.ini` contract:

- display mode: CarPlay AltScreen / MMI Mirror
- phone card on/off and position
- second-screen resolution, FPS and physical size
- RGI arrows, backing opacity and stock black frame
- custom RGI pack: auto / off
- format-2 pack day/night transparency, four layout positions and large-map link
- Siri on steering-wheel voice-key short press
- second-screen startup voice: off / SQ5 original / custom Tingting voice

The MMI menu calls:

```text
/eso/hmi/engdefs/scripts/mqb/altscreen_cfg_ui.sh set ...
/eso/hmi/engdefs/scripts/mqb/carplay_mode.sh apply alt|mirror
/eso/hmi/engdefs/scripts/mqb/carplay_apply_runtime.sh
/eso/hmi/engdefs/scripts/mqb/carplay_rgi_manifest_ui.sh
/eso/hmi/engdefs/scripts/mqb/carplay_startup_voice_ui.sh
```

Therefore the native MMI page and green menu share the same configuration files,
save path, mode snapshots and recovery behavior.

For V6.2, FPS/RGI/card/resolution/physical-size changes call
`carplay_apply_runtime.sh` after saving. The Green Menu no longer exposes normal
settings; it contains only INSTALL/UPDATE and UNINSTALL/RESTORE.

Build after changing the Java source:

```sh
sh BUILD-MENU-JAR.sh /path/to/V6.0
```

The build injects the same menu classes into:

```text
Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar
Toolbox/apps/mmi-mirror/carplay_hook-unified.jar
Toolbox/apps/carplay-rgi/carplay_hook.jar
```
