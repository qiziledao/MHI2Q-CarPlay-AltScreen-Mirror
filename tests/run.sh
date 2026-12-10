#!/bin/sh
# Offline regression tests for the native controls and second-screen runtime.
# Runs on macOS/Linux without a head unit. No vehicle files are touched.
set -u

HERE=$(CDPATH= cd "${0%/*}" 2>/dev/null && pwd) || exit 2
WORKSPACE=$(CDPATH= cd "$HERE/.." 2>/dev/null && pwd) || exit 2
PACKAGE="$WORKSPACE"
APPLY="$PACKAGE/Toolbox/scripts/carplay_apply_runtime.sh"
COMMON="$PACKAGE/Toolbox/scripts/carplay_v6_common.sh"
CFG_UI="$PACKAGE/Toolbox/scripts/altscreen_cfg_ui.sh"
RGI_MENU="$PACKAGE/Toolbox/scripts/carplay_rgi_manifest_ui.sh"
BOOT_UI="$PACKAGE/Toolbox/scripts/carplay_startup_logo_ui.sh"

pass=0
fail=0
case_dir=""
case_name=""

cleanup_case() {
    if [ -n "$case_dir" ] && [ -s "$case_dir/mirror-launcher.pid" ]; then
        test_pid=$(cat "$case_dir/mirror-launcher.pid" 2>/dev/null || true)
        case "$test_pid" in
            ''|*[!0-9]*) ;;
            *) kill -TERM "$test_pid" 2>/dev/null || true ;;
        esac
    fi
    if [ -n "$case_dir" ] && [ -s "$case_dir/prefix/tmp/altscreen_stream_supervisor.pid" ]; then
        test_pid=$(cat "$case_dir/prefix/tmp/altscreen_stream_supervisor.pid" 2>/dev/null || true)
        case "$test_pid" in
            ''|*[!0-9]*) ;;
            *) kill -TERM "$test_pid" 2>/dev/null || true ;;
        esac
    fi
    [ -z "$case_dir" ] || rm -rf "$case_dir"
    case_dir=""
}
trap cleanup_case 0 1 2 15

begin_case() {
    cleanup_case
    case_name=$1
    case_dir=$(mktemp -d "${TMPDIR:-/tmp}/carplay-v65-test.XXXXXX") || exit 2
    printf '%-58s ' "$case_name"
}

ok() {
    pass=$((pass + 1))
    echo "PASS"
}

bad() {
    fail=$((fail + 1))
    echo "FAIL - $*"
    if [ "${TEST_VERBOSE:-0}" = 1 ] && [ -n "${output:-}" ] && [ -f "$output" ]; then
        sed -n '1,140p' "$output"
        if [ -n "${state:-}" ]; then
            echo "--- current state"
            sed -n '1,20p' "$state/screen.conf" "$state/card.conf" "$state/rgi.conf" "$state/siri.conf"
            echo "--- next state"
            sed -n '1,20p' "$next/screen.conf" "$next/card.conf" "$next/rgi.conf" "$next/siri.conf"
        fi
    fi
}

assert_contains() {
    file=$1
    text=$2
    grep -F "$text" "$file" >/dev/null 2>&1
}

assert_not_contains() {
    file=$1
    text=$2
    ! grep -F "$text" "$file" >/dev/null 2>&1
}

write_states() {
    target=$1
    fps=$2
    resolution=$3
    physical=$4
    card_enable=$5
    card_position=$6
    rgi_enable=$7
    rgi_opacity=$8
    rgi_frame=$9
    siri=${10}
    mkdir -p "$target"
    printf 'module=screen\nversion=1\nsource=test\nfps=%s\nresolution=%s\nphysical_size=%s\nresult=ok\neof=1\n' \
        "$fps" "$resolution" "$physical" > "$target/screen.conf"
    printf 'module=card\nversion=1\nsource=test\nenable=%s\nposition=%s\nresult=ok\neof=1\n' \
        "$card_enable" "$card_position" > "$target/card.conf"
    printf 'module=rgi\nversion=1\nsource=test\nenable=%s\nopacity=%s\nblack_frame=%s\nresult=ok\neof=1\n' \
        "$rgi_enable" "$rgi_opacity" "$rgi_frame" > "$target/rgi.conf"
    printf 'module=siri\nversion=1\nsource=test\nshort_press=%s\nresult=ok\neof=1\n' \
        "$siri" > "$target/siri.conf"
}

prepare_apply_case() {
    sd="$case_dir/sd"
    prefix="$case_dir/prefix"
    root="$prefix/mnt/app/root/carplay-altscreen"
    runtime="$root/bin/mirror"
    state="$root/state"
    mode_file="$prefix/mnt/app/root/carplay-mode/selected"
    tmp="$prefix/tmp"
    next="$case_dir/next"
    output="$case_dir/output.txt"
    mkdir -p "$sd/Toolbox/scripts" "$runtime" "$state" "$(dirname "$mode_file")" "$tmp"
    cp "$COMMON" "$sd/Toolbox/scripts/carplay_v6_common.sh"
    cp "$PACKAGE/Toolbox/scripts/carplay_rgi_hot_reload.sh" \
        "$sd/Toolbox/scripts/carplay_rgi_hot_reload.sh"
    printf 'alt\n' > "$mode_file"

    cat > "$runtime/altscreen_config.sh" <<'MOCK'
#!/bin/sh
set -eu
[ "${1:-}" = resolve ] || exit 2
for name in screen card rgi siri; do
    if [ "${TEST_SKIP_STATE:-}" = "$name" ]; then
        rm -f "$TEST_STATE/$name.conf"
        continue
    fi
    cp "$TEST_NEXT_DIR/$name.conf" "$TEST_STATE/$name.conf"
done
echo "CONFIG result=ok mock=1"
MOCK

    cat > "$runtime/stop_vehicle.sh" <<'MOCK'
#!/bin/sh
if [ "${TEST_STOP_RC:-0}" != 0 ]; then
    echo "MOCK_STOP=FAILED rc=$TEST_STOP_RC" >&2
    exit "$TEST_STOP_RC"
fi
printf '' > "$CARPLAY_APPLY_PREFIX/tmp/altscreen_mirror.stop.requested"
echo "MOCK_STOP=SUCCESS"
MOCK

    cat > "$runtime/stream_supervisor.sh" <<'MOCK'
#!/bin/sh
if [ "${TEST_SUPERVISOR_RC:-0}" != 0 ]; then
    echo "MOCK_SUPERVISOR=FAILED rc=$TEST_SUPERVISOR_RC" >&2
    exit "$TEST_SUPERVISOR_RC"
fi
mkdir -p "$CARPLAY_APPLY_PREFIX/tmp" 2>/dev/null || true
printf 'started\n' > "$CARPLAY_APPLY_PREFIX/tmp/supervisor-started.marker"
printf '%s\n' "$$" > "$CARPLAY_APPLY_PREFIX/tmp/altscreen_stream_supervisor.pid"
echo "MOCK_SUPERVISOR=STARTED pid=$$"
[ "${TEST_SUPERVISOR_EXIT_AFTER_PUBLISH:-0}" = 1 ] && exit 0
trap 'exit 0' 1 2 15
while :; do sleep 1; done
MOCK

    skip_state=""
    write_states "$state" 30 1440x455 200x75 on left off 1.0 1 off
    write_states "$next" 30 1440x455 200x75 on left off 1.0 1 off
    [ -f "$state/screen.conf" ] || {
        echo "TEST SETUP ERROR: missing $state/screen.conf"
        exit 2
    }
}

run_apply_case() {
    stop_rc=${1:-0}
    supervisor_rc=${2:-0}
    exit_after_publish=${3:-0}
    [ -f "$state/screen.conf" ] || {
        echo "TEST RUN ERROR: missing $state/screen.conf before apply"
        exit 2
    }
    : > "$output"
    V6_VOLUME="$sd" \
    V6_LOG_ROOT="$sd/logs" \
    CARPLAY_APPLY_PREFIX="$prefix" \
    CARPLAY_APPLY_WAIT_SECONDS=2 \
    TEST_STATE="$state" \
    TEST_NEXT_DIR="$next" \
    TEST_STOP_RC="$stop_rc" \
    TEST_SUPERVISOR_RC="$supervisor_rc" \
    TEST_SUPERVISOR_EXIT_AFTER_PUBLISH="$exit_after_publish" \
    TEST_SKIP_STATE="${skip_state:-}" \
        /bin/sh "$APPLY" > "$output" 2>&1
    apply_rc=$?
}

begin_case "Syntax: hot-apply and green-menu scripts"
if sh -n "$APPLY" && sh -n "$CFG_UI" && sh -n "$RGI_MENU" && sh -n "$BOOT_UI" &&
   sh -n "$PACKAGE/Toolbox/scripts/carplay_mode.sh" &&
   sh -n "$PACKAGE/Toolbox/scripts/carplay_hot_mode.sh" &&
   sh -n "$PACKAGE/Toolbox/scripts/carplay_startup_voice_ui.sh" &&
   sh -n "$PACKAGE/Toolbox/carplay_alt_screen/hmi/wheel-zoom/build_mirror_wheel_zoom.sh"; then
    ok
else
    bad "shell syntax error"
fi

begin_case "Green Menu exposes install, uninstall, collect logs and map centering"
gem_menu="$PACKAGE/Toolbox/GEM/mqb-carplayV6.esd"
alt_wrapper="$PACKAGE/Toolbox/scripts/carplay_v6_install_alt.sh"
mirror_wrapper="$PACKAGE/Toolbox/scripts/carplay_v6_install_mirror.sh"
if [ "$(grep -c '^script' "$gem_menu")" = 4 ] &&
   assert_contains "$gem_menu" "INSTALL / UPDATE" &&
   assert_contains "$gem_menu" "UNINSTALL / RESTORE FACTORY" &&
   assert_contains "$gem_menu" "COLLECT LOGS" &&
   assert_contains "$gem_menu" "CENTER MAP" &&
   assert_not_contains "$gem_menu" "CarPlay Settings" &&
   assert_not_contains "$gem_menu" "TEST PREFLIGHT" &&
   [ ! -e "$PACKAGE/Toolbox/GEM/mqb-carplaycfg.esd" ] &&
   [ ! -e "$PACKAGE/Toolbox/GEM/mqb-mmiMirror.esd" ] &&
   assert_contains "$alt_wrapper" '$candidate/Toolbox/scripts/carplay_v6_install.sh' &&
   assert_not_contains "$alt_wrapper" '${0%/*}/carplay_v6_install.sh' &&
   assert_contains "$mirror_wrapper" '$candidate/Toolbox/scripts/carplay_v6_install.sh' &&
   assert_not_contains "$mirror_wrapper" '${0%/*}/carplay_v6_install.sh'; then
    ok
else
    bad "green menu entries are not install, uninstall, collect logs and center map"
fi

begin_case "Software-update metainfo preserves the vehicle-tested layout"
update_meta="$PACKAGE/metainfo2.txt"
if grep -q '^release = "MQB Coding Toolbox"' "$update_meta" &&
   grep -q '^skipSaveTrainName = "true"' "$update_meta" &&
   grep -q '^FinalScript = "./Toolbox/final/finalScript.sh"' "$update_meta" &&
   grep -q '^\[Toolbox\\final\\Dir\]' "$update_meta" &&
   grep -q '^CheckSumSize = "524288"' "$update_meta" &&
   grep -q 'Version = "6100"' "$update_meta"; then
    ok
else
    bad "metainfo descriptor layout or version is invalid"
fi

begin_case "Vehicle payload text files keep CRLF line endings"
crlf_ok=1
for crlf_file in "$PACKAGE/metainfo2.txt" "$PACKAGE/Toolbox/GEM/mqb-main.esd"; do
    crlf_lines=$(wc -l < "$crlf_file" | tr -d ' ')
    crlf_cr=$(tr -cd '\r' < "$crlf_file" | wc -c | tr -d ' ')
    [ "$crlf_lines" = "$crlf_cr" ] || crlf_ok=0
done
if [ "$crlf_ok" = 1 ]; then
    ok
else
    bad "metainfo2.txt or mqb-main.esd lost its CRLF line endings"
fi

