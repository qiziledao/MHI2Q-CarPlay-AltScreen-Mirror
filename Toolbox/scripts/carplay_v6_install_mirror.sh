#!/bin/sh
for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    [ -s "$candidate/Toolbox/scripts/carplay_v6_install.sh" ] || continue
    exec /bin/sh "$candidate/Toolbox/scripts/carplay_v6_install.sh" mirror
done

echo "RESULT: FAILED - no V6 installer found on the Toolbox SD card."
echo "Nothing was changed."
exit 1
