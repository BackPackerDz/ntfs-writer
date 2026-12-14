#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d "$PWD/.build/roundtrip.XXXXXX")"
image="$tmp/essai.img"
name="NWTEST$(date +%s)"
disk=""
cleanup() {
    if [[ -n "$disk" ]]; then
        hdiutil detach "/dev/$disk" || return 1
    fi
    if [[ -f "$image" ]]; then unlink "$image"; fi
    rmdir "$tmp"
}
trap cleanup EXIT
mkfile -n 128m "$image"
.build/ntfs-3g-2026.11.30/ntfsprogs/mkntfs -F -q -L "$name" -s 512 "$image" 262144
line="$(hdiutil attach -imagekey diskimage-class=CRawDiskImage -nobrowse -noverify "$image")"
echo "$line"
[[ "$line" =~ ^/dev/(disk[0-9]+)[[:space:]] ]] || exit 1
disk="${BASH_REMATCH[1]}"
.build/integration "$disk" "$name"
.build/finder-test "$disk" "$name" "$PWD/dist/NTFS Writer.app/Contents/Helpers/NTFSFinder"
hdiutil detach "/dev/$disk"
disk=""
.build/ntfs-3g-2026.11.30/ntfsprogs/ntfsfix -n "$image"