begin_case "Software-update metainfo declares the real green-menu ESD bytes"
gem_main="$PACKAGE/Toolbox/GEM/mqb-main.esd"
gem_sha=$(shasum -a 1 "$gem_main" | awk '{print $1}')
gem_size=$(wc -c < "$gem_main" | tr -d ' ')
if grep -q "CheckSum = \"$gem_sha\"" "$update_meta" &&
   grep -q "FileSize = \"$gem_size\"" "$update_meta"; then
    ok
else
    bad "metainfo2.txt CheckSum/FileSize do not match mqb-main.esd"
fi

begin_case "Stale restore and mode markers recover after a real reboot"
installer="$PACKAGE/Toolbox/scripts/carplay_v6_install.sh"
if assert_contains "$installer" "RESTORE_PENDING_REBOOT=CLEARED reboot_seen=YES" &&
   assert_contains "$installer" ".carplay_v6_restore_pending_boot" &&
   assert_contains "$installer" "EXISTING_MODE_SNAPSHOT=UNUSABLE action=FULL_REINSTALL" &&
   assert_contains "$installer" "mode snapshot is missing or damaged" &&
   assert_contains "$COMMON" ".carplay_v6_restore_pending_boot"; then
    ok
else
    bad "stale restore/mode marker recovery is incomplete"
fi

begin_case "Toolbox update removes the obsolete config menu"
if assert_contains "$PACKAGE/Toolbox/scripts/update_toolbox.sh" \
       "rm -f /eso/hmi/engdefs/mqb-carplaycfg.esd" &&
   assert_contains "$PACKAGE/Toolbox/scripts/update_toolbox.sh" \
       "/eso/hmi/engdefs/mqb-mmiMirror.esd"; then
    ok
else
    bad "obsolete Green Menu file is not removed"
fi

begin_case "MMI Mirror uses maximal aspect-fit geometry and sport-left offset"
mirror_cfg="$PACKAGE/Toolbox/apps/mmi-mirror/config.local"
if [ "$(grep -c '^MMI_.*_SCALE=0\.94$' "$mirror_cfg")" = 4 ] &&
   assert_contains "$mirror_cfg" "MMI_SPORT_SMALL_OFFSET_X=-476" &&
   assert_contains "$mirror_cfg" "MMI_SPORT_SMALL_OFFSET_Y=0" &&
   assert_contains "$mirror_cfg" "MMI_CLASSIC_FULL_OFFSET_Y=0"; then
    ok
else
    bad "MMI Mirror max/left geometry defaults are incorrect"
fi

begin_case "MMI Mirror unified JAR exposes CarPlay wheel zoom"
mirror_jar="$PACKAGE/Toolbox/apps/mmi-mirror/carplay_hook-unified.jar"
mirror_sums="$PACKAGE/Toolbox/apps/mmi-mirror/V2.2-SHA256SUMS"
mirror_sha=$(shasum -a 256 "$mirror_jar" | awk '{print $1}')
if jar tf "$mirror_jar" | grep -q '^com/luka/carplay/cluster/WheelZoomBridge.class$' &&
   javap -classpath "$mirror_jar" -p -c \
       de.audi.tghu.navi.app.cluster.ClusterService |
       grep -q 'WheelZoomBridge.onMagnificationChanged:(I)V' &&
   javap -classpath "$mirror_jar" -p -c \
       com.luka.carplay.cluster.ClusterStateController |
       grep -q 'WheelZoomBridge.reset:()V' &&
   grep -q "^$mirror_sha  carplay_hook-unified.jar$" "$mirror_sums"; then
    ok
else
    bad "MMI Mirror wheel-zoom callback or artifact hash is missing"
fi

begin_case "Second-screen startup selector swaps stock/Audi Neo/off variants"
boot_sd="$case_dir/boot-sd"
boot_root="$case_dir/boot-root"
boot_cfg="$boot_root/mnt/app/root/carplay-altscreen/config.ini"
boot_target="$boot_root/mnt/app/root/carplay-altscreen/bin/mirror/carplay-alt111-mirror-display"
mkdir -p "$boot_sd/Toolbox/carplay_alt_screen/mirror_display/release" \
    "$boot_sd/Toolbox/carplay_alt_screen/startup_logo" "$(dirname "$boot_cfg")" \
    "$(dirname "$boot_target")"
cp "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/carplay-alt111-mirror-display" \
    "$boot_sd/Toolbox/carplay_alt_screen/mirror_display/release/"
cp "$PACKAGE/Toolbox/carplay_alt_screen/startup_logo/"* \
    "$boot_sd/Toolbox/carplay_alt_screen/startup_logo/"
printf '%s\n' '[startup_logo]' 'enabled = true' 'animation = audi' > "$boot_cfg"
V6_VOLUME="$boot_sd" CARPLAY_STARTUP_LOGO_PREFIX="$boot_root" \
    /bin/sh "$BOOT_UI" apply > "$case_dir/logo-audi.txt" 2>&1
audi_rc=$?
audi_sum=$(shasum -a 256 "$boot_target" | awk '{print $1}')
expected_audi=$(shasum -a 256 \
    "$boot_sd/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-audi-neon" |
    awk '{print $1}')
printf '%s\n' '[startup_logo]' 'enabled = true' 'animation = cupra' > "$boot_cfg"
V6_VOLUME="$boot_sd" CARPLAY_STARTUP_LOGO_PREFIX="$boot_root" \
    /bin/sh "$BOOT_UI" apply > "$case_dir/logo-legacy-cupra.txt" 2>&1
legacy_rc=$?
legacy_sum=$(shasum -a 256 "$boot_target" | awk '{print $1}')
printf '%s\n' '[startup_logo]' 'enabled = false' 'animation = audi' > "$boot_cfg"
V6_VOLUME="$boot_sd" CARPLAY_STARTUP_LOGO_PREFIX="$boot_root" \
    /bin/sh "$BOOT_UI" apply > "$case_dir/logo-off.txt" 2>&1
off_rc=$?
off_sum=$(shasum -a 256 "$boot_target" | awk '{print $1}')
expected_off=$(shasum -a 256 \
    "$boot_sd/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-no-logo" |
    awk '{print $1}')
printf '%s\n' '[startup_logo]' 'enabled = true' 'animation = stock' > "$boot_cfg"
V6_VOLUME="$boot_sd" CARPLAY_STARTUP_LOGO_PREFIX="$boot_root" \
    /bin/sh "$BOOT_UI" apply > "$case_dir/logo-stock.txt" 2>&1
stock_rc=$?
stock_sum=$(shasum -a 256 "$boot_target" | awk '{print $1}')
expected_stock=$(shasum -a 256 \
    "$boot_sd/Toolbox/carplay_alt_screen/mirror_display/release/carplay-alt111-mirror-display" |
    awk '{print $1}')
if [ "$audi_rc" -eq 0 ] && [ "$legacy_rc" -eq 0 ] &&
   [ "$off_rc" -eq 0 ] && [ "$stock_rc" -eq 0 ] &&
   [ "$audi_sum" = "$expected_audi" ] &&
   [ "$legacy_sum" = "$expected_audi" ] &&
   [ "$off_sum" = "$expected_off" ] &&
   [ "$stock_sum" = "$expected_stock" ] &&
   assert_contains "$case_dir/logo-legacy-cupra.txt" \
       "STARTUP_LOGO=APPLIED enabled=1 animation=audi" &&
   assert_contains "$BOOT_UI" "mount -uw /mnt/app" &&
   assert_contains "$BOOT_UI" "mount -ur /mnt/app"; then
    ok
else
    bad "startup-logo selector did not swap the expected binary"
fi

begin_case "Audi Neon asset is centered full-plane 7-color ALTLOGO1"
python3 - "$PACKAGE/Toolbox/carplay_alt_screen/startup_logo/audi_neon.z" <<'PY'
import struct
import sys
import zlib

import numpy as np

