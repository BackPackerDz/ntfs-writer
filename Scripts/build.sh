#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=26.0
export CLANG_MODULE_CACHE_PATH="$PWD/.build/modules"
version=2026.11.30
hash=ef7162b8a94dc1a718d6e1e035345ae5ab96e8fa662b08ffccf06dd46baded43
ntfs=".build/ntfs-3g-$version"
lib="$ntfs/libntfs-3g/.libs/libntfs-3g.a"
app="dist/NTFS Writer.app"
resources="$app/Contents/Resources"
mkdir -p .build/{modules,AppIcon.iconset} "$resources" "$app/Contents/MacOS"
if [[ -f "Vendor/ntfs-3g-$version.tgz" ]]; then
    cp "Vendor/ntfs-3g-$version.tgz" .build/ntfs.tgz
elif [[ ! -f .build/ntfs.tgz ]]; then
    curl -fLsS "https://download.tuxera.com/opensource/ntfs-3g_ntfsprogs-$version.tgz" -o .build/ntfs.tgz
fi
echo "$hash  .build/ntfs.tgz" | shasum -a 256 --check -
if [[ ! -f "$lib" || ! -x "$ntfs/ntfsprogs/mkntfs" ]] || ! grep -q '^#define DISABLE_PLUGINS 1' "$ntfs/config.h"; then
    tar -xzf .build/ntfs.tgz -C .build
    # No pkg-config dependencies when both optional backends are off.
    (cd "$ntfs"
     PKG_CONFIG=/usr/bin/true ./configure --disable-ntfs-3g --disable-mount-helper --disable-mtab \
        --disable-crypto --disable-plugins --enable-static --disable-shared CFLAGS="-O2 -fPIC" &&
     make -j6) > .build/compile.log 2>&1 || { tail -50 .build/compile.log; exit 1; }
fi
ccflags=(-Wall -Wextra -Werror -O2)
clang "${ccflags[@]}" -DHAVE_CONFIG_H -I"$ntfs" -I"$ntfs/include" -c Engine/Writer.c -o .build/Writer.o
clang "${ccflags[@]}" -c Engine/Device.c -o .build/Device.o
clang "${ccflags[@]}" -IEngine -DHAVE_CONFIG_H -I"$ntfs" -I"$ntfs/include" Tests/Protection.c \
    .build/Writer.o "$lib" -framework CoreFoundation -o .build/protection
common=(-module-cache-path .build/modules -O -warnings-as-errors -import-objc-header Engine/Writer.h
        .build/Writer.o .build/Device.o "$lib" -framework DiskArbitration -framework IOKit)
Scripts/finder.sh
swiftc "${common[@]}" Sources/Language.swift Sources/Volume.swift Sources/FinderMount.swift Tests/Finder.swift -o .build/finder-test
swiftc "${common[@]}" Sources/*.swift -o "$app/Contents/MacOS/NTFSWriter"
swiftc "${common[@]}" Sources/Language.swift Sources/Volume.swift Sources/Transfer.swift Tests/Integration.swift -o .build/integration
cp Info.plist "$app/Contents/Info.plist"
plutil -lint Resources/*/*.strings
cp -R Resources/*.lproj "$resources/"
cp LICENSE "$resources/LICENSE.txt"
cp "$ntfs/AUTHORS" "$resources/NTFS-3G-AUTHORS.txt"
if [[ ! -f .build/template-en.img ]]; then
    tdir="$(mktemp -d "$PWD/.build/template.XXXXXX")"
    mkfile -n 64m "$tdir/new.img"
    "$ntfs/ntfsprogs/mkntfs" -F -q -L "NTFS Test" -s 512 "$tdir/new.img" 131072 2>.build/mkntfs.log
    mv "$tdir/new.img" .build/template-en.img
    rmdir "$tdir"
fi
swift -module-cache-path .build/modules Scripts/Resources.swift .build/template-en.img "$resources"
iconutil -c icns .build/AppIcon.iconset -o "$resources/AppIcon.icns"
.build/protection
Scripts/source.sh
cp dist/NTFS-Writer-source.zip "$resources/Source.zip"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign "${SIGN_IDENTITY:--}" --options runtime "$app"
codesign --verify --deep --strict --verbose=2 "$app"
echo "$app"
