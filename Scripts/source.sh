#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
version=2026.11.30
tmp="$(mktemp -d "$PWD/.build/source.XXXXXX")"
name="NTFS-Writer"
mkdir -p "$tmp/$name/Vendor" dist
cp -R Resources "$tmp/$name/"
if [[ -d Docs ]]; then cp -R Docs "$tmp/$name/"; fi
cp .gitignore LICENSE README.md Info.plist "$tmp/$name/"
for dir in Sources Scripts Engine Tests; do
    mkdir "$tmp/$name/$dir"
    for file in "$dir"/*.swift "$dir"/*.c "$dir"/*.h "$dir"/*.sh "$dir"/*.py "$dir"/*.txt; do
        if [[ -f "$file" ]]; then cp "$file" "$tmp/$name/$dir/"; fi
    done
done
cp .build/omf.tgz "$tmp/$name/Vendor/openmacfuse.tgz"
cp .build/ntfs.tgz "$tmp/$name/Vendor/ntfs-3g-$version.tgz"
(cd "$tmp" && zip -q -X -r source.zip "$name" -x "*/.DS_Store")
mv "$tmp/source.zip" dist/NTFS-Writer-source.zip
# Only this build's disposable, private staging directory.
rm -rf "$tmp"