data = open(sys.argv[1], "rb").read()
magic, width, height, fps, frames = struct.unpack_from("<8sIIII", data, 0)
assert magic == b"ALTLOGO1"
assert (width, height, fps, frames) == (1440, 455, 30, 162)
assert len(data) <= 3830130
offset = 24
colors = set()
for index in range(frames):
    size = struct.unpack_from("<I", data, offset)[0]
    offset += 4
    raw = zlib.decompress(data[offset:offset + size])
    offset += size
    assert len(raw) == width * height * 4
    if index in (0, frames // 2, frames - 1):
        pixels = np.frombuffer(raw, dtype=np.uint8).reshape(-1, 4)[:, :3][:, ::-1]
        colors.update(map(tuple, pixels[
            np.unique(pixels, axis=0, return_index=True)[1]]))
assert offset == len(data)
assert len(colors) <= 7
print(f"AUDI_NEON=PASS bytes={len(data)} frames={frames} colors={len(colors)}")
PY
if [ "$?" -eq 0 ] &&
   grep -Eq '^[[:space:]]*animation[[:space:]]*=[[:space:]]*audi' "$PACKAGE/config.ini" &&
   grep -Eq '^[[:space:]]*enabled[[:space:]]*=[[:space:]]*true' "$PACKAGE/config.ini"; then
    ok
else
    bad "Audi Neon asset or default configuration is invalid"
fi

begin_case "Startup voice defaults off and attested audio stays untouched"
voice_dir="$PACKAGE/Toolbox/carplay_alt_screen/startup_voice"
voice_ok=1
for voice in off sq5 custom; do
    [ "$(wc -c < "$voice_dir/$voice.audio" | awk '{print $1+0}')" = 220726 ] ||
        voice_ok=0
done
python3 - "$PACKAGE" <<'PY' || voice_ok=0
import struct, sys, hashlib
from pathlib import Path
root = Path(sys.argv[1])
for rel in [
 'Toolbox/carplay_alt_screen/mirror_display/release/carplay-alt111-mirror-display',
 'Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-audi-neon',
 'Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-tech',
 'Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-no-logo',
]:
    b = (root / rel).read_bytes()
    h = struct.unpack_from('<16sHHIIIIIHHHHHH', b)
    secs = [struct.unpack_from('<IIIIIIIIII', b, h[6] + i * h[11])
            for i in range(h[12])]
    st = secs[h[13]]
    names = b[st[4]:st[4] + st[5]]
    audio = None
    for s in secs:
        end = names.find(b'\0', s[0])
        if names[s[0]:end] == b'.altaudio':
            audio = b[s[4]:s[4] + s[5]]
    # Locally rebuilt binaries carry no .altaudio section; when present the clip
    # must still be the attested one.
    if audio is None:
        continue
    assert audio[:4] == b'RIFF'
    assert hashlib.sha256(audio).hexdigest() == 'a31f232c81fe78e268e9a71a032792dc42a4a44c02c4d39610c04418626c3130'
PY
if [ "$voice_ok" = 1 ] &&
   grep -Eq '^[[:space:]]*mode[[:space:]]*=[[:space:]]*off' "$PACKAGE/config.ini" &&
   assert_contains "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/start_vehicle.sh" \
       "STARTUP_VOICE_MODE=off" &&
   assert_contains "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/start_vehicle.sh" \
       "REQUESTED_STARTUP_VOICE_MODE" &&
   assert_contains "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/start_vehicle.sh" \
       'rm -f "$STARTUP_VOICE_MARK" "$STARTUP_VOICE_TRIGGER"'; then
    ok
else
    bad "startup voice default or attested audio preservation is invalid"
fi

begin_case "Packaged second-screen binaries keep the startup voice gate off"
voice_trigger_ok=1
for binary in \
    "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/carplay-alt111-mirror-display" \
    "$PACKAGE/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-audi-neon" \
    "$PACKAGE/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-tech" \
    "$PACKAGE/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-no-logo"; do
    grep -qa "/usr/lib/ldqnx.so.2" "$binary" || voice_trigger_ok=0
    grep -qa "PHASE=STARTUP_LOGO_BEGIN asset=EMBEDDED" "$binary" || voice_trigger_ok=0
done
if [ "$voice_trigger_ok" = 1 ] &&
   assert_not_contains "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/start_vehicle.sh" \
       ': > "$STARTUP_VOICE_MARK"' &&
   assert_not_contains "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/start_vehicle.sh" \
       'ALT111_DISCLAIMER_MARK_PATH'; then
    ok
else
    bad "startup voice gate was modified or mark trigger is missing"
fi

begin_case "Startup voice menu never mutates the attested audio section"
voice_root="$case_dir/voice-root"
voice_target="$voice_root/mnt/app/root/carplay-altscreen/bin/mirror/carplay-alt111-mirror-display"
voice_cfg="$voice_root/mnt/app/root/carplay-altscreen/config.ini"
mkdir -p "$(dirname "$voice_target")" "$(dirname "$voice_cfg")"
cp "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/carplay-alt111-mirror-display" \
    "$voice_target"
printf '[startup_voice]\nmode = custom\n' > "$voice_cfg"
voice_custom_before=$(shasum -a 256 "$voice_target" | awk '{print $1}')
V6_VOLUME="$PACKAGE" CARPLAY_STARTUP_VOICE_PREFIX="$voice_root" \
    /bin/sh "$PACKAGE/Toolbox/scripts/carplay_startup_voice_ui.sh" \
    > "$case_dir/voice-custom.txt" 2>&1
voice_custom_rc=$?
voice_custom_after=$(shasum -a 256 "$voice_target" | awk '{print $1}')
printf '[startup_voice]\nmode = off\n' > "$voice_cfg"
V6_VOLUME="$PACKAGE" CARPLAY_STARTUP_VOICE_PREFIX="$voice_root" \
    /bin/sh "$PACKAGE/Toolbox/scripts/carplay_startup_voice_ui.sh" \
    > "$case_dir/voice-off.txt" 2>&1
voice_off_rc=$?
voice_off_after=$(shasum -a 256 "$voice_target" | awk '{print $1}')
if [ "$voice_custom_rc" -eq 3 ] &&
   [ "$voice_off_rc" -eq 0 ] &&
   [ "$voice_custom_before" = "$voice_custom_after" ] &&
   [ "$voice_custom_after" = "$voice_off_after" ] &&
   assert_contains "$case_dir/voice-custom.txt" "STARTUP_VOICE=PRESERVED" &&
   assert_contains "$case_dir/voice-off.txt" "binary_changed=NO"; then
    ok
else
    bad "startup voice changed the attested binary"
fi

begin_case "Mode snapshots verify persistent mounts before writing"
mode_manager="$PACKAGE/Toolbox/scripts/carplay_mode.sh"
if assert_contains "$mode_manager" "APP_MOUNT_RW=FAIL path=/mnt/app" &&
   assert_contains "$mode_manager" "SYSTEM_MOUNT_RW=FAIL path=/mnt/system" &&
   assert_contains "$mode_manager" "CARPLAY_MODE_FORCE_FULL" &&
   assert_contains "$mode_manager" ".carplay-v6-write-test" &&
   assert_contains "$mode_manager" "mount -ur /mnt/app" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" \
       "v6_run apply_default env CARPLAY_MODE_FORCE_FULL=1" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" \
       "v6_run recover_alt_mode env CARPLAY_MODE_FORCE_FULL=1" &&
   assert_contains "$mode_manager" "mount -uw /mnt/app"; then
    ok
else
    bad "mode snapshot mount verification is incomplete"
fi

begin_case "Seamless mode switch starts renderers without replacing the JAR"
hot_root="$case_dir/hot"
hot_tmp="$hot_root/tmp"
hot_alt="$hot_root/mnt/app/root/carplay-altscreen"
hot_mirror="$hot_root/mnt/app/root/mmi-mirror"
hot_store="$hot_root/mnt/app/root/carplay-mode"
mkdir -p "$hot_tmp" "$hot_alt/bin/mirror" "$hot_mirror/scripts" "$hot_store"
printf 'alt\n' > "$hot_store/selected"
printf 'not-a-real-live-jar\n' > "$hot_root/mnt/app/live.jar"
live_jar_before=$(cksum < "$hot_root/mnt/app/live.jar")

cat > "$hot_alt/bin/mirror/stream_supervisor.sh" <<'MOCK'
#!/bin/sh
printf 'ALT_START\n'
: > "$CARPLAY_HOT_MODE_TMP/mmi-altscreen-active"
: > "$CARPLAY_HOT_MODE_TMP/mmi-altscreen-basevideo.ready"
trap 'rm -f "$CARPLAY_HOT_MODE_TMP/mmi-altscreen-active" "$CARPLAY_HOT_MODE_TMP/mmi-altscreen-basevideo.ready"' 0 1 2 15
while :; do sleep 1; done
MOCK
cat > "$hot_alt/bin/mirror/stop_vehicle.sh" <<'MOCK'
#!/bin/sh
rm -f "$CARPLAY_HOT_MODE_TMP/mmi-altscreen-active" "$CARPLAY_HOT_MODE_TMP/mmi-altscreen-basevideo.ready"
MOCK
cat > "$hot_mirror/scripts/start_mmi_mirror.sh" <<'MOCK'
#!/bin/sh
printf 'MIRROR_START\n'
: > "$CARPLAY_HOT_MODE_TMP/mmi-mirror-active"
: > "$CARPLAY_HOT_MODE_TMP/mmi-mirror-basevideo.ready"
trap 'rm -f "$CARPLAY_HOT_MODE_TMP/mmi-mirror-active" "$CARPLAY_HOT_MODE_TMP/mmi-mirror-basevideo.ready"' 0 1 2 15
while :; do sleep 1; done
MOCK
chmod +x "$hot_alt/bin/mirror/stream_supervisor.sh" \
    "$hot_alt/bin/mirror/stop_vehicle.sh" \
    "$hot_mirror/scripts/start_mmi_mirror.sh"

run_hot_switch() (
    CARPLAY_HOT_MODE_TESTING=1 \
    CARPLAY_HOT_MODE_ROOT="$hot_root" \
    CARPLAY_HOT_MODE_TMP="$hot_tmp" \
    CARPLAY_HOT_MODE_RUNTIME_DIR="$hot_tmp/runtime" \
    CARPLAY_HOT_MODE_STORE="$hot_store" \
        /bin/sh "$PACKAGE/Toolbox/scripts/carplay_hot_mode.sh" switch "$1"
)

run_hot_switch mirror > "$case_dir/hot-mirror.txt" 2>&1
mirror_rc=$?
mirror_alias=$([ -f "$hot_tmp/mmi-altscreen-active" ] &&
               [ -f "$hot_tmp/mmi-altscreen-basevideo.ready" ] && echo YES || echo NO)
run_hot_switch alt > "$case_dir/hot-alt.txt" 2>&1
alt_rc=$?
live_jar_after=$(cksum < "$hot_root/mnt/app/live.jar")
alt_pid=$(cat "$hot_tmp/carplay-hot-alt.pid" 2>/dev/null || true)
case "$alt_pid" in ''|*[!0-9]*) ;; *) kill -TERM "$alt_pid" 2>/dev/null || true ;; esac

if [ "$mirror_rc" -eq 0 ] && [ "$alt_rc" -eq 0 ] &&
   [ "$mirror_alias" = YES ] &&
   [ "$(cat "$hot_store/selected")" = alt ] &&
   [ "$live_jar_before" = "$live_jar_after" ] &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_mode.sh" "HOT_MODE_ENABLED" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" "cpv6_enable_hot_mode" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" "V6 INSTALL SUCCESS" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" "V6_INSTALL_OK=YES version=6.2" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" "build=\$CPV6_BUILD_ID" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" "6.2-stable" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" "V6_INSTALL_OK=PENDING" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" "cpv6_mark_success" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" "FINALIZE_SIGNAL_POLICY=IGNORE_CANCEL_AND_TIMEOUT" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_restore_engine.sh" "recovery_signal_policy IGNORE" &&
   assert_contains "$PACKAGE/Toolbox/scripts/autostart_mmi_mirror_on.sh" "already enabled and verified; nothing changed" &&
   assert_contains "$PACKAGE/Toolbox/scripts/autostart_mmi_mirror_on.sh" 'cmp -s "${BOOT_BLOCK}" "${CURRENT_BLOCK}"' &&
   assert_not_contains "$PACKAGE/Toolbox/scripts/autostart_mmi_mirror_on.sh" "util_info.sh" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" "PROGRESS=COPYING_DIRECT_DISPLAY" &&
   assert_not_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" \
       '>> "$CPV6_STATE/V6-INSTALL-STATE.txt"' &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_hot_mode.sh" "mount_mode_store_rw" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_hot_mode.sh" "mount -uw /mnt/app" &&
   assert_contains "$PACKAGE/Toolbox/scripts/carplay_hot_mode.sh" ".carplay-hot-write-test" &&
   assert_contains "$case_dir/hot-mirror.txt" "HOT_SWITCH=PASS" &&
   assert_contains "$case_dir/hot-mirror.txt" "jar_replaced=NO" &&
   assert_contains "$case_dir/hot-alt.txt" "HOT_SWITCH=PASS"; then
    ok
else
    bad "seamless renderer switch or JAR-preservation check failed"
fi

begin_case "Startup-logo variants share one binary outside the embedded clip"
python3 - "$PACKAGE" <<'PY'
import struct, sys
from pathlib import Path
root = Path(sys.argv[1])

def clip_range(data):
    h = struct.unpack_from("<16sHHIIIIIHHHHHH", data)
    secs = [struct.unpack_from("<IIIIIIIIII", data, h[6] + i * h[11])
            for i in range(h[12])]
    syms = {}
    for s in secs:
        if s[1] != 2:
            continue
        strs = secs[s[6]]
        if strs[5] == 0:
            continue
        table = data[strs[4]:strs[4] + strs[5]]
        for off in range(s[4], s[4] + s[5], s[9]):
            name, value, size, info, other, idx = struct.unpack_from(
                "<IIIBBH", data, off)
            end = table.find(b"\0", name)
            syms[table[name:end].decode("ascii", "replace")] = (value, idx)
    start, si = syms["altscreen_logo_data"]
    end, _ = syms["altscreen_logo_end"]
    sec = secs[si]
    off = sec[4] + start - sec[3]
    return off, off + (end - start)

base = root / "Toolbox/carplay_alt_screen/mirror_display/release/carplay-alt111-mirror-display"
stock = base.read_bytes()
s0, e0 = clip_range(stock)
for rel in [
    "Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-audi-neon",
    "Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-tech",
    "Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-no-logo",
]:
    data = (root / rel).read_bytes()
    assert len(data) == len(stock)
    s, e = clip_range(data)
    assert (s, e) == (s0, e0)
    assert data[:s] == stock[:s]
    assert data[e:] == stock[e:]
print("OUTSIDE_CLIP_IDENTICAL")
PY
if [ "$?" -eq 0 ]; then ok; else bad "startup variant changed code or secure sections"; fi

begin_case "Second-screen binaries are one consistent ARM build"
magic_ok=1
base_bin="$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/carplay-alt111-mirror-display"
base_size=$(wc -c < "$base_bin" | tr -d ' ')
for binary in \
    "$base_bin" \
    "$PACKAGE/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-audi-neon" \
    "$PACKAGE/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-tech" \
    "$PACKAGE/Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-no-logo"; do
    [ "$(head -c 4 "$binary" | xxd -p)" = "7f454c46" ] || magic_ok=0
    grep -qa "/usr/lib/ldqnx.so.2" "$binary" || magic_ok=0
    grep -qa "PHASE=DISPLAYABLE3_FIRST_PRESENT" "$binary" || magic_ok=0
    [ "$(wc -c < "$binary" | tr -d ' ')" = "$base_size" ] || magic_ok=0
done
if [ "$magic_ok" = 1 ]; then
    ok
else
    bad "a packaged second-screen binary is not a matching ARM build"
fi

begin_case "MMI Mirror wheel events drive a local image zoom crop"
mirror_bin="$PACKAGE/Toolbox/apps/mmi-mirror/mmi-mirror-display"
mirror_runner="$PACKAGE/Toolbox/apps/mmi-mirror/scripts/start_mmi_mirror.sh"
zoom_watcher="$PACKAGE/Toolbox/apps/mmi-mirror/scripts/mmi_mirror_zoom_watch.sh"
zoom_ok=1
for offset in 0x4e18 0x4e5c 0x4e80 0x5bd4 0x5bdc 0x5be8 0x5bf4; do
    [ "$(xxd -p -s "$offset" -l 4 "$mirror_bin")" = "0000a0e1" ] || zoom_ok=0
