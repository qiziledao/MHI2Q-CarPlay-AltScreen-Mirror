#!/bin/sh
# Compile the V6 MMI settings classes and inject them into the two V6 HMI JARs.
# The existing hook classes are preserved byte-for-byte.
set -eu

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
ASM_CP=$HOME/AI/mib2q-carplay-rgi/toolchain/java/asm-9.7.jar:$HOME/AI/mib2q-carplay-rgi/toolchain/java/asm-tree-9.7.jar:$HOME/AI/mib2q-carplay-rgi/toolchain/java/asm-analysis-9.7.jar

[ -x "$JAVAC" ] || { echo "FAIL: javac not found: $JAVAC" >&2; exit 1; }
[ -s "$STOCK" ] || { echo "FAIL: stock jar not found: $STOCK" >&2; exit 1; }
mkdir -p "$CLASSDIR"

ALT_JAR="$PROJECT/Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar"
MIRROR_JAR="$PROJECT/Toolbox/apps/mmi-mirror/carplay_hook-unified.jar"
STABLE_JAR="$PROJECT/Toolbox/apps/carplay-rgi/carplay_hook.jar"
CP="$STOCK:$ALT_JAR:$MIRROR_JAR"

echo "Compiling V6 MMI settings UI..."
"$JAVAC" -encoding UTF-8 -source 1.3 -target 1.2 \
    -cp "$CP" -d "$CLASSDIR" \
    "$SRC/com/luka/carplay/connectivity/CarPlayConfigUi.java" \
    "$SRC/de/audi/tghu/connectivity/hmi/Activator.java"

echo "Injecting callbacks into stock ConnectivityScreenFactory..."
PATCH_TOOLS="$BUILD/patch-tools"
mkdir -p "$PATCH_TOOLS"
"$JAVAC" -source 1.8 -target 1.8 -cp "$ASM_CP" -d "$PATCH_TOOLS" \
    "$SRC/../tools/ConnectivityScreenFactoryPatch.java"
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
        rm -f "$target"
        "$JAR" cf "$target" .
    )
    echo "Injected menu: $target"
}

inject "$ALT_JAR"
inject "$MIRROR_JAR"
inject "$STABLE_JAR"

echo "MMI_MENU_BUILD=PASS"
echo "ALT_JAR=$(wc -c < "$ALT_JAR" | awk '{print $1+0}') bytes"
echo "MIRROR_JAR=$(wc -c < "$MIRROR_JAR" | awk '{print $1+0}') bytes"
echo "STABLE_JAR=$(wc -c < "$STABLE_JAR" | awk '{print $1+0}') bytes"
