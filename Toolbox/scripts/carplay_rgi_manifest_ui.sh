#!/bin/sh
# V6.3 native-menu bridge for the selected format-2 RGI card pack.
#
# Usage:
#   carplay_rgi_manifest_ui.sh index
#   carplay_rgi_manifest_ui.sh show
#   carplay_rgi_manifest_ui.sh set-alpha day|night <0-100>
#   carplay_rgi_manifest_ui.sh set-layout <layout> <default|left|center|right|hidden>
#   carplay_rgi_manifest_ui.sh set-pos <layout> <x> <y>
#   carplay_rgi_manifest_ui.sh set-scale <layout> <0.2-2.0>
#   carplay_rgi_manifest_ui.sh set-link <on|off>
#
# The SD copy is authoritative on the next boot. The in-car copy is updated too
# so the immediately restarted renderer sees the same values.
set -u

PATH=${PATH:+$PATH:}/proc/boot:/armle/bin:/bin:/usr/bin:/sbin:/usr/sbin:/mnt/app/armle/bin:/eso/bin
export PATH
LC_ALL=C
export LC_ALL

V6_VOLUME=${V6_VOLUME:-}
for candidate in /net/mmx/fs/sda0 /net/mmx/fs/sda1 /net/mmx/fs/sdb0 /net/mmx/fs/sdb1 /fs/sda0 /fs/sda1 /fs/sdb0 /fs/sdb1; do
    [ -n "$V6_VOLUME" ] && break
    if [ -d "$candidate/Toolbox" ]; then V6_VOLUME=$candidate; break; fi
done

CAR_PREFIX=${CARPLAY_RGI_PREFIX:-/mnt/app/root/carplay-altscreen}
SD_RGI=${V6_VOLUME:+$V6_VOLUME/RGI}
CAR_RGI=$CAR_PREFIX/RGI
TMP_ROOT=${ALT111_MIRROR_TMP_ROOT:-/tmp}
RW_MARK=$TMP_ROOT/carplay_rgi_manifest_ui.rw

rgi_lower() { printf '%s\n' "$1" | awk '{ printf "%s", tolower($0) }'; }

rgi_on_car() { [ -z "${CARPLAY_RGI_PREFIX:-}" ] && [ -d /proc/boot ] && [ -d /mnt/app ]; }
rgi_need_rw() {
    [ -f "$RW_MARK" ] && return 0
    if rgi_on_car; then mount -uw /mnt/app 2>/dev/null || return 1; fi
    : > "$RW_MARK" 2>/dev/null || true
}
rgi_done_rw() {
    [ -f "$RW_MARK" ] || return 0
    if rgi_on_car; then mount -ur /mnt/app 2>/dev/null || true; fi
    rm -f "$RW_MARK" 2>/dev/null || true
}
cleanup() { rgi_done_rw; }
trap cleanup 0 1 2 15

# rgi_get <file> <section> <key>
rgi_get() {
    [ -f "$1" ] || return 0
    awk -v sec="$(rgi_lower "$2")" -v key="$(rgi_lower "$3")" '
      BEGIN { cur=""; val=""; hit=0 }
      {
        line=$0; sub(/\r$/, "", line)
        sub(/^[ \t]+/, "", line); sub(/[ \t]+$/, "", line)
        if (line == "" || substr(line,1,1) == ";" || substr(line,1,1) == "#") next
        if (substr(line,1,1) == "[") {
          cur=tolower(substr(line,2)); sub(/\].*$/, "", cur)
          sub(/^[ \t]+/, "", cur); sub(/[ \t]+$/, "", cur); next
        }
        if (cur != sec) next
        eq=index(line,"="); if (!eq) next
        k=tolower(substr(line,1,eq-1)); sub(/^[ \t]+/, "", k); sub(/[ \t]+$/, "", k)
        if (k != key) next
        v=substr(line,eq+1); sub(/^[ \t]+/, "", v); sub(/[ \t]+$/, "", v)
        val=v; hit=1
      }
      END { if (hit) print val }' "$1" 2>/dev/null
}