done
assert_contains "$mirror_runner" "mmi_mirror_zoom_watch.sh" || zoom_ok=0
assert_contains "$mirror_runner" "scaled_value" || zoom_ok=0
assert_contains "$mirror_runner" "ZOOM_RESTART" || zoom_ok=0
assert_contains "$mirror_runner" "PENDING_ZOOM" || zoom_ok=0
assert_contains "$mirror_runner" "LOG_HARD_MAX_BYTES" || zoom_ok=0
assert_contains "$mirror_runner" "MMI_MIRROR_VERBOSE" || zoom_ok=0
assert_contains "$zoom_watcher" "steps=[0-9]" || zoom_ok=0
assert_contains "$zoom_watcher" "WHEEL_LIFECYCLE" || zoom_ok=0
assert_contains "$zoom_watcher" "MMI_MIRROR_ZOOM_CHUNK" || zoom_ok=0
if [ "$zoom_ok" = 1 ] && sh -n "$zoom_watcher"; then
    zoom_dir="$case_dir/zoom-watch"
    mkdir -p "$zoom_dir"
    : > "$zoom_dir/wheel.log"
    printf 'scale=1.000\n' > "$zoom_dir/state"
    MMI_MIRROR_ZOOM_MAP=steps \
    MMI_MIRROR_WHEEL_LOG="$zoom_dir/wheel.log" \
    MMI_MIRROR_ZOOM_STATE="$zoom_dir/state" \
    MMI_MIRROR_ZOOM_RESTART="$zoom_dir/restart" \
    MMI_MIRROR_ZOOM_STOP="$zoom_dir/stop" \
        /bin/sh "$zoom_watcher" > "$case_dir/zoom-watch.txt" 2>&1 &
    zoom_pid=$!
    sleep 2
    printf '%s\n' \
        'WHEEL_ZOOM_INPUT magnification=15 delta=-1 action=ZOOM_IN' \
        'WHEEL_ZOOM_INPUT magnification=16 delta=1 action=ZOOM_OUT' \
        'WHEEL_ZOOM_INPUT magnification=17 delta=1 action=ZOOM_OUT' \
        >> "$zoom_dir/wheel.log"
    sleep 2
    [ "$(sed -n 's/^scale=//p' "$zoom_dir/state")" = "0.960" ] || zoom_ok=0
    printf '%s\n' \
        'WHEEL_ZOOM_INPUT magnification=14 delta=-3 action=ZOOM_IN steps=3' \
        >> "$zoom_dir/wheel.log"
    sleep 2
    [ "$(sed -n 's/^scale=//p' "$zoom_dir/state")" = "1.080" ] || zoom_ok=0
    printf '%s\n' \
        'WHEEL_ZOOM_INPUT magnification=30 delta=20 action=ZOOM_OUT steps=20' \
        >> "$zoom_dir/wheel.log"
    sleep 2
    [ "$(sed -n 's/^scale=//p' "$zoom_dir/state")" = "0.440" ] || zoom_ok=0
    printf '%s\n' \
        'WHEEL_ZOOM_INPUT magnification=40 delta=16 action=ZOOM_OUT steps=16' \
        >> "$zoom_dir/wheel.log"
    sleep 2
    [ "$(sed -n 's/^scale=//p' "$zoom_dir/state")" = "0.100" ] || zoom_ok=0
    printf '%s\n' \
        'WHEEL_LIFECYCLE carplay_session=0 action=OBSERVE_ONLY' \
        >> "$zoom_dir/wheel.log"
    sleep 2
    [ "$(sed -n 's/^scale=//p' "$zoom_dir/state")" = "0.650" ] || zoom_ok=0
    printf '%s\n' \
        'WHEEL_LIFECYCLE carplay_session=1 action=OBSERVE_ONLY' \
        'WHEEL_ZOOM_INPUT magnification=15 delta=-1 action=ZOOM_IN steps=1' \
        >> "$zoom_dir/wheel.log"
    sleep 2
    [ "$(sed -n 's/^scale=//p' "$zoom_dir/state")" = "0.690" ] || zoom_ok=0
    : > "$zoom_dir/stop"
    wait "$zoom_pid" 2>/dev/null || true
    if [ "$zoom_ok" = 1 ]; then
        ok
    else
        bad "MMI Mirror local zoom did not translate wheel events"
    fi
else
    bad "MMI Mirror local zoom hooks are missing"
fi

begin_case "MMI Mirror absolute zoom map follows the OEM magnification"
abs_ok=1
if sh -n "$zoom_watcher"; then
    abs_dir="$case_dir/zoom-absolute"
    mkdir -p "$abs_dir"
    : > "$abs_dir/wheel.log"
    printf 'scale=1.000\n' > "$abs_dir/state"
    MMI_MIRROR_ZOOM_MAP=absolute \
    MMI_MIRROR_WHEEL_LOG="$abs_dir/wheel.log" \
    MMI_MIRROR_ZOOM_STATE="$abs_dir/state" \
    MMI_MIRROR_ZOOM_RESTART="$abs_dir/restart" \
    MMI_MIRROR_ZOOM_STOP="$abs_dir/stop" \
        /bin/sh "$zoom_watcher" > "$case_dir/zoom-absolute.txt" 2>&1 &
    abs_pid=$!
    sleep 2
    printf '%s\n' \
        'WHEEL_ZOOM_INPUT magnification=500 delta=1 action=ZOOM_OUT' \
        >> "$abs_dir/wheel.log"
    sleep 2
    [ "$(sed -n 's/^scale=//p' "$abs_dir/state")" = "1.000" ] || abs_ok=0
    printf '%s\n' \
        'WHEEL_ZOOM_INPUT magnification=1500 delta=10 action=ZOOM_OUT' \
        >> "$abs_dir/wheel.log"
    sleep 2
    [ "$(sed -n 's/^scale=//p' "$abs_dir/state")" = "0.550" ] || abs_ok=0
    printf '%s\n' \
        'WHEEL_ZOOM_INPUT magnification=2500 delta=10 action=ZOOM_OUT' \
        >> "$abs_dir/wheel.log"
    sleep 2
    [ "$(sed -n 's/^scale=//p' "$abs_dir/state")" = "0.100" ] || abs_ok=0
    printf '%s\n' \
        'WHEEL_ZOOM_INPUT magnification=0 delta=-10 action=ZOOM_IN' \
        >> "$abs_dir/wheel.log"
    sleep 2
    [ "$(sed -n 's/^scale=//p' "$abs_dir/state")" = "1.500" ] || abs_ok=0
    : > "$abs_dir/stop"
    wait "$abs_pid" 2>/dev/null || true
    if [ "$abs_ok" = 1 ]; then
        ok
    else
        bad "absolute zoom map did not follow the OEM magnification axis"
    fi
else
    bad "absolute zoom watcher syntax check failed"
fi

begin_case "Live zoom hook is a QNX ARM glViewport interposer"
live_hook="$PACKAGE/Toolbox/apps/mmi-mirror/scripts/libmmi_live_zoom.so"
live_hook_ok=1
[ -s "$live_hook" ] || live_hook_ok=0
file "$live_hook" 2>/dev/null | grep -q "ARM, EABI5" || live_hook_ok=0
[ "$(xxd -p -s 0x24 -l 4 "$live_hook" 2>/dev/null)" = "02000005" ] || live_hook_ok=0
objdump -T "$live_hook" 2>/dev/null | grep -q "glViewport" || live_hook_ok=0
strings -a "$live_hook" | grep -q "/tmp/mmi-mirror-zoom.state" || live_hook_ok=0
assert_contains "$mirror_runner" "LD_PRELOAD" || live_hook_ok=0
assert_contains "$mirror_runner" "libmmi_live_zoom.so" || live_hook_ok=0
assert_contains "$PACKAGE/Toolbox/scripts/install_mmi_mirror.sh" "libmmi_live_zoom.so" || live_hook_ok=0
if [ "$live_hook_ok" = 1 ]; then
    ok
else
    bad "live zoom hook is missing, not QNX ARM EABI5, or not wired into the launcher"
fi

begin_case "Mirror launcher keeps the renderer alive for live wheel zoom"
zoom_runtime="$case_dir/mirror-runtime"
zoom_tmp="$case_dir/mirror-tmp"
mkdir -p "$zoom_runtime/scripts" "$zoom_tmp"
cp "$PACKAGE/Toolbox/apps/mmi-mirror/scripts/start_mmi_mirror.sh" "$zoom_runtime/scripts/"
cp "$PACKAGE/Toolbox/apps/mmi-mirror/scripts/mmi_mirror_zoom_watch.sh" "$zoom_runtime/scripts/"
cp "$PACKAGE/Toolbox/apps/mmi-mirror/scripts/bounded_log.sh" "$zoom_runtime/scripts/"
cp "$PACKAGE/Toolbox/apps/mmi-mirror/scripts/libmmi_live_zoom.so" "$zoom_runtime/scripts/"
printf '%s\n' \
    'MMI_CLASSIC_FULL_SCALE=0.940' \
    'MMI_CLASSIC_SMALL_SCALE=0.940' \
    'MMI_SPORT_FULL_SCALE=0.940' \
    'MMI_SPORT_SMALL_SCALE=0.940' \
    'MMI_MIRROR_ZOOM_MAP=steps' > "$zoom_runtime/config.local"
fake_bin="$case_dir/fake-mirror-display"
printf '%s\n' \
    '#!/bin/sh' \
    'echo "$$ $*" >> "$MIRROR_ARGS_LOG"' \
    "trap 'exit 0' TERM INT" \
    'while :; do sleep 1; done' > "$fake_bin"
chmod 755 "$fake_bin"
: > "$zoom_tmp/wheel.log"
printf 'scale=1.000\n' > "$zoom_tmp/state"
MIRROR_ARGS_LOG="$zoom_tmp/args.log" \
MMI_MIRROR_BIN="$fake_bin" \
MMI_MIRROR_LIVE_ZOOM=1 \
MMI_MIRROR_LIVE_ZOOM_PRELOAD=0 \
MMI_MIRROR_LOG="$zoom_tmp/display.log" \
MMI_MIRROR_ZOOM_STATE="$zoom_tmp/state" \
MMI_MIRROR_ZOOM_RESTART="$zoom_tmp/restart" \
MMI_MIRROR_ZOOM_STOP="$zoom_tmp/stop" \
MMI_MIRROR_ZOOM_LOG="$zoom_tmp/zoom.log" \
MMI_MIRROR_WHEEL_LOG="$zoom_tmp/wheel.log" \
    /bin/sh "$zoom_runtime/scripts/start_mmi_mirror.sh" > "$zoom_tmp/launcher.txt" 2>&1 &
mirror_launcher_pid=$!
echo "$mirror_launcher_pid" > "$case_dir/mirror-launcher.pid"
zoom_launcher_ok=1
attempt=0
while [ "$attempt" -lt 40 ] && [ ! -s "$zoom_tmp/args.log" ]; do
    sleep 0.1
    attempt=$((attempt + 1))
done
[ -s "$zoom_tmp/args.log" ] || zoom_launcher_ok=0
printf '%s\n' \
    'WHEEL_ZOOM_INPUT magnification=15 delta=-1 action=ZOOM_IN' \
    'WHEEL_ZOOM_INPUT magnification=14 delta=-1 action=ZOOM_IN' \
    'WHEEL_ZOOM_INPUT magnification=13 delta=-1 action=ZOOM_IN' \
    'WHEEL_ZOOM_INPUT magnification=12 delta=-1 action=ZOOM_IN' \
    'WHEEL_ZOOM_INPUT magnification=11 delta=-1 action=ZOOM_IN' \
    'WHEEL_ZOOM_INPUT magnification=10 delta=-1 action=ZOOM_IN' \
    >> "$zoom_tmp/wheel.log"
attempt=0
while [ "$attempt" -lt 120 ]; do
    zoom_scale=$(sed -n 's/^scale=//p' "$zoom_tmp/state" 2>/dev/null | tail -n 1)
    zoom_starts=$(wc -l < "$zoom_tmp/args.log" 2>/dev/null | awk '{print $1+0}')
    [ "$zoom_scale" = "0.890" ] && break
    sleep 0.1
    attempt=$((attempt + 1))
done
zoom_scale=$(sed -n 's/^scale=//p' "$zoom_tmp/state" 2>/dev/null | tail -n 1)
zoom_starts=$(wc -l < "$zoom_tmp/args.log" 2>/dev/null | awk '{print $1+0}')
[ "$zoom_scale" = "0.890" ] || zoom_launcher_ok=0
[ "${zoom_starts:-0}" -eq 1 ] || zoom_launcher_ok=0
grep -F -- '--classic-full-scale 0.940' "$zoom_tmp/args.log" >/dev/null 2>&1 ||
    zoom_launcher_ok=0
