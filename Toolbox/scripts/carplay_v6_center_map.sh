#!/bin/sh
# Center the second-screen CarPlay map by writing a centered cluster view area.
# The built-in B9/Q7 safe area is 300,72,840x378 in 1440 coordinates. At a
# higher phone resolution (e.g. 1840x...) the safe area is not scaled, so the
# map shifts left. This writes /mnt/app/root/hooks/cluster_viewarea.cfg with
# the same safe area scaled to the actual view and centered on the cluster.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/bin:/usr/bin:/mnt/app/armle/bin:/eso/bin
export PATH

CAR_CFG=/mnt/app/root/carplay-altscreen/config.ini
SD_CFG=
for cand in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    [ -f "$cand/config.ini" ] && { SD_CFG=$cand/config.ini; break; }
done
CFG_SRC=$CAR_CFG
[ -f "$CFG_SRC" ] || CFG_SRC=$SD_CFG

RES=
[ -n "$CFG_SRC" ] && RES=$(sed -n 's/^resolution[[:space:]]*=[[:space:]]*//p' "$CFG_SRC" | tail -1)
case "$RES" in [0-9]*x[0-9]*) ;; *) RES=1840x581 ;; esac
W=${RES%x*}
case "$W" in ''|*[!0-9]*) W=1840 ;; esac
H=$((W * 110 / 292))
SAFE_W=$((840 * W / 1440))
SAFE_X=$(( (W - SAFE_W) / 2 ))
SAFE_Y=$(( 72 * W / 1440 ))
SAFE_H=$(( 378 * W / 1440 ))
CFG=/mnt/app/root/hooks/cluster_viewarea.cfg

echo "CENTER_MAP_INPUT config=${CFG_SRC:-none} resolution=$RES"
echo "CENTER_MAP_GEOMETRY view=${W}x${H} safe=${SAFE_X},${SAFE_Y},${SAFE_W}x${SAFE_H}"
mount -uw /mnt/app 2>/dev/null || true
if printf 'view 0 0 %s %s\nsafe %s %s %s %s\n' "$W" "$H" "$SAFE_X" "$SAFE_Y" "$SAFE_W" "$SAFE_H" > "$CFG.new" &&
   mv -f "$CFG.new" "$CFG"; then
    sync 2>/dev/null || true
    mount -ur /mnt/app 2>/dev/null || true
    echo "CENTER_MAP=WRITTEN $CFG"
    echo "Reconnect CarPlay to apply the centered view area."
    echo "RESULT: SUCCESS"
else
    rm -f "$CFG.new" 2>/dev/null || true
    mount -ur /mnt/app 2>/dev/null || true
    echo "CENTER_MAP=FAILED $CFG"
    echo "RESULT: FAILED"
    exit 1
fi