# rgi_put <file> <section> <key> <value>: replace the winning key in place.
rgi_put() {
    rgi_put_file=$1; rgi_put_sec=$2; rgi_put_key=$3; rgi_put_val=$4
    [ -f "$rgi_put_file" ] || return 1
    rgi_put_tmp="$rgi_put_file.v63.$$"
    awk -v sec="$rgi_put_sec" -v key="$rgi_put_key" -v val="$rgi_put_val" '
      { line[NR]=$0 }
      END {
        n=NR; sl=tolower(sec); kl=tolower(key)
        cr=0; for(i=1;i<=n;i++) if(line[i] ~ /\r$/) { cr=1; break }
        eol=cr ? "\r" : ""
        cur=""; sechdr=0; klast=0; kline=0
        for(i=1;i<=n;i++) {
          s=line[i]; sub(/\r$/, "", s)
          t=s; sub(/^[ \t]+/, "", t); sub(/[ \t]+$/, "", t)
          if(t != "" && substr(t,1,1) == "[") {
            h=tolower(substr(t,2)); sub(/\].*$/, "", h)
            sub(/^[ \t]+/, "", h); sub(/[ \t]+$/, "", h); cur=h
            if(cur == sl) { sechdr=i; klast=0 }
            continue
          }
          if(cur != sl || sechdr == 0 || t == "") continue
          e=index(t,"="); if(!e) continue
          k=tolower(substr(t,1,e-1)); sub(/^[ \t]+/, "", k); sub(/[ \t]+$/, "", k)
          klast=i
          if(k == kl && kline == 0) kline=i
        }
        if(kline) {
          ind=line[kline]; sub(/[^ \t].*$/, "", ind)
          for(i=1;i<=n;i++) {
            if(i == kline) printf "%s%s = %s%s\n", ind, key, val, eol
            else printf "%s\n", line[i]
          }
          exit
        }
        if(sechdr) {
          kpos=klast ? klast : sechdr
          for(i=1;i<=n;i++) {
            printf "%s\n", line[i]
            if(i == kpos) printf "%s = %s%s\n", key, val, eol
          }
          exit
        }
        for(i=1;i<=n;i++) printf "%s\n", line[i]
        if(n > 0) printf "%s\n", eol
        printf "[%s]%s\n%s = %s%s\n", sec, eol, key, val, eol
      }' "$rgi_put_file" > "$rgi_put_tmp" 2>/dev/null || {
        rm -f "$rgi_put_tmp" 2>/dev/null
        return 1
      }
    if cat "$rgi_put_tmp" > "$rgi_put_file" 2>/dev/null; then
        rm -f "$rgi_put_tmp" 2>/dev/null
        return 0
    fi
    rm -f "$rgi_put_tmp" 2>/dev/null
    return 1
}

PACK_ROOT=""
PACK_NAME=""
SD_MANIFEST=""
CAR_MANIFEST=""

rgi_find_pack() {
    PACK_ROOT=""; PACK_NAME=""; SD_MANIFEST=""; CAR_MANIFEST=""
    # Follow the same pack the renderer will load: the menu's in-car override
    # first, then [rgi] pack, then the sorted-first entry. Writing into a
    # different pack is why edits could look like they did nothing.
    want=$(cat "$CAR_PREFIX/state/rgi-pack.want" 2>/dev/null || true)
    [ -n "$want" ] || want=$(rgi_config_pack)
    want=$(rgi_lower "$want")
    case "$want" in ''|auto|first) want="" ;; esac
    if [ -n "$want" ]; then
        for root in "$SD_RGI" "$CAR_RGI"; do
            [ -n "$root" ] && [ -d "$root" ] || continue
            [ -d "$root/$want" ] && [ -f "$root/$want/manifest.ini" ] || continue
            [ "$(rgi_get "$root/$want/manifest.ini" pack format)" = 2 ] || continue
            rgi_pack_select "$root" "$want"
            return 0
        done
    fi
    for root in "$SD_RGI" "$CAR_RGI"; do
        [ -n "$root" ] && [ -d "$root" ] || continue
        for candidate in "$root"/*; do
            [ -d "$candidate" ] && [ -f "$candidate/manifest.ini" ] || continue
            [ "$(rgi_get "$candidate/manifest.ini" pack format)" = 2 ] || continue
            rgi_pack_select "$root" "${candidate##*/}"
            return 0
        done
    done
    return 1
}

rgi_pack_select() {
    PACK_ROOT=$1
    PACK_NAME=$2
    SD_MANIFEST=""
    CAR_MANIFEST=""
    [ -n "$SD_RGI" ] && [ -f "$SD_RGI/$PACK_NAME/manifest.ini" ] &&
        SD_MANIFEST=$SD_RGI/$PACK_NAME/manifest.ini
    [ -f "$CAR_RGI/$PACK_NAME/manifest.ini" ] &&
        CAR_MANIFEST=$CAR_RGI/$PACK_NAME/manifest.ini
    return 0
}