grep -F -- 'zoom_apply=live_glviewport_hook' "$zoom_tmp/display.log" >/dev/null 2>&1 ||
    zoom_launcher_ok=0
grep -F -- '--verbose' "$zoom_tmp/args.log" >/dev/null 2>&1 && zoom_launcher_ok=0
kill -TERM "$mirror_launcher_pid" 2>/dev/null || true
wait "$mirror_launcher_pid" 2>/dev/null || true
rm -f "$case_dir/mirror-launcher.pid"
attempt=0
state_gone=0
while [ "$attempt" -lt 30 ]; do
    [ ! -f "$zoom_tmp/state" ] && { state_gone=1; break; }
    sleep 0.1
    attempt=$((attempt + 1))
done
[ "$state_gone" = 1 ] || zoom_launcher_ok=0
attempt=0
alive=1
while [ "$attempt" -lt 30 ]; do
    alive=0
    while read -r old_pid _; do
        case "$old_pid" in
            ''|*[!0-9]*) continue ;;
        esac
        kill -0 "$old_pid" 2>/dev/null && alive=1
    done < "$zoom_tmp/args.log"
    [ "$alive" -eq 0 ] && break
    sleep 0.1
    attempt=$((attempt + 1))
done
[ "${alive:-1}" -eq 0 ] || zoom_launcher_ok=0
if pgrep -f "$zoom_runtime/scripts/mmi_mirror_zoom_watch.sh" >/dev/null 2>&1; then
    zoom_launcher_ok=0
fi
if [ "$zoom_launcher_ok" = 1 ]; then
    ok
else
    bad "Mirror launcher live zoom/cleanup simulation failed"
fi

begin_case "Wheel zoom bridge emits OEM steps"
bridge_jar="$PACKAGE/Toolbox/apps/mmi-mirror/carplay_hook-unified.jar"
bridge_test="$PACKAGE/Toolbox/carplay_alt_screen/hmi/wheel-zoom/test"
bridge_classes="$case_dir/bridge-classes"
mkdir -p "$bridge_classes"
bridge_ok=0
if command -v javac >/dev/null 2>&1 && command -v java >/dev/null 2>&1 &&
   javac -encoding UTF-8 -source 8 -target 8 -cp "$bridge_jar" -d "$bridge_classes" \
       "$bridge_test/stubs/com/luka/carplay/cluster/ClusterStateController.java" \
       "$bridge_test/MirrorWheelZoomBridgeTest.java" > "$case_dir/bridge-build.txt" 2>&1 &&
   java -cp "$bridge_classes:$bridge_jar" MirrorWheelZoomBridgeTest > "$case_dir/bridge-run.txt" 2>&1 &&
   grep -q 'MIRROR_WHEEL_ZOOM_SMOKE=PASS' "$case_dir/bridge-run.txt"; then
    bridge_ok=1
fi
if [ "$bridge_ok" = 1 ]; then
    ok
else
    bad "wheel zoom bridge smoke test failed"
fi

begin_case "Mirror launcher bounds an oversized renderer log"
cap_runtime="$case_dir/mirror-cap-runtime"
cap_tmp="$case_dir/mirror-cap-tmp"
mkdir -p "$cap_runtime/scripts" "$cap_tmp"
cp "$PACKAGE/Toolbox/apps/mmi-mirror/scripts/start_mmi_mirror.sh" "$cap_runtime/scripts/"
cp "$PACKAGE/Toolbox/apps/mmi-mirror/scripts/mmi_mirror_zoom_watch.sh" "$cap_runtime/scripts/"
cp "$PACKAGE/Toolbox/apps/mmi-mirror/scripts/bounded_log.sh" "$cap_runtime/scripts/"
printf '%s\n' \
    'MMI_CLASSIC_FULL_SCALE=0.940' \
    'MMI_CLASSIC_SMALL_SCALE=0.940' \
    'MMI_SPORT_FULL_SCALE=0.940' \
    'MMI_SPORT_SMALL_SCALE=0.940' > "$cap_runtime/config.local"
cap_bin="$case_dir/fake-cap-display"
printf '%s\n' \
    '#!/bin/sh' \
    'echo "$$ $*" >> "$CAP_ARGS_LOG"' \
    "trap 'exit 0' TERM INT" \
    'while :; do' \
    '  yes X | head -c 20000' \
    '  sleep 1' \
    'done' > "$cap_bin"
chmod 755 "$cap_bin"
: > "$cap_tmp/wheel.log"
printf 'scale=1.000\n' > "$cap_tmp/state"
CAP_ARGS_LOG="$cap_tmp/args.log" \
MMI_MIRROR_BIN="$cap_bin" \
MMI_MIRROR_LOG="$cap_tmp/display.log" \
MMI_MIRROR_LOG_HARD_MAX_BYTES=16384 \
MMI_MIRROR_ZOOM_STATE="$cap_tmp/state" \
MMI_MIRROR_ZOOM_RESTART="$cap_tmp/restart" \
MMI_MIRROR_ZOOM_STOP="$cap_tmp/stop" \
MMI_MIRROR_ZOOM_LOG="$cap_tmp/zoom.log" \
MMI_MIRROR_WHEEL_LOG="$cap_tmp/wheel.log" \
    /bin/sh "$cap_runtime/scripts/start_mmi_mirror.sh" > "$cap_tmp/launcher.txt" 2>&1 &
cap_pid=$!
echo "$cap_pid" > "$case_dir/mirror-launcher.pid"
cap_ok=1
attempt=0
while [ "$attempt" -lt 120 ]; do
    if [ -f "$cap_tmp/args.log" ]; then
        cap_starts=$(wc -l < "$cap_tmp/args.log" 2>/dev/null | awk '{print $1+0}')
        [ "${cap_starts:-0}" -ge 2 ] && [ -f "$cap_tmp/display.log.1" ] && break
    fi
    sleep 0.1
    attempt=$((attempt + 1))
done
cap_starts=$(wc -l < "$cap_tmp/args.log" 2>/dev/null | awk '{print $1+0}')
[ "${cap_starts:-0}" -ge 2 ] || cap_ok=0
[ -f "$cap_tmp/display.log.1" ] || cap_ok=0
kill -TERM "$cap_pid" 2>/dev/null || true
wait "$cap_pid" 2>/dev/null || true
rm -f "$case_dir/mirror-launcher.pid"
attempt=0
cap_alive=1
while [ "$attempt" -lt 30 ]; do
    cap_alive=0
    if [ -f "$cap_tmp/args.log" ]; then
        while read -r old_pid _; do
            case "$old_pid" in
                ''|*[!0-9]*) continue ;;
            esac
            kill -0 "$old_pid" 2>/dev/null && cap_alive=1
        done < "$cap_tmp/args.log"
    fi
    [ "$cap_alive" -eq 0 ] && break
    sleep 0.1
    attempt=$((attempt + 1))
done
[ "${cap_alive:-1}" -eq 0 ] || cap_ok=0
if [ "$cap_ok" = 1 ]; then
    ok
else
    bad "mirror launcher did not bound an oversized log"
fi

begin_case "custom_pack=auto selects pack; off falls back to builtin"
config_runtime="$case_dir/config-runtime"
mkdir -p "$config_runtime/RGI" "$config_runtime/state" "$case_dir/config-tmp"
cp -R "$PACKAGE/RGI/glass-motion" "$config_runtime/RGI/"
printf '%s\n' \
    '[rgi]' 'custom_pack = auto' 'enable = false' 'black_frame = 1' 'opacity = 1.0' \
    > "$config_runtime/config.ini"
ALT111_RUNTIME_DIR="$config_runtime" \
ALT111_MIRROR_TMP_ROOT="$case_dir/config-tmp" \
    /bin/sh "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/altscreen_config.sh" resolve \
    > "$case_dir/rgi-auto.txt" 2>&1
auto_rc=$?
printf '%s\n' \
    '[rgi]' 'custom_pack = off' 'enable = true' 'black_frame = 1' 'opacity = 1.0' \
    > "$config_runtime/config.ini"
ALT111_RUNTIME_DIR="$config_runtime" \
ALT111_MIRROR_TMP_ROOT="$case_dir/config-tmp" \
    /bin/sh "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/altscreen_config.sh" resolve \
    > "$case_dir/rgi-off.txt" 2>&1
off_rc=$?
if [ "$auto_rc" -eq 0 ] && [ "$off_rc" -eq 0 ] &&
   assert_contains "$case_dir/rgi-auto.txt" "mode=pack_glass" &&
   assert_contains "$case_dir/rgi-auto.txt" "custom_pack=1" &&
   assert_contains "$case_dir/rgi-off.txt" "mode=builtin" &&
   assert_contains "$case_dir/rgi-off.txt" "custom_pack=0"; then
    ok
else
    bad "custom pack override did not select the expected RGI mode"
fi

begin_case "Manifest helper edits day/night, layout and link in both copies"
rgi_sd="$case_dir/rgi-sd"
rgi_car="$case_dir/rgi-car"
rgi_tmp="$case_dir/rgi-tmp"
mkdir -p "$rgi_sd/Toolbox" "$rgi_sd/RGI" "$rgi_car/RGI" "$rgi_tmp"
cp -R "$PACKAGE/RGI/glass-motion" "$rgi_sd/RGI/"
cp -R "$PACKAGE/RGI/glass-motion" "$rgi_car/RGI/"
rgi_run() {
    V6_VOLUME="$rgi_sd" \
    CARPLAY_RGI_PREFIX="$rgi_car" \
    ALT111_MIRROR_TMP_ROOT="$rgi_tmp" \
        /bin/sh "$RGI_MENU" "$@"
}
rgi_run set-alpha day 50 > "$case_dir/rgi-helper.txt" 2>&1
rgi_run set-alpha night 50 >> "$case_dir/rgi-helper.txt" 2>&1
rgi_run set-layout classic_big right >> "$case_dir/rgi-helper.txt" 2>&1
rgi_run set-link on >> "$case_dir/rgi-helper.txt" 2>&1
rgi_run index > "$case_dir/rgi-index.txt" 2>&1
if assert_contains "$case_dir/rgi-helper.txt" "transparency=50" &&
   assert_contains "$case_dir/rgi-index.txt" "day=50" &&
   assert_contains "$case_dir/rgi-index.txt" "classic_big=3" &&
   assert_contains "$case_dir/rgi-index.txt" "sport_big=3" &&
   assert_contains "$case_dir/rgi-index.txt" "link=1" &&
   grep -F 'classic_big = 1152, 21' "$rgi_car/RGI/glass-motion/manifest.ini" >/dev/null 2>&1 &&
   grep -F 'classic_big = 1152, 21' "$rgi_sd/RGI/glass-motion/manifest.ini" >/dev/null 2>&1; then
    ok
else
    bad "manifest helper did not update the expected values"
fi

begin_case "Installer force flag bypasses a stale hot-switch NOOP"
force_sandbox=$(mktemp -d /tmp/carplay-v65-force.XXXXXX)
force_root="$force_sandbox/root"
force_vol="$force_sandbox/volume"
force_store="$force_root/mnt/app/root/carplay-mode"
force_hot_marker="$force_sandbox/hot-called"
mkdir -p "$force_store" "$force_vol/Toolbox/scripts"
: > "$force_store/HOT_MODE_ENABLED"
cat > "$force_vol/Toolbox/scripts/carplay_hot_mode.sh" <<MOCK
#!/bin/sh
echo called > "$force_hot_marker"
exit 0
MOCK
CARPLAY_MODE_TESTING=1 CARPLAY_MODE_ROOT="$force_root" \
CARPLAY_MODE_VOLUME="$force_vol" \
    /bin/sh "$PACKAGE/Toolbox/scripts/carplay_mode.sh" apply alt \
    > "$force_sandbox/normal.txt" 2>&1
force_normal_rc=$?
force_normal_hot=$([ -f "$force_hot_marker" ] && echo YES || echo NO)
rm -f "$force_hot_marker"
CARPLAY_MODE_TESTING=1 CARPLAY_MODE_ROOT="$force_root" \
CARPLAY_MODE_VOLUME="$force_vol" CARPLAY_MODE_FORCE_FULL=1 \
    /bin/sh "$PACKAGE/Toolbox/scripts/carplay_mode.sh" apply alt \
    > "$force_sandbox/full.txt" 2>&1
