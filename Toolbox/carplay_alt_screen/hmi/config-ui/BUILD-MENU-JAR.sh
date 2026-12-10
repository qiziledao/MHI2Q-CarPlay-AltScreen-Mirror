#!/bin/sh
# Compile the V6 MMI settings classes and inject them into the two V6 HMI JARs.
# The existing hook classes are preserved byte-for-byte.
set -eu
TZ=UTC
export TZ

ROOT=${1:-}
if [ -z "$ROOT" ]; then
    ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../../../.." && pwd)
fi
PROJECT=$(CDPATH= cd -- "$ROOT" && pwd)
SRC="$PROJECT/Toolbox/carplay_alt_screen/hmi/config-ui/src"
STOCK=${CARPLAY_STOCK_JAR:-$HOME/AI/mib2q-carplay-rgi/java_stock/CN_MU1003_lsd.jar}
if [ -z "${JAVA8_HOME:-}" ]; then
    JAVA8_HOME=$(CDPATH= cd -- "$(dirname -- "$(command -v javac)")/.." && pwd)
fi
JAVAC="$JAVA8_HOME/bin/javac"
JAR="$JAVA8_HOME/bin/jar"
if [ -n "${CARPLAY_MENU_BUILD_DIR:-}" ]; then
    BUILD=$CARPLAY_MENU_BUILD_DIR
    CLEAN_BUILD=0
else
    BUILD=$(mktemp -d "${TMPDIR:-/tmp}/cpv6-menu.XXXXXX")
    CLEAN_BUILD=1
    trap '[ "$CLEAN_BUILD" = 0 ] || rm -rf "$BUILD"' EXIT HUP INT TERM
fi
CLASSDIR="$BUILD/classes"
ASM_HOME=${ASM_HOME:-$HOME/AI/mib2q-carplay-rgi/toolchain/java}
ASM_CP="$ASM_HOME/asm-9.7.jar:$ASM_HOME/asm-tree-9.7.jar:$ASM_HOME/asm-analysis-9.7.jar"

[ -x "$JAVAC" ] || { echo "FAIL: javac not found: $JAVAC" >&2; exit 1; }
[ -s "$ASM_HOME/asm-9.7.jar" ] || { echo "FAIL: ASM not found: $ASM_HOME" >&2; exit 1; }
[ -s "$STOCK" ] || { echo "FAIL: stock jar not found: $STOCK" >&2; exit 1; }
mkdir -p "$CLASSDIR"

ALT_JAR="$PROJECT/Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar"
MIRROR_JAR="$PROJECT/Toolbox/apps/mmi-mirror/carplay_hook-unified.jar"
STABLE_JAR="$PROJECT/Toolbox/apps/carplay-rgi/carplay_hook.jar"
CP="$STOCK:$ALT_JAR:$MIRROR_JAR"

TOUCHPOINT_DIR="$PROJECT/Toolbox/carplay_alt_screen/hmi/touchpoint"
if [ -s "$TOUCHPOINT_DIR/carplay_hook-touchpoint-donor.jar" ]; then
    echo "Merging touchpoint classes into the HMI JARs..."
    JAR="$JAR" sh "$TOUCHPOINT_DIR/MERGE-TOUCHPOINT.sh" "$ALT_JAR"
    JAR="$JAR" sh "$TOUCHPOINT_DIR/MERGE-TOUCHPOINT.sh" --overlay "$MIRROR_JAR"
    JAR="$JAR" sh "$TOUCHPOINT_DIR/MERGE-TOUCHPOINT.sh" --overlay "$STABLE_JAR"
fi

echo "Compiling V6 MMI settings UI..."
"$JAVAC" -encoding UTF-8 -source 1.3 -target 1.2 \
    -cp "$CP" -d "$CLASSDIR" \
    "$SRC/com/luka/carplay/connectivity/CarPlayConfigUi.java" \
    "$SRC/com/luka/carplay/connectivity/RgiCardDrag.java" \
    "$SRC/de/audi/tghu/connectivity/hmi/Activator.java" \
    "$SRC/com/luka/carplay/touchpoint/TouchpadSpeed.java" \
    "$SRC/com/luka/carplay/touchpoint/TouchpadLifecycle.java"

echo "Injecting callbacks into stock ConnectivityScreenFactory..."
PATCH_TOOLS="$BUILD/patch-tools"
mkdir -p "$PATCH_TOOLS"
"$JAVAC" -source 1.8 -target 1.8 -cp "$ASM_CP" -d "$PATCH_TOOLS" \
    "$SRC/../tools/ConnectivityScreenFactoryPatch.java" \
    "$SRC/../tools/TouchPointSpeedPatch.java" \
    "$SRC/../tools/TouchPointCompatPatch.java" \
    "$SRC/../tools/OldHookTouchpointPatch.java"
FACTORY_CLASS="$BUILD/ConnectivityScreenFactory.class"
FACTORY_REL=de/audi/tghu/connectivity/hmi/evohigh/ConnectivityScreenFactory.class
unzip -p "$STOCK" "$FACTORY_REL" > "$FACTORY_CLASS"
"$JAVA8_HOME/bin/java" -cp "$PATCH_TOOLS:$ASM_CP" \
    ConnectivityScreenFactoryPatch "$FACTORY_CLASS" "$FACTORY_CLASS.patched"
