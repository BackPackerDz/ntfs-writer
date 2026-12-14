#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=26.0
rev=f3176af45881fbdc3fcb4de81769096806188d07
digest=cff1c7c79e8e021e90897c5a7344ffb54fae6e46b1ee6b522c6a4ef650baa7d6
omf=".build/openmacfuse-$rev"
ntfs=.build/ntfs-3g-2026.11.30
dest="dist/NTFS Writer.app/Contents"
mkdir -p "$dest/Helpers" "$dest/Resources"
if [[ -f Vendor/openmacfuse.tgz ]]; then
    cp Vendor/openmacfuse.tgz .build/omf.tgz
elif [[ ! -f .build/omf.tgz ]]; then
    curl -fLsS "https://codeload.github.com/ntfstool/openmacfuse/tar.gz/$rev" -o .build/omf.tgz
fi
echo "$digest  .build/omf.tgz" | shasum -a 256 --check -
if [[ ! -f "$omf/.local-only-v2" ]]; then
    tar -xzf .build/omf.tgz -C .build
    # Both failure paths (socket creation and mount negotiation) can try TCP
    # upstream. Disable the listener itself so neither can open a port.
    sed -i '' 's/ch->lfd = openmacfuse_listen_tcp(.*);/ch->lfd = -1; errno = EAFNOSUPPORT;/' "$omf/src/fuse_lib.c"
    grep -q 'ch->lfd = -1; errno = EAFNOSUPPORT;' "$omf/src/fuse_lib.c"
    touch "$omf/.local-only-v2"
fi
make -s -C "$omf" -j6 MINVER=26.0 CFLAGS=-O2 lib
if nm -u "$omf/build/obj/fuse_lib.o" | grep '_openmacfuse_listen_tcp'; then
    echo 'Unexpected TCP fallback in OpenMacFUSE' >&2
    exit 1
fi
cp "$omf/LICENSE" "$dest/Resources/OpenMacFUSE-LICENSE.txt"
cp "$omf/NOTICE" "$dest/Resources/OpenMacFUSE-NOTICE.txt"
# Compile the upstream file operations and context only. The original CLI
# and device-opening path are excluded. Both copy modes share nw_begin().
# When plugins are disabled, the upstream reparse-point branch can leave
# ni undefined in ntfs_fuse_create. Make it fail with a null inode instead.
sed -e 's/ntfs_inode \*dir_ni = NULL, \*ni;/ntfs_inode *dir_ni = NULL, *ni = NULL;/' -e '/^static int ntfs_open(const char \*device)/,$d' "$ntfs/src/ntfs-3g.c" > .build/NTFSOperations.inc
clang -O2 -Wall -Wno-unused-function -Wno-unused-variable -D_FILE_OFFSET_BITS=64 -DHAVE_CONFIG_H \
    -I.build -I"$omf/include" -I"$ntfs" -I"$ntfs/include/ntfs-3g" -I"$ntfs/include" -I"$ntfs/src" \
    Engine/Finder.c "$ntfs/src/ntfs-3g_common.c" .build/Writer.o "$ntfs/libntfs-3g/.libs/libntfs-3g.a" "$omf/build/libopenmacfuse.a" \
    -framework CoreFoundation -framework IOKit -o "$dest/Helpers/NTFSFinder"
codesign --force --sign "${SIGN_IDENTITY:--}" --options runtime "$dest/Helpers/NTFSFinder"