force_full_rc=$?
force_full_hot=$([ -f "$force_hot_marker" ] && echo YES || echo NO)
if [ "$force_normal_rc" -eq 0 ] && [ "$force_normal_hot" = YES ] &&
   [ "$force_full_rc" -ne 0 ] && [ "$force_full_hot" = NO ] &&
   assert_contains "$force_sandbox/full.txt" \
       "mode snapshot is missing or damaged: alt"; then
    ok
else
    bad "force-full mode did not bypass the hot-switch path"
fi
rm -rf "$force_sandbox"

begin_case "Mirror mode is refused before touching runtime"
prepare_apply_case
printf 'mirror\n' > "$mode_file"
run_apply_case 0 0
if [ "$apply_rc" -ne 0 ] &&
   assert_contains "$output" "RESULT: REFUSED" &&
   assert_not_contains "$output" "MOCK_STOP=SUCCESS" &&
   [ ! -f "$tmp/supervisor-started.marker" ]; then
    ok
else
    bad "expected REFUSED and no runtime restart"
fi

begin_case "Stop failure never launches a second runtime"
prepare_apply_case
run_apply_case 7 0
if [ "$apply_rc" -ne 0 ] &&
   assert_contains "$output" "RESULT: FAILED" &&
   assert_contains "$output" "Could not stop" &&
   [ ! -f "$tmp/supervisor-started.marker" ]; then
    ok
else
    bad "expected stop failure with no supervisor launch"
fi

begin_case "Supervisor failure reports FAILED and reboot guidance"
prepare_apply_case
run_apply_case 0 9
if [ "$apply_rc" -ne 0 ] &&
   assert_contains "$output" "MOCK_SUPERVISOR=FAILED" &&
   assert_contains "$output" "RESULT: FAILED" &&
   assert_contains "$output" "reboot_required=YES"; then
    ok
else
    bad "expected supervisor failure result"
fi

begin_case "Short-lived supervisor after publishing PID is rejected"
prepare_apply_case
run_apply_case 0 0 1
if [ "$apply_rc" -ne 0 ] &&
   assert_contains "$output" "RESULT: FAILED" &&
   assert_contains "$output" "reboot_required=YES"; then
    ok
else
    bad "expected short-lived supervisor rejection"
fi

begin_case "Incomplete resolved state fails before stopping display"
prepare_apply_case
skip_state="siri"
run_apply_case 0 0 0
if [ "$apply_rc" -ne 0 ] &&
   assert_contains "$output" "did not produce a complete runtime state" &&
   assert_contains "$output" "reboot_required=NO" &&
   assert_not_contains "$output" "MOCK_STOP=SUCCESS" &&
   [ ! -f "$tmp/supervisor-started.marker" ]; then
    ok
else
    bad "expected state completeness refusal before stop"
fi

begin_case "FPS-only change applies live without reconnect/restart"
prepare_apply_case
write_states "$next" 60 1440x455 200x75 on left off 1.0 1 off
run_apply_case 0 0
if [ "$apply_rc" -eq 0 ] &&
   assert_contains "$output" "FPS/display state : APPLIED" &&
   assert_contains "$output" "RGI state         : UNCHANGED" &&
   assert_contains "$output" "carplay_reconnect_required=NO" &&
   assert_contains "$output" "hmi_restart_required=NO" &&
   assert_contains "$output" "RESULT: SUCCESS"; then
    ok
else
    bad "expected FPS live apply only"
fi

begin_case "RGI-only change applies live without reconnect/restart"
prepare_apply_case
write_states "$next" 30 1440x455 200x75 on left on 0.6 0 off
run_apply_case 0 0
if [ "$apply_rc" -eq 0 ] &&
   assert_contains "$output" "FPS/display state : UNCHANGED" &&
   assert_contains "$output" "RGI state         : APPLIED" &&
   assert_contains "$output" "carplay_reconnect_required=NO" &&
   assert_contains "$output" "hmi_restart_required=NO"; then
    ok
else
    bad "expected RGI live apply only"
fi

begin_case "Named RGI setting reloads only the RGI overlay"
prepare_apply_case
write_states "$next" 30 1440x455 200x75 on left off 1.0 1 off
printf 'module=rgi\nversion=1\nsource=test\nmode=off\nresult=ok\neof=1\n' > "$state/rgi.conf"
printf 'module=rgi\nversion=1\nsource=test\nmode=builtin\nopacity=0.800\nresult=ok\neof=1\n' > "$next/rgi.conf"
cat > "$runtime/rgi_supervisor.sh" <<'MOCK'
#!/bin/sh
printf '%s\n' "$$" > "$CARPLAY_APPLY_PREFIX/tmp/altscreen_rgi_supervisor.pid"
trap 'rm -f "$CARPLAY_APPLY_PREFIX/tmp/altscreen_rgi_supervisor.pid"' 0 1 2 15
while :; do sleep 1; done
MOCK
chmod +x "$runtime/rgi_supervisor.sh"
: > "$output"
V6_VOLUME="$sd" V6_LOG_ROOT="$sd/logs" CARPLAY_APPLY_PREFIX="$prefix" \
TEST_STATE="$state" TEST_NEXT_DIR="$next" \
    /bin/sh "$APPLY" 6 > "$output" 2>&1
rgi_hot_rc=$?
rgi_pid=$(cat "$tmp/altscreen_rgi_supervisor.pid" 2>/dev/null || true)
case "$rgi_pid" in ''|*[!0-9]*) ;; *) kill -TERM "$rgi_pid" 2>/dev/null || true ;; esac
if [ "$rgi_hot_rc" -eq 0 ] &&
   assert_contains "$output" "Second screen runner restarted: NO" &&
   assert_contains "$output" "RGI renderer reloaded: YES" &&
   assert_contains "$output" "second_screen_restarted=NO" &&
   assert_not_contains "$output" "Stop current direct-display runtime" &&
   [ ! -f "$tmp/altscreen_mirror.stop.requested" ]; then
    ok
else
    bad "named RGI apply restarted the second screen or failed"
fi

begin_case "Named FPS setting avoids second-screen restart"
prepare_apply_case
write_states "$state" 30 1440x455 200x75 on left on 1.0 1 off
write_states "$next" 60 1440x455 200x75 on left on 1.0 1 off
: > "$output"
V6_VOLUME="$sd" V6_LOG_ROOT="$sd/logs" CARPLAY_APPLY_PREFIX="$prefix" \
TEST_STATE="$state" TEST_NEXT_DIR="$next" \
    /bin/sh "$APPLY" 4 > "$output" 2>&1
fps_named_rc=$?
if [ "$fps_named_rc" -eq 0 ] &&
   assert_contains "$output" "Second screen runner restarted: NO" &&
   assert_contains "$output" "carplay_reconnect_required=YES" &&
   assert_not_contains "$output" "Stop current direct-display runtime" &&
   assert_contains "$PACKAGE/Toolbox/carplay_alt_screen/hmi/config-ui/src/com/luka/carplay/connectivity/CarPlayConfigUi.java" "String.valueOf(index)"; then
    ok
else
    bad "named FPS apply restarted the second screen or omitted reconnect"
fi

begin_case "Named card setting never restarts the second screen"
prepare_apply_case
write_states "$state" 30 1440x455 200x75 on left on 1.0 1 off
write_states "$next" 30 1440x455 200x75 off right on 1.0 1 off
: > "$output"
V6_VOLUME="$sd" V6_LOG_ROOT="$sd/logs" CARPLAY_APPLY_PREFIX="$prefix" \
TEST_STATE="$state" TEST_NEXT_DIR="$next" \
    /bin/sh "$APPLY" 2 > "$output" 2>&1
card_named_rc=$?
if [ "$card_named_rc" -eq 0 ] &&
   assert_contains "$output" "Second screen runner restarted: NO" &&
   assert_contains "$output" "carplay_reconnect_required=YES" &&
   assert_not_contains "$output" "Stop current direct-display runtime"; then
    ok
else
    bad "named card apply restarted the second screen"
fi

begin_case "Card state syncs native same-session files"
card_root="$case_dir/card-runtime"
card_tmp="$case_dir/card-tmp"
mkdir -p "$card_root/state" "$card_tmp"
printf '%s\n' '[card]' 'enable = false' 'position = right' > "$card_root/config.ini"
ALT111_RUNTIME_DIR="$card_root" ALT111_MIRROR_TMP_ROOT="$card_tmp" \
    /bin/sh "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/altscreen_config.sh" resolve \
    > "$case_dir/card-resolve.txt" 2>&1
card_resolve_rc=$?
if [ "$card_resolve_rc" -eq 0 ] &&
   [ ! -e "$card_root/state/card.enabled" ] &&
   [ "$(cat "$card_root/state/cluster-card-layout.txt" 2>/dev/null)" = right ] &&
   assert_contains "$card_root/state/card.conf" "enable=off" &&
   assert_contains "$card_root/state/card.conf" "position=right"; then
    ok
else
    bad "native card state files were not synchronized for same-session apply"
fi

begin_case "Config UI write exits 0 for every section"
cfg_ui_dir="$case_dir/cfgui"
mkdir -p "$cfg_ui_dir/sd" "$cfg_ui_dir/car"
cp "$PACKAGE/config.ini" "$cfg_ui_dir/sd/config.ini"
cp "$PACKAGE/config.ini" "$cfg_ui_dir/car/config.ini"
cfg_ui_rc=0
for kv in "rgi opacity 0.500" "rgi black_frame 0" "screen fps 30" "card position left" "rgi pack glass-card" "touchpad touchpoint true" "touchpad speed 75"; do
    set -- $kv
    ALT111_COCKPIT_DIR="$cfg_ui_dir/car" ALT111_SD_ROOTS="$cfg_ui_dir/sd" \
    ALT111_MIRROR_TMP_ROOT="$cfg_ui_dir" \
        /bin/sh "$PACKAGE/Toolbox/scripts/altscreen_cfg_ui.sh" cycle "$1" "$2" "$3" \
        > "$cfg_ui_dir/out.txt" 2>&1 || cfg_ui_rc=1
done
if [ "$cfg_ui_rc" -eq 0 ] &&
   assert_contains "$cfg_ui_dir/car/config.ini" "opacity = 0.500"; then
    ok
else
    bad "a successful config write returned non-zero (menu skips the hot apply)"
fi

begin_case "RGI pack copy skips AppleDouble files and previews"
rgi_copy="$case_dir/rgi-copy"
mkdir -p "$rgi_copy/sd/a/preview" "$rgi_copy/sd/b" "$rgi_copy/car"
printf '[pack]\nformat = 2\n' > "$rgi_copy/sd/a/manifest.ini"
: > "$rgi_copy/sd/a/font.bin"
: > "$rgi_copy/sd/a/._manifest.ini"
: > "$rgi_copy/sd/a/preview/shot.png"
printf '[pack]\nformat = 2\n' > "$rgi_copy/sd/b/manifest.ini"
: > "$rgi_copy/sd/b/font.bin"
CPV6_RGI_COPY_TESTING=1 /bin/sh "$PACKAGE/Toolbox/scripts/carplay_rgi_pack_copy.sh" \
    "$rgi_copy/sd" "$rgi_copy/car" > "$rgi_copy/out.txt" 2>&1
rgi_copy_rc=$?
if [ "$rgi_copy_rc" -eq 0 ] &&
   assert_contains "$rgi_copy/out.txt" "RGI_PACK_COPY=2" &&
   [ -f "$rgi_copy/car/a/manifest.ini" ] &&
   [ -f "$rgi_copy/car/b/font.bin" ] &&
   [ ! -e "$rgi_copy/car/a/._manifest.ini" ] &&
   [ ! -d "$rgi_copy/car/a/preview" ]; then
    ok
else
    bad "pack copy failed or copied macOS metadata/preview folders"
fi

begin_case "Card menu changes ask for one CarPlay reconnect"
apply_src="$PACKAGE/Toolbox/scripts/carplay_apply_runtime.sh"
card_ok=1
assert_contains "$apply_src" 'case "$CHANGED_INDEX" in 1|2) card_changed=1' || card_ok=0
assert_contains "$apply_src" 'card_live=0' || card_ok=0
assert_contains "$apply_src" 'reconnect CarPlay once' || card_ok=0
if [ "$card_ok" = 1 ]; then ok; else bad "card changes no longer ask for a reconnect"; fi

