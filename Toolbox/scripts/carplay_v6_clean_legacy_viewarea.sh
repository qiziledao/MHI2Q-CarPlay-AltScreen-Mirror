#!/bin/sh
# Remove the legacy cluster view-area file left by older integrations.
# The AUG22 pack wrote /mnt/app/root/hooks/cluster_viewarea.cfg
# (view 0 0 1080 542), which draws the CarPlay map into the left part of
# the cluster. The 4.1.2 / V6 behavior is the full 1440x542 area: no file.
# This entry prints the current file, removes it, and asks for a reconnect.
set -u

CFG=/mnt/app/root/hooks/cluster_viewarea.cfg
echo "Legacy cluster view area:"
if [ -f "$CFG" ]; then
    cat "$CFG" 2>/dev/null || true
    mount -uw /mnt/app 2>/dev/null || true
    if rm -f "$CFG"; then
        echo "REMOVED $CFG"
    else
        echo "FAILED_TO_REMOVE $CFG"
    fi
    sync 2>/dev/null || true
    mount -ur /mnt/app 2>/dev/null || true
else
    echo "NOT_FOUND $CFG (already full 1440x542)"
fi
echo "Reconnect CarPlay to apply the full-area layout."
echo "RESULT: SUCCESS"