mkdir -p "$CLASSDIR/$(dirname "$FACTORY_REL")"
cp "$FACTORY_CLASS.patched" "$CLASSDIR/$FACTORY_REL"

inject() {
    target=$1
    work="$BUILD/inject-$(basename "$target" .jar)"
    rm -rf "$work"
    mkdir -p "$work"
    (
        cd "$work"
        "$JAR" xf "$target"
        cp -R "$CLASSDIR/." .
        TOUCHPOINT_CLASS="$work/com/luka/carplay/touchpoint/TouchPointEngine.class"
        if [ -f "$TOUCHPOINT_CLASS" ]; then
            "$JAVA8_HOME/bin/java" -cp "$PATCH_TOOLS:$ASM_CP" \
                TouchPointSpeedPatch "$TOUCHPOINT_CLASS" "$TOUCHPOINT_CLASS.patched"
            mv "$TOUCHPOINT_CLASS.patched" "$TOUCHPOINT_CLASS"
            "$JAVA8_HOME/bin/java" -cp "$PATCH_TOOLS:$ASM_CP" \
                TouchPointCompatPatch "$TOUCHPOINT_CLASS" "$TOUCHPOINT_CLASS.patched"
            mv "$TOUCHPOINT_CLASS.patched" "$TOUCHPOINT_CLASS"
            HOOK_CLASS="$work/com/luka/carplay/CarPlayHook.class"
            if [ -f "$HOOK_CLASS" ]; then
                "$JAVA8_HOME/bin/java" -cp "$PATCH_TOOLS:$ASM_CP" \
                    OldHookTouchpointPatch "$HOOK_CLASS" "$HOOK_CLASS.patched"
                mv "$HOOK_CLASS.patched" "$HOOK_CLASS"
            fi
        fi
        rm -f "$target"
        # Fixed mtimes keep the rebuilt JAR byte-identical across runs.
        find . -exec touch -t 198001010000.00 {} +
        "$JAR" cf "$target" .
    )
    echo "Injected menu: $target"
}

inject "$ALT_JAR"
inject "$MIRROR_JAR"
inject "$STABLE_JAR"

menu_sha256() {
    if command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        sha256sum "$1" | awk '{print $1}'
    fi
}

replace_key() {
    replace_file=$1
    replace_key=$2
    replace_value=$3
    replace_tmp="$replace_file.new.$$"
    awk -v key="$replace_key" -v value="$replace_value" '
        index($0, key "=") == 1 { print key "=" value; next }
        { print }
    ' "$replace_file" > "$replace_tmp" || return 1
    mv "$replace_tmp" "$replace_file"
}

ALT_INFO="$PROJECT/Toolbox/carplay_alt_screen/hmi/BUILD_INFO.txt"
ALT_SIZE=$(wc -c < "$ALT_JAR" | awk '{print $1+0}')
ALT_CKSUM=$(cksum < "$ALT_JAR" | awk '{print $1}')
ALT_SHA=$(menu_sha256 "$ALT_JAR")
replace_key "$ALT_INFO" jar_size "$ALT_SIZE" || exit 1
replace_key "$ALT_INFO" jar_cksum "$ALT_CKSUM" || exit 1
replace_key "$ALT_INFO" jar_sha256 "$ALT_SHA" || exit 1

MIRROR_SUMS="$PROJECT/Toolbox/apps/mmi-mirror/V2.2-SHA256SUMS"
MIRROR_SHA=$(menu_sha256 "$MIRROR_JAR")
MIRROR_SIZE=$(wc -c < "$MIRROR_JAR" | awk '{print $1+0}')
MIRROR_SUMS_TMP="$MIRROR_SUMS.new.$$"
awk -v sum="$MIRROR_SHA" '
    $2 == "carplay_hook-unified.jar" {
        printf "%s  %s\n", sum, $2
        next
    }
    { print }
' "$MIRROR_SUMS" > "$MIRROR_SUMS_TMP" || exit 1
mv "$MIRROR_SUMS_TMP" "$MIRROR_SUMS"

MIRROR_READY="$PROJECT/Toolbox/apps/mmi-mirror/V2.2-ARTIFACT-READY"
replace_key "$MIRROR_READY" UnifiedJarSize "$MIRROR_SIZE" || exit 1
replace_key "$MIRROR_READY" UnifiedJarSHA256 "$(printf '%s' "$MIRROR_SHA" | tr '[:lower:]' '[:upper:]')" || exit 1

echo "MMI_MENU_BUILD=PASS"
echo "ALT_JAR=$(wc -c < "$ALT_JAR" | awk '{print $1+0}') bytes"
echo "MIRROR_JAR=$(wc -c < "$MIRROR_JAR" | awk '{print $1+0}') bytes"
echo "STABLE_JAR=$(wc -c < "$STABLE_JAR" | awk '{print $1+0}') bytes"