begin_case "Installer refreshes green-menu scripts before installing"
assert_contains "$PACKAGE/Toolbox/scripts/carplay_v6_install.sh" \
    'repair_green_menu.sh' && ok || bad "installer no longer refreshes green-menu scripts"

begin_case "Green menu repair script restores scripts without the updater"
repair="$PACKAGE/Toolbox/scripts/repair_green_menu.sh"
rep_ok=1
[ -s "$repair" ] || rep_ok=0
sh -n "$repair" || rep_ok=0
assert_contains "$repair" "repair_green_menu.sh" || rep_ok=0
assert_contains "$repair" "REPAIR_GREEN_MENU files=" || rep_ok=0
if [ "$rep_ok" = 1 ]; then ok; else bad "green menu repair script is missing or broken"; fi

begin_case "Toolbox update survives a failed recursive copy"
tb="$PACKAGE/Toolbox/scripts/update_toolbox.sh"
tb_ok=1
assert_contains "$tb" "copy_scripts()" || tb_ok=0
assert_contains "$tb" "Continuing with the previously installed scripts" || tb_ok=0
assert_contains "$tb" '._*|.DS_Store|Icon*|.*' || tb_ok=0
assert_contains "$tb" 'mv -f "$tmp" "$d"' || tb_ok=0
grep -q '^[[:space:]]*cp -r' "$tb" && tb_ok=0
grep -q 'cp -r \$VOLUME/Toolbox/scripts/\*' "$tb" && tb_ok=0
sh -n "$tb" || tb_ok=0
tb_dir="$case_dir/toolbox-copy"
mkdir -p "$tb_dir/src/sbin" "$tb_dir/dst" "$tb_dir/bin"
printf 'x\n' > "$tb_dir/src/a.sh"
printf 'bc\n' > "$tb_dir/src/sbin/bc"
printf 'j\n' > "$tb_dir/src/._a.sh"
printf 'j\n' > "$tb_dir/src/.DS_Store"
printf 'j\n' > "$tb_dir/src/sbin/._bc"
printf '#!/bin/sh\ncase "$1" in -r) exit 1 ;; esac\nexec /bin/cp "$@"\n' > "$tb_dir/bin/cp"
chmod +x "$tb_dir/bin/cp"
{ sed -n '/^copy_file() {/,/^}/p' "$tb"
  sed -n '/^copy_scripts() {/,/^}/p' "$tb"; } > "$tb_dir/fn.sh"
if [ -s "$tb_dir/fn.sh" ]; then
    ( PATH="$tb_dir/bin:$PATH"
      . "$tb_dir/fn.sh"
      copy_scripts "$tb_dir/src" "$tb_dir/dst" || exit 1 ) || tb_ok=0
    [ -f "$tb_dir/dst/a.sh" ] || tb_ok=0
    [ -f "$tb_dir/dst/sbin/bc" ] || tb_ok=0
    [ -e "$tb_dir/dst/._a.sh" ] && tb_ok=0
    [ -e "$tb_dir/dst/.DS_Store" ] && tb_ok=0
else
    tb_ok=0
fi
if [ "$tb_ok" = 1 ]; then ok; else bad "toolbox update still aborts on a copy error"; fi

begin_case "RGI manifest edits land in the pack the renderer uses"
rgi_t="$case_dir/rgi-want"
mkdir -p "$rgi_t/vol/RGI/aaa-motion" "$rgi_t/vol/RGI/zzz-glass" "$rgi_t/car/state"
for pack in aaa-motion zzz-glass; do
    printf '[pack]\nformat = 2\nname = %s\n\n[panel]\ncolor = #112233FF\ncolor_night = #112233FF\n' \
        "$pack" > "$rgi_t/vol/RGI/$pack/manifest.ini"
done
printf 'zzz-glass\n' > "$rgi_t/car/state/rgi-pack.want"
rgi_ok=1
V6_VOLUME="$rgi_t/vol" CARPLAY_RGI_PREFIX="$rgi_t/car" \
    sh "$PACKAGE/Toolbox/scripts/carplay_rgi_manifest_ui.sh" set-alpha day 50 >/dev/null ||
    rgi_ok=0
grep -q 'color = #11223380' "$rgi_t/vol/RGI/zzz-glass/manifest.ini" || rgi_ok=0
grep -q 'color = #112233FF' "$rgi_t/vol/RGI/aaa-motion/manifest.ini" || rgi_ok=0
if [ "$rgi_ok" = 1 ]; then ok; else bad "RGI alpha was written to the wrong pack"; fi

begin_case "RGI free-position helper applies and clears offsets"
off_dir="$case_dir/rgi-offset"
mkdir -p "$off_dir"
off_state="$off_dir/rgi-offset.state"
off_helper="$PACKAGE/Toolbox/scripts/carplay_rgi_offset.sh"
off_ok=1
ALT111_RGI_OFFSET_STATE="$off_state" sh "$off_helper" nudge x 2 >/dev/null || off_ok=0
[ "$(sed -n 's/^dx=//p' "$off_state" 2>/dev/null)" = 10 ] || off_ok=0
ALT111_RGI_OFFSET_STATE="$off_state" sh "$off_helper" nudge y -3 >/dev/null || off_ok=0
[ "$(sed -n 's/^dy=//p' "$off_state" 2>/dev/null)" = -15 ] || off_ok=0
ALT111_RGI_OFFSET_STATE="$off_state" sh "$off_helper" set 40 60 >/dev/null || off_ok=0
[ "$(sed -n 's/^dx=//p' "$off_state" 2>/dev/null)" = 40 ] || off_ok=0
ALT111_RGI_OFFSET_STATE="$off_state" sh "$off_helper" reset >/dev/null || off_ok=0
[ ! -f "$off_state" ] || off_ok=0
grep -q "RGI_OFFSET_HELPER" \
    "$PACKAGE/Toolbox/carplay_alt_screen/hmi/config-ui/src/com/luka/carplay/connectivity/CarPlayConfigUi.java" ||
    off_ok=0
if [ "$off_ok" = 1 ]; then ok; else bad "RGI offset helper did not apply nudges"; fi

begin_case "Card-position change needs one CarPlay reconnect"
prepare_apply_case
write_states "$next" 30 1440x455 200x75 on right off 1.0 1 off
run_apply_case 0 0
if [ "$apply_rc" -eq 0 ] &&
   assert_contains "$output" "reconnect CarPlay once" &&
   assert_contains "$output" "carplay_reconnect_required=YES" &&
   assert_contains "$output" "hmi_restart_required=NO"; then
    ok
else
    bad "expected reconnect (iPhone applies maneuverLayout only at session start)"
fi

begin_case "Resolution and physical-size changes require reconnect"
prepare_apply_case
write_states "$next" 30 1920x607 292x110 on left off 1.0 1 off
run_apply_case 0 0
if [ "$apply_rc" -eq 0 ] &&
   assert_contains "$output" "carplay_reconnect_required=YES" &&
   assert_contains "$output" "hmi_restart_required=NO"; then
    ok
else
    bad "expected resolution/size reconnect"
fi

begin_case "Siri change is isolated to HMI restart"
prepare_apply_case
write_states "$next" 30 1440x455 200x75 on left off 1.0 1 on
run_apply_case 0 0
if [ "$apply_rc" -eq 0 ] &&
   assert_contains "$output" "Siri change: still requires an HMI restart" &&
   assert_contains "$output" "carplay_reconnect_required=NO" &&
   assert_contains "$output" "hmi_restart_required=YES"; then
    ok
else
    bad "expected Siri-only HMI restart"
fi

begin_case "Built HMI JAR contains apply, RGI and startup-logo controls"
hmi_jar="$PACKAGE/Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar"
hmi_info="$PACKAGE/Toolbox/carplay_alt_screen/hmi/BUILD_INFO.txt"
hmi_size=$(wc -c < "$hmi_jar" | awk '{print $1+0}')
hmi_cksum=$(cksum < "$hmi_jar" | awk '{print $1}')
hmi_sha=$(shasum -a 256 "$hmi_jar" | awk '{print $1}')
javap -classpath "$hmi_jar" -c -p \
    com.luka.carplay.connectivity.CarPlayConfigUi > "$case_dir/hmi-javap.txt" 2>&1
if [ "$(sed -n 's/^jar_size=//p' "$hmi_info")" = "$hmi_size" ] &&
   [ "$(sed -n 's/^jar_cksum=//p' "$hmi_info")" = "$hmi_cksum" ] &&
   [ "$(sed -n 's/^jar_sha256=//p' "$hmi_info")" = "$hmi_sha" ] &&
   assert_contains "$case_dir/hmi-javap.txt" "/carplay_apply_runtime.sh" &&
   assert_contains "$case_dir/hmi-javap.txt" "/carplay_rgi_manifest_ui.sh" &&
   assert_contains "$case_dir/hmi-javap.txt" "/carplay_startup_logo_ui.sh" &&
   assert_contains "$case_dir/hmi-javap.txt" "/carplay_startup_voice_ui.sh" &&
   assert_contains "$case_dir/hmi-javap.txt" "自定义 RGI 包" &&
   assert_contains "$case_dir/hmi-javap.txt" "第二屏开机动画" &&
   assert_contains "$case_dir/hmi-javap.txt" "第二屏开机语音" &&
   assert_contains "$case_dir/hmi-javap.txt" "触控点（触控板当鼠标）" &&
   assert_contains "$case_dir/hmi-javap.txt" "触控点速度" &&
   assert_contains "$case_dir/hmi-javap.txt" "RGI 卡片拖动（实验）" &&
   assert_contains "$case_dir/hmi-javap.txt" "Audi 四环"; then
    ok
else
    bad "built HMI class is missing auto-apply, RGI or startup-logo controls"
fi

begin_case "Native CarPlay menu places card controls directly below mode"
ui_source="$PACKAGE/Toolbox/carplay_alt_screen/hmi/config-ui/src/com/luka/carplay/connectivity/CarPlayConfigUi.java"
mode_line=$(grep -n 'addWithPosition(modeItem' "$ui_source" | head -1 | cut -d: -f1)
card_line=$(grep -n 'addWithPosition(cardItem' "$ui_source" | head -1 | cut -d: -f1)
card_pos_line=$(grep -n 'addWithPosition(cardPosItem' "$ui_source" | head -1 | cut -d: -f1)
if [ -n "$mode_line" ] && [ -n "$card_line" ] && [ -n "$card_pos_line" ] &&
   [ "$mode_line" -lt "$card_line" ] &&
   [ "$card_line" -lt "$card_pos_line" ]; then
    ok
else
    bad "native menu order is not mode -> card -> card position"
fi

begin_case "Native menu failures fall back without removing Phone"
menu_ui="$PACKAGE/Toolbox/carplay_alt_screen/hmi/config-ui/src/com/luka/carplay/connectivity/CarPlayConfigUi.java"
menu_stock=${MIB2Q_STOCK_JAR:-$HOME/AI/mib2q-carplay-rgi/java_stock/CN_MU1003_lsd.jar}
menu_jar="$PACKAGE/Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar"
menu_test_dir="$case_dir/menu-test-classes"
mkdir -p "$menu_test_dir"
menu_test_ok=0
if command -v javac >/dev/null 2>&1 &&
   command -v java >/dev/null 2>&1 &&
   [ -s "$menu_stock" ] &&
   javac -source 8 -target 8 -cp "$menu_stock:$menu_jar" \
       -d "$menu_test_dir" \
       "$PACKAGE/Toolbox/carplay_alt_screen/hmi/config-ui/test/MenuBankTest.java" \
       "$PACKAGE/Toolbox/carplay_alt_screen/hmi/config-ui/test/UiContractTest.java" \
       > "$case_dir/menu-test-build.txt" 2>&1 &&
   java -cp "$menu_test_dir:$menu_stock:$menu_jar" MenuBankTest \
       > "$case_dir/menu-bank-test.txt" 2>&1 &&
   java -cp "$menu_test_dir:$menu_stock:$menu_jar" UiContractTest \
       > "$case_dir/menu-ui-test.txt" 2>&1 &&
   assert_contains "$case_dir/menu-bank-test.txt" "MENU_BANK=PASS ids=39 v6=39" &&
   assert_contains "$case_dir/menu-ui-test.txt" "UI_CONTRACT=PASS texts=50"; then
    menu_test_ok=1
