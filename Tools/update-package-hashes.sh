#!/bin/sh
# Regenerate the three package SHA-256 manifests from the current tree.
# Usage: sh Tools/update-package-hashes.sh [package-root]
# Excludes VCS metadata, the manifests themselves, tests and source media.
set -eu

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 2
ROOT=${1:-$(CDPATH= cd -- "$HERE/.." && pwd)}
cd "$ROOT" || exit 2

OUT_FINAL=SHA256SUMS-FINAL.txt
OUT_SD=SHA256SUMS-SD.txt
OUT_V6=SHA256SUMS-V6.txt
TMP=$(mktemp "${TMPDIR:-/tmp}/carplay-sha.XXXXXX") || exit 2
LIST="$TMP.list"
trap 'rm -f "$TMP" "$LIST"' 0 1 2 15

sha256_of() {
    if command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    elif command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    else
        echo "FAIL: no SHA-256 tool (shasum or sha256sum)" >&2
        exit 2
    fi
}

# Runtime-artifact fingerprint: the installer reuses an installation when this
# file and the installed artifacts are unchanged, so repeat installs skip the
# slow previous-version recovery/reinstall path.
FP_FILE=V6-PACKAGE-FINGERPRINT.txt
FP_BUILD=$(sed -n 's/^CPV6_BUILD_ID=//p' \
    Toolbox/scripts/carplay_v6_install.sh 2>/dev/null | head -n 1)
[ -n "$FP_BUILD" ] || FP_BUILD=unknown
{
    printf 'build=%s\n' "$FP_BUILD"
    for fp_path in \
        Toolbox/apps/mmi-mirror/carplay_hook-unified.jar \
        Toolbox/carplay_alt_screen/universal/libcarplay_altscreen.so \
        Toolbox/carplay_alt_screen/universal/libmmi_card_reload.so \
        Toolbox/apps/mmi-mirror/mmi-mirror-display \
        Toolbox/apps/mmi-mirror/scripts/libmmi_live_zoom.so \
        Toolbox/apps/mmi-mirror/scripts/mmi_mirror_zoom_watch.sh \
        Toolbox/apps/mmi-mirror/scripts/start_mmi_mirror.sh \
        Toolbox/apps/mmi-mirror/config.local \
        Toolbox/apps/mmi-mirror/maneuver_render-rgi98 \
        Toolbox/apps/carplay-rgi/carplay_hook.jar \
        Toolbox/apps/carplay-rgi/maneuver_render \
        Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-audi-neon \
        Toolbox/carplay_alt_screen/startup_logo/carplay-alt111-mirror-display-no-logo \
        Toolbox/carplay_alt_screen/mirror_display/release/carplay-alt111-mirror-display \
        Toolbox/carplay_alt_screen/startup_voice/off.audio \
        Toolbox/carplay_alt_screen/startup_voice/sq5.audio \
        Toolbox/carplay_alt_screen/startup_voice/custom.audio \
        Toolbox/scripts/carplay_v6_install.sh \
        Toolbox/scripts/altscreen_chain_test.sh \
        Toolbox/scripts/altscreen_chain_test_universal.sh \
        Toolbox/scripts/altscreen_preload.awk \
        Toolbox/scripts/altscreen_v33_rgi_config.sh \
        Toolbox/scripts/altscreen_install.sh \
        Toolbox/scripts/altscreen_install_transaction.sh \
        Toolbox/scripts/altscreen_restore_transaction.sh \
        Toolbox/scripts/install_mmi_cockpit_carplay.sh \
        Toolbox/scripts/install_mmi_mirror.sh \
        Toolbox/scripts/install_carplay_rgi.sh \
        Toolbox/scripts/carplay_mode.sh \
        Toolbox/scripts/carplay_hot_mode.sh \
        Toolbox/scripts/carplay_apply_runtime.sh \
        Toolbox/scripts/carplay_startup_logo_ui.sh \
        Toolbox/scripts/carplay_startup_voice_ui.sh \
        Toolbox/scripts/carplay_rgi_manifest_ui.sh \
        Toolbox/scripts/carplay_rgi_hot_reload.sh \
        Toolbox/scripts/autostart_mmi_mirror_on.sh \
        config.ini; do
        [ -f "$fp_path" ] || continue
        printf '%s  %s\n' "$(sha256_of "$fp_path")" "$fp_path"
    done
} > "$FP_FILE"

find . -type f \
    -not -name '.git' -not -name '.gitattributes' -not -name '.gitignore' \
    -not -name 'ARCHIVE.md' \
    -not -name "$OUT_FINAL" -not -name "$OUT_SD" -not -name "$OUT_V6" \
    -not -path './assets/source/*' -not -path './tests/*' |
    sed 's|^\./||' | LC_ALL=C sort > "$LIST"

while IFS= read -r path; do
    printf '%s  %s\n' "$(sha256_of "$path")" "$path"
done < "$LIST" > "$TMP"

for out in "$OUT_FINAL" "$OUT_SD" "$OUT_V6"; do
    cp "$TMP" "$out"
done

echo "PACKAGE_SHA256_FILES=$(wc -l < "$OUT_FINAL" | awk '{print $1+0}')"