rgi_config_pack() {
    for cfg in "$CAR_PREFIX/config.ini" "${V6_VOLUME:+$V6_VOLUME/config.ini}"; do
        [ -n "$cfg" ] && [ -f "$cfg" ] || continue
        rgi_get "$cfg" rgi pack
        return 0
    done
    return 0
}

manifest_get() {
    if [ -n "$CAR_MANIFEST" ] && [ -f "$CAR_MANIFEST" ]; then
        rgi_get "$CAR_MANIFEST" "$1" "$2"
    elif [ -n "$SD_MANIFEST" ] && [ -f "$SD_MANIFEST" ]; then
        rgi_get "$SD_MANIFEST" "$1" "$2"
    fi
}

manifest_write() {
    rgi_need_rw || return 1
    wrote=0
    if [ -n "$SD_MANIFEST" ] && [ -f "$SD_MANIFEST" ]; then
        rgi_put "$SD_MANIFEST" "$1" "$2" "$3" || return 1
        wrote=1
    fi
    if [ -n "$CAR_MANIFEST" ] && [ -f "$CAR_MANIFEST" ]; then
        rgi_put "$CAR_MANIFEST" "$1" "$2" "$3" || return 1
        wrote=1
    elif rgi_on_car; then
        return 1
    fi
    [ "$wrote" = 1 ]
}

color_percent() {
    awk -v v="$1" '
      function hex2(s, i, n, x) {
        s=toupper(s); x=0
        for(i=1;i<=length(s);i++) { n=index("0123456789ABCDEF",substr(s,i,1))-1; if(n<0)return -1; x=x*16+n }
        return x
      }
      BEGIN {
      if (v !~ /^#?([0-9A-Fa-f]{6})([0-9A-Fa-f]{2})$/) { print 50; exit }
      a = hex2(substr(v, length(v)-1)); p = int((255-a)*100/255 + 0.5)
      if (p < 0) p = 0
      if (p > 100) p = 100
      printf "%d\n", p
    }'
}

color_with_percent() {
    awk -v old="$1" -v fallback="$2" -v p="$3" 'BEGIN {
      v=old
      if (v !~ /^#?([0-9A-Fa-f]{6})([0-9A-Fa-f]{2})$/) v=fallback
      sub(/^#/, "", v); rgb=toupper(substr(v,1,6))
      a=int((100-p)*255/100 + 0.5)
      printf "#%s%02X\n", rgb, a
    }'
}

place_parts() {
    awk -F, -v raw="$1" -v name="$2" 'BEGIN {
      if (tolower(raw) == "hidden") { print "hidden 0 0 1"; exit }
      x=raw+0; y=0; s=1
      n=split(raw,a,",")
      if(n>=2) { x=a[1]+0; y=a[2]+0; s=(n>=3 ? a[3]+0 : 1) }
      if(name=="classic_small" || name=="sport_small") {
        if(n<3) s=0.8
      }
      print "shown",x,y,s
    }'
}

layout_index() {
    name=$1; raw=$(manifest_get layout "$name")
    [ "$(rgi_lower "$raw")" = hidden ] && { echo 4; return; }
    set -- $(place_parts "$raw" "$name")
    x=${2:-0}
    scale=${4:-1}
    card_w=$(manifest_get layout card_width); [ -n "$card_w" ] || card_w=264
    awk -v x="$x" -v w="$card_w" -v s="$scale" -v name="$name" 'BEGIN {
      max=1440-w*s; if(max<0) max=0
      d=149; if(name=="classic_small") d=748; if(name=="sport_small") d=0
      vals[0]=d; vals[1]=0; vals[2]=max/2; vals[3]=max
      best=0; bd=999999
      for(i=0;i<4;i++) { v=x-vals[i]; if(v<0)v=-v; if(v<bd){bd=v;best=i} }
      print best
    }'
}

