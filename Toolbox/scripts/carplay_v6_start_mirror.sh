#!/bin/sh
# Start MMI Mirror only when CarPlay V6 currently selects and materializes the
# Mirror mode.  This prevents both display owners from starting together.
set -u

SCRIPTDIR=${0%/*}
SELECTED=/mnt/app/root/carplay-mode/selected
ALT_MARKER=/mnt/app/root/carplay-altscreen/state/basevideo3.enabled
MIRROR_JAR=/mnt/app/root/carplay-mode/modes/mirror/files/carplay_hook.jar
LIVE_JAR=/mnt/app/eso/hmi/lsd/jars/carplay_hook.jar

mode=$(cat "$SELECTED" 2>/dev/null || true)
if [ "$mode" != mirror ]; then
    echo "REFUSED: MMI Mirror is not the selected V6 mode."
    echo "Use CarPlay V6 > Use MMI Mirror, then fully reboot."
    exit 1
fi
if [ -f "$ALT_MARKER" ]; then
    echo "REFUSED: CarPlay direct-display boot demand is still enabled."
    exit 1
fi
if [ -f "$MIRROR_JAR" ] && [ -f "$LIVE_JAR" ] &&
   [ "$(cksum < "$MIRROR_JAR")" != "$(cksum < "$LIVE_JAR")" ]; then
    echo "REFUSED: installed files do not match the saved MMI Mirror mode."
    echo "Fully reboot first, or run INSTALL / UPDATE both modes again."
    exit 1
fi

exec /bin/sh "$SCRIPTDIR/start_mmi_mirror_toolbox.sh"
