#!/bin/sh
# Coded by Jille & Olli
# This script will update the toolbox and also cleans up old stuff
##################################################################
# Info
export MIBPATH=/net/mmx/mnt/app/eso/hmi/engdefs/

echo "This script will update the toolbox and also cleans up old stuff"

# Include info script
. /eso/hmi/engdefs/scripts/mqb/util_info.sh

# Include SD card mount script
. /eso/hmi/engdefs/scripts/mqb/util_mountsd.sh

# Include writeable system mount script
. /eso/hmi/engdefs/scripts/mqb/util_mountsys.sh

# Updating files
echo "Copying scripts from $VOLUME"
mkdir -p /eso/hmi/engdefs/scripts/mqb
# The scripts are copied one file at a time: QNX cp -r reports ENAMETOOLONG on
# some FAT entries, and an in-place overwrite of this very script corrupts the
# running shell's copy.
# Copy one file through a temp name and rename it into place. Writing straight
# into the destination truncates it in place; when the destination is this very
# script the running shell then reads a half-written file ("no closing quote").
copy_file() {
    s=$1
    d=$2
    tmp="$d.new.$$"
    cp "$s" "$tmp" 2>/dev/null || { rm -f "$tmp" 2>/dev/null; return 1; }
    mv -f "$tmp" "$d" 2>/dev/null || { rm -f "$tmp" 2>/dev/null; return 1; }
    return 0
}

copy_scripts() {
    src=$1
    dst=$2
    bad=0
    olddir=$(pwd)
    cd "$src" 2>/dev/null || return 1
    for entry in * .[!.]*; do
        [ -f "$entry" ] || [ -d "$entry" ] || continue
        case "$entry" in
            ._*|.DS_Store|Icon*|.*) continue ;;
        esac
        if [ -d "$entry" ]; then
            mkdir -p "$dst/$entry" 2>/dev/null || bad=1
            if cd "$entry" 2>/dev/null; then
                for leaf in * .[!.]*; do
                    [ -f "$leaf" ] || continue
                    case "$leaf" in
                        ._*|.DS_Store|Icon*|.*) continue ;;
                    esac
                    copy_file "$leaf" "$dst/$entry/$leaf" || bad=1
                done
                cd "$src" 2>/dev/null || bad=1
            else
                bad=1
            fi
        else
            copy_file "$entry" "$dst/$entry" || bad=1
        fi
    done
    cd "$olddir" 2>/dev/null || true
    [ "$bad" = 0 ] && return 0
    echo "WARNING: some toolbox files could not be copied; the menu still works"
    return 1
}

if ! copy_scripts "$VOLUME/Toolbox/scripts" /eso/hmi/engdefs/scripts/mqb; then
    echo "Continuing with the previously installed scripts for the missing files"
fi
chmod a+rwx /eso/hmi/engdefs/scripts/mqb 2>/dev/null || true

echo "Copying Green Engineering Menus from $VOLUME"
# V6.2 moved every normal setting to the native MMI CarPlay page. Remove the
# obsolete Green Menu screen left behind by V6.0/V6.1.
rm -f /eso/hmi/engdefs/mqb-carplaycfg.esd \
      /eso/hmi/engdefs/mqb-mmiMirror.esd
for obsolete_script in \
    altscreen_cfg_card_position.sh \
    altscreen_cfg_card_toggle.sh \
    altscreen_cfg_reset.sh \
    altscreen_cfg_rgi_frame.sh \
    altscreen_cfg_rgi_opacity.sh \
    altscreen_cfg_rgi_toggle.sh \
    altscreen_cfg_screen_fps.sh \
    altscreen_cfg_screen_resolution.sh \
    altscreen_cfg_screen_size.sh \
    altscreen_cfg_show.sh \
    altscreen_cfg_siri_toggle.sh; do
    rm -f "/eso/hmi/engdefs/scripts/mqb/$obsolete_script"
done
cp $VOLUME/Toolbox/GEM/*.esd /eso/hmi/engdefs

# Include cleanup script
. /eso/hmi/engdefs/scripts/mqb/util_clean.sh

# Include back to read-only system mount script
. /eso/hmi/engdefs/scripts/mqb/util_unmountsys.sh

echo "Done. Please reopen the GreenMenu"

exit 0