rgi_index() {
    if ! rgi_find_pack; then
        printf 'available=0\nformat=0\npack=\n'
        printf 'day=0\nnight=0\nclassic_big=0\nsport_big=0\nclassic_small=0\nsport_small=0\nlink=1\n'
        return 0
    fi
    day_raw=$(manifest_get panel color)
    night_raw=$(manifest_get panel color_night)
    [ -n "$night_raw" ] || night_raw=$day_raw
    link_raw=$(manifest_get layout link_big)
    if [ -n "$link_raw" ]; then
        case "$(rgi_lower "$link_raw")" in off|0|false|no) link=0 ;; *) link=1 ;; esac
    elif [ "$(manifest_get layout classic_big)" = "$(manifest_get layout sport_big)" ]; then
        link=1
    else
        link=0
    fi
    printf 'available=1\nformat=2\npack=%s\n' "$PACK_NAME"
    printf 'day=%s\n' "$(color_percent "$day_raw")"
    printf 'night=%s\n' "$(color_percent "$night_raw")"
    for name in classic_big sport_big classic_small sport_small; do
        raw=$(manifest_get layout "$name")
        set -- $(place_parts "$raw" "$name")
        printf '%s=%s\n' "$name" "$(layout_index "$name")"
        printf '%s_x=%s\n' "$name" "${2:-0}"
        printf '%s_y=%s\n' "$name" "${3:-0}"
        printf '%s_scale=%s\n' "$name" "$(awk -v s="${4:-1}" 'BEGIN {
            v=s*100; printf "%d", int(v+0.5)
        }')"
    done
    printf 'link=%s\n' "$link"
}

rgi_show() {
    if ! rgi_find_pack; then
        echo "No editable format-2 RGI pack found."
        return 1
    fi
    echo "RGI pack: $PACK_NAME"
    echo "SD  : ${SD_MANIFEST:-not present}"
    echo "Car : ${CAR_MANIFEST:-not present}"
    rgi_index | tail -n 9
}

set_alpha() {
    which=$1; pct=$2
    case "$pct" in ''|*[!0-9]*) return 2 ;; esac
    [ "$pct" -ge 0 ] && [ "$pct" -le 100 ] || return 2
    rgi_find_pack || return 1
    if [ "$which" = day ]; then
        current=$(manifest_get panel color)
        value=$(color_with_percent "$current" '#10363CD8' "$pct")
        manifest_write panel color "$value" || return 1
    elif [ "$which" = night ]; then
        current=$(manifest_get panel color_night)
        [ -n "$current" ] || current=$(manifest_get panel color)
        value=$(color_with_percent "$current" '#10363CD8' "$pct")
        manifest_write panel color_night "$value" || return 1
    else
        return 2
    fi
    echo "RGI_PANEL which=$which transparency=$pct value=$value pack=$PACK_NAME"
}

set_layout() {
    name=$1; where=$2
    case "$name" in classic_big|sport_big|classic_small|sport_small) ;; *) return 2 ;; esac
    case "$where" in default|left|center|right|hidden) ;; *) return 2 ;; esac
    rgi_find_pack || return 1
    if [ "$where" = hidden ]; then
        value=hidden
    else
        raw=$(manifest_get layout "$name")
        set -- $(place_parts "$raw" "$name")
        scale=${4:-1}
        if [ "$(rgi_lower "$raw")" = hidden ]; then
            case "$name" in classic_small|sport_small) scale=0.8 ;; *) scale=1 ;; esac
        fi
        card_w=$(manifest_get layout card_width); [ -n "$card_w" ] || card_w=264
        y=21
        [ "$name" = classic_small ] && y=61
        [ "$name" = sport_small ] && y=177
        if [ "$where" = default ]; then
            case "$name" in
                classic_big|sport_big) x=149; y=21 ;;
                classic_small) x=748; y=61; scale=0.8 ;;
                sport_small) x=0; y=177; scale=0.8 ;;
            esac
        else
            x=$(awk -v where="$where" -v w="$card_w" -v s="$scale" 'BEGIN {
              max=1440-w*s; if(max<0)max=0
              if(where=="left") x=0; else if(where=="center") x=max/2; else x=max
              printf "%d", int(x+0.5)
            }')
        fi
        if awk -v s="$scale" 'BEGIN { exit(s == 1 ? 0 : 1) }'; then
            value="$x, $y"
        else
            value="$x, $y, $scale"
        fi
    fi
    manifest_write layout "$name" "$value" || return 1
    link_raw=$(manifest_get layout link_big)
    case "$(rgi_lower "$link_raw")" in off|0|false|no) link=0 ;; *) link=1 ;; esac
    if [ "$link" = 1 ]; then
        case "$name" in classic_big) manifest_write layout sport_big "$value" || return 1 ;; sport_big) manifest_write layout classic_big "$value" || return 1 ;; esac
    fi
    echo "RGI_LAYOUT name=$name place=$where value=$value link=$link pack=$PACK_NAME"
}

