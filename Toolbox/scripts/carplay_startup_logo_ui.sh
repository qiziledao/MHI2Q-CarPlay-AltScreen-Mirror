#!/bin/sh
# V6.1 second-screen startup-logo selector.
# Swaps only the mirror display executable; code and secure sections are
# identical across variants. A runtime restart applies the new embedded clip.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/bin:/usr/bin:/sbin:/usr/sbin:/mnt/app/armle/bin:/eso/bin
export PATH

V6_VOLUME=${V6_VOLUME:-}
for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    [ -n "$V6_VOLUME" ] && break
    if [ -d "$candidate/Toolbox" ]; then V6_VOLUME=$candidate; break; fi
done

ROOT=${CARPLAY_STARTUP_LOGO_PREFIX:-}
CFG=${CARPLAY_STARTUP_LOGO_CONFIG:-$ROOT/mnt/app/root/carplay-altscreen/config.ini}
TARGET=$ROOT/mnt/app/root/carplay-altscreen/bin/mirror/carplay-alt111-mirror-display
CAR_LOGO_ROOT=$ROOT/mnt/app/root/carplay-altscreen/startup_logo
SD_LOGO_ROOT=${V6_VOLUME:+$V6_VOLUME/Toolbox/carplay_alt_screen/startup_logo}
if [ -s "$CAR_LOGO_ROOT/carplay-alt111-mirror-display-no-logo" ]; then
    VARIANTS=$CAR_LOGO_ROOT
elif [ -n "$SD_LOGO_ROOT" ]; then
    VARIANTS=$SD_LOGO_ROOT
else
    echo "STARTUP_LOGO=FAIL reason=no_variants"
    exit 1
fi
CAR_STOCK=$CAR_LOGO_ROOT/carplay-alt111-mirror-display-stock
SD_STOCK=${V6_VOLUME:+$V6_VOLUME/Toolbox/carplay_alt_screen/mirror_display/release/carplay-alt111-mirror-display}
if [ -s "$CAR_STOCK" ]; then STOCK=$CAR_STOCK; else STOCK=$SD_STOCK; fi
STATE=$ROOT/mnt/app/root/carplay-altscreen/state/startup-logo.conf
CAR_VOICE_UI=$ROOT/eso/hmi/engdefs/scripts/mqb/carplay_startup_voice_ui.sh
SD_VOICE_UI=${V6_VOLUME:+$V6_VOLUME/Toolbox/scripts/carplay_startup_voice_ui.sh}
if [ -s "$CAR_VOICE_UI" ]; then VOICE_UI=$CAR_VOICE_UI; else VOICE_UI=$SD_VOICE_UI; fi

logo_on_device() { [ -z "$ROOT" ] && [ -d /proc/boot ] && [ -d /mnt/app ]; }
logo_mount_rw() {
    if logo_on_device; then mount -uw /mnt/app >/dev/null 2>&1 || return 1; fi
    return 0
}
logo_mount_ro() {
    if logo_on_device; then mount -ur /mnt/app >/dev/null 2>&1 || true; fi
}
trap logo_mount_ro 0 1 2 15

logo_get() {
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

logo_copy() {
    src=$1
    [ -s "$src" ] || { echo "STARTUP_LOGO=FAIL reason=variant_missing path=$src"; return 1; }
    logo_mount_rw || { echo "STARTUP_LOGO=FAIL reason=mount_app_rw"; return 1; }
    mkdir -p "$(dirname "$TARGET")" "$(dirname "$STATE")" || return 1
    tmp=$TARGET.v65.$$
    rm -f "$tmp" 2>/dev/null || true
    cp "$src" "$tmp" || return 1
    chmod 755 "$tmp" || return 1
    [ "$(cksum < "$src")" = "$(cksum < "$tmp")" ] || { rm -f "$tmp"; return 1; }
    mv "$tmp" "$TARGET" || { rm -f "$tmp"; return 1; }
    printf 'enabled=%s\nanimation=%s\nsource=%s\n' "$enabled" "$animation" "$src" > "$STATE" || return 1
    sync >/dev/null 2>&1 || true
    logo_mount_ro
    if [ -s "$VOICE_UI" ]; then
        V6_VOLUME="$V6_VOLUME" \
        CARPLAY_STARTUP_VOICE_PREFIX="$ROOT" \
        CARPLAY_STARTUP_VOICE_CONFIG="$CFG" \
            /bin/sh "$VOICE_UI" || return 1
    fi
}

enabled=$(logo_get startup_logo enabled)
animation=$(logo_get startup_logo animation)
case "$(printf '%s' "$enabled" | awk '{print tolower($0)}')" in
    1|true|on|yes) enabled=1 ;;
    0|false|off|no) enabled=0 ;;
    *) echo "STARTUP_LOGO=FAIL reason=bad_enabled"; exit 2 ;;
esac
case "$(printf '%s' "$animation" | awk '{print tolower($0)}')" in
    ''|stock) animation=stock ;;
    audi|audi_neon) animation=audi ;;
    cupra|cupra_sq5) animation=audi ;;
    tech|tech_neon|tech_grid) animation=tech ;;
    *) echo "STARTUP_LOGO=FAIL reason=bad_animation"; exit 2 ;;
esac

if [ "$enabled" = 0 ]; then
    logo_copy "$VARIANTS/carplay-alt111-mirror-display-no-logo" || exit 1
elif [ "$animation" = audi ]; then
    logo_copy "$VARIANTS/carplay-alt111-mirror-display-audi-neon" || exit 1
elif [ "$animation" = tech ]; then
    logo_copy "$VARIANTS/carplay-alt111-mirror-display-tech" || exit 1
else
    logo_copy "$STOCK" || exit 1
fi

echo "STARTUP_LOGO=APPLIED enabled=$enabled animation=$animation target=$TARGET"