fi
if assert_contains "$menu_ui" 'newBank:fallback=' &&
   assert_contains "$menu_ui" 'factoryPatch:drawers:fallback=' &&
   assert_contains "$menu_ui" 'newFactory:fallback=' &&
   assert_contains "$menu_ui" 'i < DEFAULTS.length ? DEFAULTS[i] : 0' &&
   assert_contains "$menu_ui" '0, 20, 20, 0, 0, 0, 0, 1, 1, 0, 0' &&
   assert_contains "$menu_ui" 'return new ConnectivityModelBank();' &&
   assert_contains "$menu_ui" 'return new ConnectivityScreenFactory(fw);' &&
   [ "$menu_test_ok" = 1 ]; then
    ok
else
    bad "native menu boundary/fallback test failed; run MenuBankTest and UiContractTest (set MIB2Q_STOCK_JAR if the stock LSD jar is elsewhere)"
fi

begin_case "Boot diagnostics retain native-menu injection status"
if assert_contains "$PACKAGE/Toolbox/scripts/altscreen_boot_diag.sh" \
       "/tmp/carplay-v6-menu.state" &&
   assert_contains "$PACKAGE/Toolbox/scripts/altscreen_boot_diag.sh" \
       "carplay-v6-menu.state"; then
    ok
else
    bad "native-menu state is not captured by boot diagnostics"
fi

begin_case "Uninstall needs two presses before restoring factory"
uninstall_sd="$case_dir/uninstall-sd"
uninstall_scripts="$uninstall_sd/Toolbox/scripts"
uninstall_restore="$uninstall_scripts/carplay_v6_restore_engine.sh"
uninstall_armed="$case_dir/uninstall.armed"
uninstall_marker="$case_dir/restore.started"
mkdir -p "$uninstall_scripts"
for name in \
    carplay_v6_common.sh carplay_mode.sh uninstall_mmi_mirror.sh \
    uninstall_carplay_rgi.sh autostart_mmi_mirror_off.sh \
    stop_mmi_cockpit_carplay_test.sh; do
    printf '%s\n' '#!/bin/sh' 'exit 0' > "$uninstall_scripts/$name"
done
printf '%s\n' '#!/bin/sh' \
    'printf "restore-started\n" > "$TEST_RESTORE_MARKER"' \
    'exit 0' > "$uninstall_restore"
V6_UNINSTALL_VOLUME="$uninstall_sd" \
V6_UNINSTALL_ARMED="$uninstall_armed" \
TEST_RESTORE_MARKER="$uninstall_marker" \
    /bin/sh "$PACKAGE/Toolbox/scripts/carplay_v6_uninstall.sh" \
    > "$case_dir/uninstall-first.txt" 2>&1
first_rc=$?
if [ "$first_rc" -eq 0 ] &&
   [ -f "$uninstall_armed" ] &&
   [ ! -f "$uninstall_marker" ] &&
   assert_contains "$case_dir/uninstall-first.txt" "NOTHING CHANGED YET"; then
    V6_UNINSTALL_VOLUME="$uninstall_sd" \
    V6_UNINSTALL_ARMED="$uninstall_armed" \
    TEST_RESTORE_MARKER="$uninstall_marker" \
        /bin/sh "$PACKAGE/Toolbox/scripts/carplay_v6_uninstall.sh" \
        > "$case_dir/uninstall-second.txt" 2>&1
    second_rc=$?
    if [ "$second_rc" -eq 0 ] &&
       [ -f "$uninstall_marker" ] &&
       [ ! -f "$uninstall_armed" ]; then
        ok
    else
        bad "second uninstall press did not start restore"
    fi
else
    bad "first uninstall press changed state"
fi

begin_case "Native-menu helper hints match auto-apply"
ui_car="$case_dir/car"
ui_sd="$case_dir/ui-sd"
mkdir -p "$ui_car" "$case_dir/ui-tmp" "$ui_sd"
printf '%s\n' '[screen]' 'fps = 30' '' '[siri]' 'short_press = true' \
    > "$ui_car/config.ini"
cp "$ui_car/config.ini" "$ui_sd/config.ini"
ALT111_SD_ROOTS="$ui_sd" \
ALT111_COCKPIT_DIR="$ui_car" \
ALT111_MIRROR_TMP_ROOT="$case_dir/ui-tmp" \
    /bin/sh "$CFG_UI" show > "$case_dir/ui-show.txt" 2>&1
ALT111_SD_ROOTS="$ui_sd" \
ALT111_COCKPIT_DIR="$ui_car" \
ALT111_MIRROR_TMP_ROOT="$case_dir/ui-tmp" \
    /bin/sh "$CFG_UI" cycle screen fps 30 60 > "$case_dir/ui-fps.txt" 2>&1
ALT111_SD_ROOTS="$ui_sd" \
ALT111_COCKPIT_DIR="$ui_car" \
ALT111_MIRROR_TMP_ROOT="$case_dir/ui-tmp" \
    /bin/sh "$CFG_UI" toggle siri short_press > "$case_dir/ui-siri.txt" 2>&1
if assert_contains "$case_dir/ui-show.txt" "native MMI page applies automatically" &&
   assert_contains "$case_dir/ui-show.txt" "reconnect CarPlay" &&
   assert_contains "$case_dir/ui-show.txt" "HMI restart still required" &&
   assert_not_contains "$case_dir/ui-show.txt" "Reboot the head unit to apply." &&
   assert_contains "$case_dir/ui-fps.txt" "native MMI page applies this change automatically" &&
   assert_contains "$case_dir/ui-siri.txt" "Siri still requires an HMI restart" &&
   grep -F 'fps = 60' "$ui_sd/config.ini" >/dev/null 2>&1 &&
   grep -F 'fps = 60' "$ui_car/config.ini" >/dev/null 2>&1; then
    ok
else
    bad "native-menu helper hint mismatch"
fi

begin_case "Direct-display HMI JAR carries the donated touchpoint classes"
tp_jar="$PACKAGE/Toolbox/carplay_alt_screen/hmi/carplay_hook-basevideo3.jar"
tp_count=$(jar tf "$tp_jar" | grep -c '^com/luka/carplay/touchpoint/.*\.class$' || true)
javap -classpath "$tp_jar" -p com.luka.carplay.cursor.CursorController > "$case_dir/tp-cursor.txt" 2>&1
javap -classpath "$tp_jar" -p com.luka.carplay.CarPlayHook > "$case_dir/tp-hook.txt" 2>&1
javap -classpath "$tp_jar" -p com.luka.carplay.touchpoint.TouchPointEngine > "$case_dir/tp-engine.txt" 2>&1
javap -classpath "$tp_jar" -c -p com.luka.carplay.touchpoint.TouchPointEngine > "$case_dir/tp-engine-code.txt" 2>&1
if [ "$tp_count" = 35 ] &&
   jar tf "$tp_jar" | grep -q '^com/luka/carplay/cursor/CursorController\$PointerInput.class$' &&
   assert_contains "$case_dir/tp-cursor.txt" "MODE_POINT" &&
   assert_contains "$case_dir/tp-hook.txt" "framework()" &&
   assert_contains "$case_dir/tp-engine.txt" "onCarPlayDeactivate" &&
   [ "$(grep -c 'TouchpadSpeed.pixelsPerUnit' "$case_dir/tp-engine-code.txt")" = 2 ] &&
   jar tf "$tp_jar" | grep -q '^com/luka/carplay/touchpoint/TouchpadSpeed.class$' &&
   assert_contains "$PACKAGE/Toolbox/scripts/altscreen_install_transaction.sh" "altscreen_config_touchpad.sh" &&
   assert_contains "$PACKAGE/Toolbox/scripts/altscreen_chain_test.sh" "altscreen_config_touchpad.sh"; then
    ok
else
    bad "touchpoint classes or install lists are missing"
fi

begin_case "MMI Mirror and RGI HMI JARs carry and wire the touchpoint"
stage2_ok=1
for stage2_jar in \
    "$PACKAGE/Toolbox/apps/mmi-mirror/carplay_hook-unified.jar" \
    "$PACKAGE/Toolbox/apps/carplay-rgi/carplay_hook.jar"; do
    stage2_tp=$(jar tf "$stage2_jar" | grep -c '^com/luka/carplay/touchpoint/.*\.class$' || true)
    javap -classpath "$stage2_jar" -c -p com.luka.carplay.CarPlayHook \
        > "$case_dir/stage2-hook.txt" 2>&1 || stage2_ok=0
    javap -classpath "$stage2_jar" -c -p com.luka.carplay.touchpoint.TouchPointEngine \
        > "$case_dir/stage2-engine.txt" 2>&1 || stage2_ok=0
    [ "$stage2_tp" = 35 ] || stage2_ok=0
    grep -q 'TouchpadLifecycle.onActivate' "$case_dir/stage2-hook.txt" || stage2_ok=0
    grep -q 'TouchpadLifecycle.onDeactivate' "$case_dir/stage2-hook.txt" || stage2_ok=0
    [ "$(grep -c 'TouchpadSpeed.pixelsPerUnit' "$case_dir/stage2-engine.txt")" = 2 ] || stage2_ok=0
    grep -q 'CarPlayHook.getFrameworkAccess' "$case_dir/stage2-engine.txt" || stage2_ok=0
    jar tf "$stage2_jar" | grep -q '^com/luka/carplay/framework/StateFile.class$' || stage2_ok=0
    jar tf "$stage2_jar" | grep -q '^com/luka/carplay/connectivity/CarPlayConfigUi.class$' || stage2_ok=0
done
if [ "$stage2_ok" = 1 ]; then
    ok
else
    bad "stage-2 HMI JARs are missing touchpoint classes or lifecycle wiring"
fi

begin_case "Touchpoint merge rechecks the donor baseline"
cp "$tp_jar" "$case_dir/tp-merge.jar"
JAR=${JAR:-jar} /bin/sh "$PACKAGE/Toolbox/carplay_alt_screen/hmi/touchpoint/MERGE-TOUCHPOINT.sh" \
    "$case_dir/tp-merge.jar" > "$case_dir/tp-merge.txt" 2>&1
if assert_contains "$case_dir/tp-merge.txt" "MERGE_TOUCHPOINT=PASS classes=42" &&
   [ "$(jar tf "$case_dir/tp-merge.jar" | grep -c '^com/luka/carplay/touchpoint/.*\.class$' || true)" = 35 ]; then
    ok
else
    bad "touchpoint merge script failed on the current HMI JAR"
fi

begin_case "Touchpad module writes state from config.ini"
tp_root="$case_dir/tp-root"
mkdir -p "$tp_root/bin/mirror" "$tp_root/state" "$tp_root/tmp"
cp "$PACKAGE/Toolbox/carplay_alt_screen/mirror_display/release/altscreen_config"*.sh "$tp_root/bin/mirror/"
printf '%s\n' '[touchpad]' 'touchpoint = true' > "$tp_root/config.ini"
ALT111_RUNTIME_DIR="$tp_root" ALT111_MIRROR_TMP_ROOT="$tp_root/tmp" \
    /bin/sh "$tp_root/bin/mirror/altscreen_config.sh" resolve > "$case_dir/tp-resolve.txt" 2>&1
tp_on=$(grep -c '^touchpoint=on$' "$tp_root/state/touchpad.conf" 2>/dev/null || true)
printf '%s\n' '[touchpad]' 'touchpoint = false' > "$tp_root/config.ini"
ALT111_RUNTIME_DIR="$tp_root" ALT111_MIRROR_TMP_ROOT="$tp_root/tmp" \
    /bin/sh "$tp_root/bin/mirror/altscreen_config.sh" resolve > /dev/null 2>&1
tp_off=$(grep -c '^touchpoint=off$' "$tp_root/state/touchpad.conf" 2>/dev/null || true)
if assert_contains "$case_dir/tp-resolve.txt" "CONFIG_TOUCHPAD result=ok touchpoint=on" &&
   [ "$tp_on" = 1 ] && [ "$tp_off" = 1 ]; then
    ok
else
    bad "touchpad module did not publish on/off state"
fi

cleanup_case
printf '\nOffline tests: %s passed, %s failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
