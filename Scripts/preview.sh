#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
preview=".build/NTFSArtwork.app/Contents"
mkdir -p "$preview/MacOS" "$preview/Resources" Docs
cp Info.plist "$preview/Info.plist"
plutil -replace CFBundleIdentifier -string org.ntfswriter.preview "$preview/Info.plist"
cp -R Resources/*.lproj "$preview/Resources/"
for key in CFBundleExecutable CFBundleName CFBundleDisplayName; do
    plutil -replace "$key" -string NTFSArtwork "$preview/Info.plist"
done
binary="$preview/MacOS/NTFSArtwork"
swiftc -D PREVIEW -module-cache-path .build/modules -import-objc-header Engine/Writer.h \
  Sources/*.swift Scripts/Preview.swift .build/Device.o .build/Writer.o \
  .build/ntfs-3g-*/libntfs-3g/.libs/libntfs-3g.a -framework DiskArbitration -framework IOKit -o "$binary"
"$binary" en Docs/app.png -AppleLanguages '(en)'
"$binary" fr Docs/app-fr.png -AppleLanguages '(fr)' --dark
"$binary" en -AppleLanguages '(ja)'
"$binary" en -AppleLanguages '(fr)' -displayLanguage en
"$binary" fr -AppleLanguages '(en)' -displayLanguage fr
