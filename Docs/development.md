# Development

Use a Mac with Apple Silicon, macOS 26 and Xcode 26 with command-line tools. The app and its tests are built with Swift and Clang. No developer account is required for a local build.

## Build

From the checkout root, run the following commands.

```sh
Scripts/build.sh
open "dist/NTFS Writer.app"
```

The build checks the SHA-256 of the [upstream NTFS-3G 2026.11.30 archive](https://download.tuxera.com/opensource/ntfs-3g_ntfsprogs-2026.11.30.tgz) before extraction. It builds a static library without FUSE, plug-ins or the mount helper. The upstream code is unmodified. The upstream authors, credits and licence are in AUTHORS, CREDITS and COPYING in that archive.

To build offline, download NTFS-Writer-source.zip from the release. It includes the same archive in Vendor. The DMG also contains this source ZIP at `NTFS Writer.app/Contents/Resources/Source.zip`. A plain Git checkout downloads the dependency on the first build.

## Test

The build runs negative tests on temporary files. They check byte-for-byte preservation after refusing a malformed volume, insufficient space, an active hibernation file and a dirty volume.

```sh
Scripts/integration.sh
Scripts/preview.sh
```

The integration test creates a new virtual NTFS disk. It copies and verifies 80 entries including empty files, an empty directory, non-Latin names and a multi-block file. It checks name collisions, unsupported sources and read-only remounting. The test rejects physical destinations and does not request administrator access.

The optional preview tool requires an active macOS desktop. It renders the actual SwiftUI view for the two guides and checks the default, fallback and overridden languages. It has its own app identifier and never opens a disk.

Before trusting a release on real hardware, test with an expendable USB data drive. Check a new batch and existing files from Windows as well as macOS. Do not test interruption or power loss on data you need. Report the macOS version, Mac model, drive type and steps to reproduce without including private file names or disk identifiers.

## Translations

English is the source language. To add another language, copy `Resources/en.lproj`, name the copy for the locale and translate the values in both strings files. Preserve formatting placeholders such as `%@` and `%lld`. Register the locale in Info.plist and Sources/Language.swift. Check the globe menu, a file count, a dynamic error and both appearance settings.

## Packaging

`Scripts/package.sh` uses Python 3 and installs pinned packaging tools into a project-local virtual environment. These tools are only for building the installer. The script creates and verifies the DMG and generates the SHA-256 manifest. For distribution without the unidentified-developer warning, a maintainer needs a Developer ID Application signature and [Apple notarization](https://developer.apple.com/developer-id/). This release uses an ad hoc signature.

## How it works

- Sources/Volume.swift filters external read-only NTFS volumes and records the I/O Registry identity. It requests a normal unmount before writing and a read-only mount afterwards.
- Engine/Device.c reserves the device through Disk Arbitration. It checks the identity and mount state before and after opening it. When permission is required, the system authopen tool can pass back a descriptor for the selected device. The NTFS parser runs as the user.
- Engine/Writer.c probes the disk read-only before opening it for additions. It does not request forced recovery or journal replay. The write interface creates entries only.
- Sources/Transfer.swift validates the batch, streams data and checks SHA-256 digests through the macOS filesystem after remounting. A failed batch can leave partial files. There is no transactional rollback.
