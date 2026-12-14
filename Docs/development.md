# Development

Use a Mac with Apple Silicon, macOS 26 and Xcode 26 with command-line tools. The app and its tests are built with Swift and Clang. No developer account is required for a local build.

## Build

From the checkout root, run the following commands.

```sh
Scripts/build.sh
open "dist/NTFS Writer.app"
```

The build verifies SHA-256 hashes before extracting [NTFS-3G 2026.11.30](https://download.tuxera.com/opensource/ntfs-3g_ntfsprogs-2026.11.30.tgz) and [OpenMacFUSE f3176af](https://github.com/ntfstool/openmacfuse/tree/f3176af45881fbdc3fcb4de81769096806188d07). The former supplies libntfs-3g and its high-level file operations. The latter supplies a FUSE-compatible implementation using the macOS NFS client over a private Unix socket. Scripts/finder.sh extracts the callbacks from ntfs-3g.c, initializes an inode pointer in a disabled-plugin branch and disables the TCP listener in OpenMacFUSE. The original mount CLI, device-opening code and plug-ins are excluded. No system FUSE installation is needed.

For an offline app build, use NTFS-Writer-source.zip from a release. It includes both upstream archives in Vendor. The DMG contains the same ZIP at `NTFS Writer.app/Contents/Resources/Source.zip`. A plain Git checkout downloads both dependencies on first build. Upstream authors, notices and licenses are included.

## Test

The build runs negative tests on temporary files. They check byte-for-byte preservation after refusing a malformed volume, insufficient space, an active hibernation file and a dirty volume.

```sh
Scripts/integration.sh
Scripts/preview.sh
```

The integration test creates a new virtual NTFS disk. It copies and verifies 80 entries including empty files, an empty directory, non-Latin names and a multi-block file. It checks name collisions, unsupported sources and read-only remounting. The test rejects physical destinations and does not request administrator access.

The Finder integration test uses the actual bundled worker on the same image. It checks remembered-drive selection, reads and edits a 12 MiB file with a Unicode path, renames and deletes files, ejects and compares bytes through Apple’s read-only mount. Finally it simulates a failed worker and verifies recovery. Keep all physical devices out of this test.

Manual Finder acceptance uses an expendable NTFS image with a unique label. Enable and remember it, copy files with ⌘C and ⌘V, eject with ⌘E, detach the image and compare the on-disk data with ntfscat. Attach it again while the app runs. Verify that it becomes writable automatically, create a folder, forget the image, eject and inspect it offline again. Leave login settings unchanged unless testing login explicitly.

The built-in test writes its fixture through the exclusive NTFS descriptor, confirms a writable local NFS mount in the kernel mount table and ejects it. It reads the fixture through the original Apple driver. The host app avoids opening files on its own network mount, which can block on macOS 26. The separate Finder test and manual paste exercise the client side.

The optional preview tool requires an active macOS desktop. It renders the actual SwiftUI view for the two guides and checks the default, fallback and overridden languages. It has its own app identifier and never opens a disk.

Before trusting a release on real hardware, test with an expendable USB data drive. Check a new batch and existing files from Windows as well as macOS. Do not test interruption or power loss on data you need. Report the macOS version, Mac model, drive type and steps to reproduce without including private file names or disk identifiers.

## Translations

English is the source language. To add another language, copy `Resources/en.lproj`, name the copy for the locale and translate the values in both strings files. Preserve formatting placeholders such as `%@` and `%lld`. Register the locale in Info.plist and Sources/Language.swift. Check the globe menu, a file count, a dynamic error and both appearance settings.

## Packaging

`Scripts/package.sh` uses Python 3 and installs pinned packaging tools into a project-local virtual environment. These tools are only for building the installer. The script creates and verifies the DMG and generates the SHA-256 manifest. For distribution without the unidentified-developer warning, a maintainer needs a Developer ID Application signature and [Apple notarization](https://developer.apple.com/developer-id/). This release uses an ad hoc signature.

## How it works

- Sources/Volume.swift filters external read-only NTFS volumes and checks I/O Registry identity and capacity before unmounting. Failure or verified copy triggers an attempt to restore the same read-only mount.
- Engine/Device.c reserves the device through Disk Arbitration and rechecks its identity and mount state around opening. If required, macOS authopen can pass back a descriptor for that specific drive. The NTFS code runs as the user.
- Engine/Writer.c probes read-only and refuses dirty and hibernated volumes without requesting forced recovery or journal replay. Both modes use this gate.
- Sources/FinderMount.swift starts one worker per drive, passes the authorized file descriptor and retains the claim until the worker finishes. Engine/Finder.c adapts the upstream high-level file operations. The client mount is private to a local socket, with nodev, nosuid and noexec. Eject the writable mount and wait for the final device flush. File deletion may be permanent. Mac metadata can create AppleDouble sidecar files.
- Sources/FinderModel.swift stores opt-in drive identifiers locally. Identity uses the media kind, size and NTFS serial or a UUID when available. Clones are indistinguishable by those values. A failed attachment does not loop through repeated authorization requests. The login item is opt-in.
- Sources/Transfer.swift provides the separate verified-copy flow. It streams into a new directory and checks SHA-256 digests after remounting. An interrupted operation can leave partial files. There is no transactional rollback.
