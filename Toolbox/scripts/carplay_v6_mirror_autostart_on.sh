#!/bin/sh
# Protect the V6 boot contract: only enable Mirror AutoStart while Mirror is
# the selected materialized mode.
set -u

SCRIPTDIR=${0%/*}
SELECTED=/mnt/app/root/carplay-mode/selected
ALT_MARKER=/mnt/app/root/carplay-altscreen/state/basevideo3.enabled

mode=$(cat "$SELECTED" 2>/dev/null || true)
if [ "$mode" != mirror ]; then
    echo "REFUSED: MMI Mirror is not the selected V6 mode."
    echo "Use CarPlay V6 > Use MMI Mirror and reboot first."
    exit 1
fi
if [ -f "$ALT_MARKER" ]; then
    echo "REFUSED: CarPlay direct-display boot demand is still enabled."
    exit 1
fi

exec /bin/sh "$SCRIPTDIR/autostart_mmi_mirror_on.sh"
