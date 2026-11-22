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
cp -r $VOLUME/Toolbox/scripts/* /eso/hmi/engdefs/scripts/mqb
chmod a+rwx /eso/hmi/engdefs/scripts/mqb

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
