#!/bin/sh
# Restore /eso/hmi/engdefs/scripts/mqb straight from the SD card.
#
# Use this once when the green-menu update script itself is broken (for example
# after "no closing quote"): it does not need update_toolbox.sh to work.
#
#   GEM > mqbcoding/Console:
#   sh /net/mmx/fs/sda0/Toolbox/scripts/repair_green_menu.sh
set -u

VOLUME=""
for cand in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /fs/sda0 /fs/sda1; do
    if [ -f "$cand/Toolbox/scripts/update_toolbox.sh" ]; then
        VOLUME=$cand
        break
    fi
done
if [ -z "$VOLUME" ]; then
    echo "REPAIR_GREEN_MENU=FAILED reason=sd_not_found"
    exit 1
fi

DST=/eso/hmi/engdefs/scripts/mqb
mkdir -p "$DST" 2>/dev/null || {
    echo "REPAIR_GREEN_MENU=FAILED reason=cannot_create_target"
    exit 1
}
mount -uw /mnt/app 2>/dev/null || true

copied=0
bad=0
copy_one() {
    s=$1
    d=$2
    tmp="$d.new.$$"
    if cp "$s" "$tmp" 2>/dev/null && mv -f "$tmp" "$d" 2>/dev/null; then
        copied=$((copied + 1))
        return 0
    fi
    rm -f "$tmp" 2>/dev/null
    bad=1
    return 1
}

cd "$VOLUME/Toolbox/scripts" 2>/dev/null || {
    echo "REPAIR_GREEN_MENU=FAILED reason=cannot_read_sd"
    exit 1
}
for f in *.sh; do
    [ -f "$f" ] || continue
    copy_one "$f" "$DST/$f"
done
if [ -d sbin ]; then
    mkdir -p "$DST/sbin" 2>/dev/null || bad=1
    cd sbin 2>/dev/null && {
        for f in *; do
            [ -f "$f" ] || continue
            copy_one "$f" "$DST/sbin/$f"
        done
        cd ..
    }
fi

sync 2>/dev/null || true
mount -ur /mnt/app 2>/dev/null || true
echo "REPAIR_GREEN_MENU files=$copied status=$([ "$bad" = 0 ] && echo OK || echo PARTIAL)"
echo "Now reopen the green menu and run the toolbox update again."
