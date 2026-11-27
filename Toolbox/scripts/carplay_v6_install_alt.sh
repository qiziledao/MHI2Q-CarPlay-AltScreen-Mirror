#!/bin/sh
# The Green Menu entry is copied into the head unit by "Update Toolbox".
# Always run the installer from the currently inserted SD card so an older
# on-device wrapper can never mix with newer package scripts and binaries.
for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    [ -s "$candidate/Toolbox/scripts/carplay_v6_install.sh" ] || continue
    exec /bin/sh "$candidate/Toolbox/scripts/carplay_v6_install.sh" alt
done

echo "RESULT: FAILED - no V6 installer found on the Toolbox SD card."
echo "Insert the package SD card and run Update Toolbox once. Nothing was changed."
exit 1
