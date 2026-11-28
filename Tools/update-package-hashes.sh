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
