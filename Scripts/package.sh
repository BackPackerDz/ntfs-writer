#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ! -x .build/dmg-tools/bin/dmgbuild ]]; then
    python3 -m venv .build/dmg-tools
    .build/dmg-tools/bin/python -m pip install --only-binary=:all: -r Scripts/requirements.txt
fi
Scripts/build.sh
swift -module-cache-path .build/modules Scripts/Installer.swift
tmp="$(mktemp -d "$PWD/.build/package.XXXXXX")"
mounted=false
cleanup() {
    if [[ "$mounted" == true ]]; then
        hdiutil detach "$tmp/mounted" || return 1
    fi
    rm -rf "$tmp"
}
trap cleanup EXIT
.build/dmg-tools/bin/dmgbuild -s Scripts/dmg.py 'NTFS Writer' "$tmp/NTFS-Writer.dmg"
hdiutil verify "$tmp/NTFS-Writer.dmg"
# Verify a Finder-style copy. Changing FinderInfo while styling a DMG can
# invalidate the application even when the original build passes codesign.
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$tmp/mounted" "$tmp/NTFS-Writer.dmg"
mounted=true
[[ "$(readlink "$tmp/mounted/Applications")" == /Applications ]]
ditto "$tmp/mounted/NTFS Writer.app" "$tmp/NTFS Writer.app"
hdiutil detach "$tmp/mounted"
mounted=false
codesign --verify --deep --strict --verbose=2 "$tmp/NTFS Writer.app"
cmp "$tmp/NTFS Writer.app/Contents/Resources/Source.zip" dist/NTFS-Writer-source.zip
mv "$tmp/NTFS-Writer.dmg" dist/
(cd dist && shasum -a 256 NTFS-Writer.dmg NTFS-Writer-source.zip | tee SHA256SUMS.txt)
