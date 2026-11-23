#!/bin/sh
# Apply the selected startup-voice payload to the installed second-screen ELF.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/bin:/usr/bin:/sbin:/usr/sbin:/mnt/app/armle/bin:/eso/bin
export PATH

V6_VOLUME=${V6_VOLUME:-}
for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    [ -n "$V6_VOLUME" ] && break
    [ -d "$candidate/Toolbox" ] && V6_VOLUME=$candidate
done
[ -n "$V6_VOLUME" ] || {
    echo "STARTUP_VOICE=FAIL reason=no_sd"
    exit 1
}

PREFIX=${CARPLAY_STARTUP_VOICE_PREFIX:-}
CFG=${CARPLAY_STARTUP_VOICE_CONFIG:-$PREFIX/mnt/app/root/carplay-altscreen/config.ini}
TARGET=$PREFIX/mnt/app/root/carplay-altscreen/bin/mirror/carplay-alt111-mirror-display
STATE=$PREFIX/mnt/app/root/carplay-altscreen/state/startup-voice.conf
VOICES=$V6_VOLUME/Toolbox/carplay_alt_screen/startup_voice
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

payload=$VOICES/$mode.audio
[ -s "$payload" ] || {
    echo "STARTUP_VOICE=FAIL reason=payload_missing path=$payload"
    exit 1
}
[ "$(wc -c < "$payload" | awk '{print $1+0}')" = "$AUDIO_BYTES" ] || {
    echo "STARTUP_VOICE=FAIL reason=payload_size"
    exit 1
}
[ -s "$TARGET" ] || {
    echo "STARTUP_VOICE=FAIL reason=target_missing path=$TARGET"
    exit 1
}

mount_rw || { echo "STARTUP_VOICE=FAIL reason=mount_app_rw"; exit 1; }
trap 'mount_ro' 0 1 2 15

tmp=$TARGET.startup-voice.$$
rm -f "$tmp" 2>/dev/null || true
cp "$TARGET" "$tmp" || exit 1
dd if="$payload" of="$tmp" bs=1 seek="$AUDIO_OFFSET" count="$AUDIO_BYTES" conv=notrunc 2>/dev/null || {
    rm -f "$tmp"; exit 1
}
[ "$(dd if="$tmp" bs=1 skip="$AUDIO_OFFSET" count="$AUDIO_BYTES" 2>/dev/null | cksum)" = \
  "$(cksum < "$payload")" ] || {
    rm -f "$tmp"
    echo "STARTUP_VOICE=FAIL reason=verify"
    exit 1
}
chmod 755 "$tmp" || { rm -f "$tmp"; exit 1; }
mv "$tmp" "$TARGET" || { rm -f "$tmp"; exit 1; }

mkdir -p "$(dirname "$STATE")" 2>/dev/null || true
printf 'mode=%s\npayload=%s\nenabled=%s\ncreated=%s\n' \
    "$mode" "$payload" "$([ "$mode" = off ] && echo 0 || echo 1)" \
    "$(date 2>/dev/null || echo unknown)" > "$STATE" 2>/dev/null || true
sync >/dev/null 2>&1 || true
mount_ro
trap - 0 1 2 15

echo "STARTUP_VOICE=APPLIED mode=$mode target=$TARGET"
