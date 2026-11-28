#!/bin/sh
# Inject the proven CarPlay wheel-zoom bridge into the unified MMI Mirror JAR.
# This is a developer-side build step and never runs on the head unit.
set -eu
TZ=UTC
export TZ

ROOT=${1:-}
if [ -z "$ROOT" ]; then
    ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../../../.." && pwd)
fi
PROJECT=$(CDPATH= cd -- "$ROOT" && pwd)

SOURCE_JAR=${CARPLAY_WHEELZOOM_SOURCE_JAR:-$PROJECT/Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar}
TARGET_JAR=${CARPLAY_WHEELZOOM_TARGET_JAR:-$PROJECT/Toolbox/apps/mmi-mirror/carplay_hook-unified.jar}
TOOL_SRC=$PROJECT/Toolbox/carplay_alt_screen/hmi/wheel-zoom/tools/MirrorWheelZoomJarPatch.java
TEST_ROOT=$PROJECT/Toolbox/carplay_alt_screen/hmi/wheel-zoom/test
ASM_HOME=${ASM_HOME:-$HOME/AI/mib2q-carplay-rgi/toolchain/java}
ASM_CP=$ASM_HOME/asm-9.7.jar:$ASM_HOME/asm-tree-9.7.jar:$ASM_HOME/asm-analysis-9.7.jar

if [ -z "${JAVA8_HOME:-}" ]; then
    JAVA8_HOME=$(CDPATH= cd -- "$(dirname -- "$(command -v javac)")/.." && pwd)
fi
JAVAC=$JAVA8_HOME/bin/javac
JAVA=$JAVA8_HOME/bin/java
JAR=$JAVA8_HOME/bin/jar

[ -s "$SOURCE_JAR" ] || { echo "FAIL: source JAR missing: $SOURCE_JAR" >&2; exit 1; }
[ -s "$TARGET_JAR" ] || { echo "FAIL: target JAR missing: $TARGET_JAR" >&2; exit 1; }
[ -s "$ASM_HOME/asm-9.7.jar" ] || { echo "FAIL: ASM not found: $ASM_HOME" >&2; exit 1; }
[ -x "$JAVAC" ] || { echo "FAIL: javac not found: $JAVAC" >&2; exit 1; }

BUILD=$(mktemp -d "${TMPDIR:-/tmp}/mirror-wheelzoom.XXXXXX")
trap 'rm -rf "$BUILD"' 0 1 2 15

TOOL_CLASSES=$BUILD/tool
WORK=$BUILD/jar
mkdir -p "$TOOL_CLASSES" "$WORK"

"$JAVAC" -source 1.8 -target 1.8 -cp "$ASM_CP" \
    -d "$TOOL_CLASSES" "$TOOL_SRC"

CLUSTER_REL=de/audi/tghu/navi/app/cluster/ClusterService.class
CONTROLLER_REL=com/luka/carplay/cluster/ClusterStateController.class
BRIDGE_REL=com/luka/carplay/cluster/WheelZoomBridge.class
BRIDGE_INNER_REL=com/luka/carplay/cluster/WheelZoomBridge\$1.class

unzip -p "$TARGET_JAR" "$CLUSTER_REL" > "$BUILD/ClusterService.input.class"
"$JAVA" -cp "$TOOL_CLASSES:$ASM_CP" MirrorWheelZoomJarPatch \
    patch "$BUILD/ClusterService.input.class" "$BUILD/ClusterService.class"
unzip -p "$TARGET_JAR" "$CONTROLLER_REL" > "$BUILD/ClusterStateController.input.class"
"$JAVA" -cp "$TOOL_CLASSES:$ASM_CP" MirrorWheelZoomJarPatch \
    patch "$BUILD/ClusterStateController.input.class" \
    "$BUILD/ClusterStateController.class"

(
    cd "$WORK"
    "$JAR" xf "$TARGET_JAR"
)
mkdir -p "$WORK/com/luka/carplay/cluster"
unzip -p "$SOURCE_JAR" "$BRIDGE_REL" > "$WORK/$BRIDGE_REL"
unzip -p "$SOURCE_JAR" "$BRIDGE_INNER_REL" > "$WORK/$BRIDGE_INNER_REL"
cp "$BUILD/ClusterService.class" "$WORK/$CLUSTER_REL"
cp "$BUILD/ClusterStateController.class" "$WORK/$CONTROLLER_REL"

OUTPUT=$BUILD/carplay_hook-unified.jar
# Fixed mtimes keep the rebuilt JAR byte-identical across runs.
find "$WORK" -exec touch -t 198001010000.00 {} +
"$JAR" cfm "$OUTPUT" "$WORK/META-INF/MANIFEST.MF" -C "$WORK" .

unzip -p "$OUTPUT" "$CLUSTER_REL" > "$BUILD/ClusterService.verify.class"
"$JAVA" -cp "$TOOL_CLASSES:$ASM_CP" MirrorWheelZoomJarPatch \
    verify "$BUILD/ClusterService.verify.class"
unzip -p "$OUTPUT" "$CONTROLLER_REL" > "$BUILD/ClusterStateController.verify.class"
"$JAVA" -cp "$TOOL_CLASSES:$ASM_CP" MirrorWheelZoomJarPatch \
    verify "$BUILD/ClusterStateController.verify.class"
unzip -p "$OUTPUT" "$BRIDGE_REL" > "$BUILD/WheelZoomBridge.verify.class"
unzip -p "$OUTPUT" "$BRIDGE_INNER_REL" > "$BUILD/WheelZoomBridge\$1.verify.class"
[ -s "$BUILD/WheelZoomBridge.verify.class" ]
[ -s "$BUILD/WheelZoomBridge\$1.verify.class" ]

SMOKE_CLASSES=$BUILD/smoke
mkdir -p "$SMOKE_CLASSES"
"$JAVAC" -encoding UTF-8 -source 1.8 -target 1.8 \
    -cp "$OUTPUT" -d "$SMOKE_CLASSES" \
    "$TEST_ROOT/stubs/com/luka/carplay/cluster/ClusterStateController.java" \
    "$TEST_ROOT/MirrorWheelZoomBridgeTest.java"
"$JAVA" -cp "$SMOKE_CLASSES:$OUTPUT" MirrorWheelZoomBridgeTest

cp "$OUTPUT" "$TARGET_JAR"
chmod 644 "$TARGET_JAR"

echo "MIRROR_WHEEL_ZOOM_BUILD=PASS"
echo "TARGET=$TARGET_JAR"
echo "TARGET_SHA256=$(shasum -a 256 "$TARGET_JAR" | awk '{print $1}')"
