#!/bin/sh
# Select second-screen startup voice behavior without modifying the attested ELF.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/bin:/usr/bin:/sbin:/usr/sbin:/mnt/app/armle/bin:/eso/bin
export PATH

V6_VOLUME=${V6_VOLUME:-}
for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    [ -n "$V6_VOLUME" ] && break
    [ -d "$candidate/Toolbox" ] && V6_VOLUME=$candidate
done

PREFIX=${CARPLAY_STARTUP_VOICE_PREFIX:-}
CFG=${CARPLAY_STARTUP_VOICE_CONFIG:-$PREFIX/mnt/app/root/carplay-altscreen/config.ini}
TARGET=$PREFIX/mnt/app/root/carplay-altscreen/bin/mirror/carplay-alt111-mirror-display
STATE=$PREFIX/mnt/app/root/carplay-altscreen/state/startup-voice.conf
CAR_VOICES=$PREFIX/mnt/app/root/carplay-altscreen/startup_voice
SD_VOICES=${V6_VOLUME:+$V6_VOLUME/Toolbox/carplay_alt_screen/startup_voice}
if [ -s "$CAR_VOICES/off.audio" ]; then VOICES=$CAR_VOICES; else VOICES=$SD_VOICES; fi
AUDIO_OFFSET=${CARPLAY_STARTUP_AUDIO_OFFSET:-3933244}
AUDIO_BYTES=${CARPLAY_STARTUP_AUDIO_BYTES:-220726}
TESTING=${CARPLAY_STARTUP_VOICE_TESTING:-0}

voice_on_device() {
    [ -z "$PREFIX" ] && [ -d /proc/boot ] && [ -d /mnt/app ]
}

mount_rw() {
    if voice_on_device; then mount -uw /mnt/app >/dev/null 2>&1 || return 1; fi
    return 0
}

mount_ro() {
    if voice_on_device; then mount -ur /mnt/app >/dev/null 2>&1 || true; fi
}

cfg_get() {
    awk -v sec="$(printf '%s' "$1" | awk '{print tolower($0)}')" \
        -v key="$(printf '%s' "$2" | awk '{print tolower($0)}')" '
      { line=$0; sub(/\r$/,"",line); sub(/^[ \t]+/,"",line); sub(/[ \t]+$/,"",line)
        if(line=="" || substr(line,1,1)==";" || substr(line,1,1)=="#")next
        if(substr(line,1,1)=="["){cur=tolower(substr(line,2));sub(/\].*/,"",cur);next}
        if(cur!=sec)next; eq=index(line,"=");if(!eq)next
        k=tolower(substr(line,1,eq-1));sub(/^[ \t]+/,"",k);sub(/[ \t]+$/,"",k)
        if(k==key){v=substr(line,eq+1);sub(/^[ \t]+/,"",v);sub(/[ \t]+$/,"",v);val=v}
      } END{print val}' "$CFG" 2>/dev/null
}

mode=$(cfg_get startup_voice mode)
case "$(printf '%s' "$mode" | awk '{print tolower($0)}')" in
    ''|off) mode=off ;;
    sq5|original) mode=sq5 ;;
    custom) mode=custom ;;
    *) echo "STARTUP_VOICE=FAIL reason=bad_mode value=$mode"; exit 2 ;;
esac

[ -s "$TARGET" ] || {
    echo "STARTUP_VOICE=FAIL reason=target_missing path=$TARGET"
    exit 1
}

if [ "$mode" != off ]; then
    echo "STARTUP_VOICE=FAIL reason=attested_audio_section mode=$mode"
    echo "STARTUP_VOICE=PRESERVED target=$TARGET binary_changed=NO"
    exit 3
fi

mount_rw || {
    echo "STARTUP_VOICE=FAIL reason=mount_app_rw"
    exit 1
}
trap 'mount_ro' 0 1 2 15
mkdir -p "$(dirname "$STATE")" 2>/dev/null || true
printf 'requested_mode=%s\nactive_mode=%s\npayload=%s\nenabled=%s\ncreated=%s\n' \
    "$mode" off "preserved_attested" 0 \
    "$(date 2>/dev/null || echo unknown)" > "$STATE" 2>/dev/null || true
sync >/dev/null 2>&1 || true
mount_ro
trap - 0 1 2 15

echo "STARTUP_VOICE=APPLIED mode=off target=$TARGET binary_changed=NO"