rgi_link_big() {
    link_name=$1; link_value=$2
    link_raw=$(manifest_get layout link_big)
    case "$(rgi_lower "$link_raw")" in off|0|false|no) link_on=0 ;; *) link_on=1 ;; esac
    [ "$link_on" = 1 ] || return 0
    case "$link_name" in
        classic_big) manifest_write layout sport_big "$link_value" || return 1 ;;
        sport_big) manifest_write layout classic_big "$link_value" || return 1 ;;
    esac
}

set_pos() {
    name=$1; pos_x=$2; pos_y=$3
    case "$name" in classic_big|sport_big|classic_small|sport_small) ;; *) return 2 ;; esac
    case "$pos_x" in ''|*[!0-9-]*) return 2 ;; esac
    case "$pos_y" in ''|*[!0-9-]*) return 2 ;; esac
    rgi_find_pack || return 1
    raw=$(manifest_get layout "$name")
    set -- $(place_parts "$raw" "$name")
    state=$1; scale=${4:-1}
    if [ "$state" = hidden ]; then
        case "$name" in classic_small|sport_small) scale=0.8 ;; *) scale=1 ;; esac
    fi
    card_w=$(manifest_get layout card_width); [ -n "$card_w" ] || card_w=288
    max_x=$(awk -v w="$card_w" -v s="$scale" 'BEGIN { m=1440-w*s; if(m<0)m=0; printf "%d", int(m+0.5) }')
    max_y=$(awk -v s="$scale" 'BEGIN { m=540-204*s; if(m<0)m=0; printf "%d", int(m+0.5) }')
    [ "$pos_x" -lt 0 ] && pos_x=0
    [ "$pos_x" -gt "$max_x" ] && pos_x=$max_x
    [ "$pos_y" -lt 0 ] && pos_y=0
    [ "$pos_y" -gt "$max_y" ] && pos_y=$max_y
    if awk -v s="$scale" 'BEGIN { exit(s == 1 ? 0 : 1) }'; then
        value="$pos_x, $pos_y"
    else
        value="$pos_x, $pos_y, $scale"
    fi
    manifest_write layout "$name" "$value" || return 1
    rgi_link_big "$name" "$value" || return 1
    echo "RGI_POS name=$name x=$pos_x y=$pos_y scale=$scale value=$value pack=$PACK_NAME"
}

set_scale() {
    name=$1; new_scale=$2
    case "$name" in classic_big|sport_big|classic_small|sport_small) ;; *) return 2 ;; esac
    case "$new_scale" in ''|.|*[!0-9.]*|*.*.*) return 2 ;; esac
    awk -v s="$new_scale" 'BEGIN { exit((s >= 0.2 && s <= 2.0) ? 0 : 1) }' || return 2
    rgi_find_pack || return 1
    raw=$(manifest_get layout "$name")
    set -- $(place_parts "$raw" "$name")
    state=$1; pos_x=${2:-0}; pos_y=${3:-0}
    if [ "$state" = hidden ]; then
        case "$name" in classic_small|sport_small) pos_x=748; pos_y=61 ;; *) pos_x=149; pos_y=21 ;; esac
    fi
    value="$pos_x, $pos_y, $new_scale"
    manifest_write layout "$name" "$value" || return 1
    rgi_link_big "$name" "$value" || return 1
    echo "RGI_SCALE name=$name scale=$new_scale value=$value pack=$PACK_NAME"
}

set_link() {
    requested=$1
    case "$requested" in on|off) ;; *) return 2 ;; esac
    rgi_find_pack || return 1
    manifest_write layout link_big "$requested" || return 1
    if [ "$requested" = on ]; then
        value=$(manifest_get layout classic_big)
        [ -n "$value" ] && manifest_write layout sport_big "$value" || return 1
    fi
    echo "RGI_LINK=$requested pack=$PACK_NAME"
}

action=${1:-index}
shift 2>/dev/null || true
case "$action" in
    index) rgi_index ;;
    show) rgi_show ;;
    set-alpha) [ $# -eq 2 ] || exit 2; set_alpha "$1" "$2" ;;
    set-layout) [ $# -eq 2 ] || exit 2; set_layout "$1" "$2" ;;
    set-pos) [ $# -eq 3 ] || exit 2; set_pos "$1" "$2" "$3" ;;
    set-scale) [ $# -eq 2 ] || exit 2; set_scale "$1" "$2" ;;
    set-link) [ $# -eq 1 ] || exit 2; set_link "$1" ;;
    *) echo "usage: $0 index|show|set-alpha day|night PCT|set-layout LAYOUT PLACE|set-pos LAYOUT X Y|set-scale LAYOUT SCALE|set-link on|off" >&2; exit 2 ;;
esac
