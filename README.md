<div align="center">

# NTFS Writer

**Paste files straight into Finder on a Windows NTFS drive.**

[**Download NTFS Writer for Mac ↓**](https://github.com/BackPackerDz/ntfs-writer/releases/download/v0.3.0-beta.1/NTFS-Writer.dmg) · [Install guide](#install) · [Français](Docs/fr.md) · [Release files](https://github.com/BackPackerDz/ntfs-writer/releases/tag/v0.3.0-beta.1)

Apple Silicon · macOS 26 · English and French · Free and open source

<img src="Docs/app.png" width="680" alt="NTFS Writer with Finder mode selected, automatic access settings and the Finder test">

</div>

**Public beta. Use a spare or backed-up drive.** We tested actual Finder copy and paste, folder creation, ejection and automatic reconnection on virtual NTFS volumes on macOS 26.6.2. Physical USB drives, administrator prompts, starting at login and reading the result on Windows still need testing.

## Install

1. [Download the DMG](https://github.com/BackPackerDz/ntfs-writer/releases/download/v0.3.0-beta.1/NTFS-Writer.dmg), open it and drag **NTFS Writer** into **Applications**. Quit older versions first.
2. Eject the installer and launch NTFS Writer. Read the [first launch note](#if-macos-blocks-the-first-launch) below.
3. Before connecting a drive, click **Test Finder access**. The app writes a sample to a temporary 64 MB NTFS image, checks that the Finder volume mounts writable, ejects it and reads the sample back through macOS.

No Terminal commands, separate drivers, kernel extensions or restart. There is no account or telemetry. Use the globe in the top right to follow macOS or choose English or French. Other languages fall back to English.

### If macOS blocks the first launch

The beta is signed locally and has no Developer ID signature or Apple notarization. Review the [release checksums](https://github.com/BackPackerDz/ntfs-writer/releases/tag/v0.3.0-beta.1) and [Apple’s guidance](https://support.apple.com/en-us/102445). If you trust this download, try opening the app once, then look for **Open Anyway** under **System Settings → Privacy & Security**. If macOS reports damage or malware, stop. Keep Gatekeeper enabled.

## Use Finder

1. Plug in a trusted NTFS drive. Close open files on it. In **Finder** mode, choose **Enable writing** beside the correct drive.
2. Choose **Enable and remember** for automatic access or **Enable once** for this session. The drive briefly disappears. macOS may ask for permission, including on subsequent connections.
3. Wait for **Read & write in Finder**. Click **Show in Finder** and double-click the drive icon. You can also press **⇧⌘C** in Finder and open the drive under Computer. Paste with **⌘V**, drag files, create folders or rename items. **Deletions can bypass the Trash.**
4. After all transfers finish, eject the volume in Finder with **⌘E** or use the app’s eject button. Wait for NTFS Writer to confirm that writing has finished. Eject any other partitions on the same device before unplugging.

Closing the window leaves NTFS Writer in the menu bar. **Automatic access → Open at login** is optional. A remembered drive reconnects automatically while the app runs. **Forget** stops future automatic activation without interrupting the current session. A drive without a readable stable identifier can only be enabled once. A cloned volume can share an identifier, so only remember trusted media.

## Choose the right mode

| | Finder | Verified copy |
|---|---|---|
| Destination | An existing or new folder | A fresh top-level folder |
| Changes to existing files | Edit, replace, rename or delete | Refuses conflicts |
| Verification | Normal Finder copying | SHA-256 readback of every file |
| Access | Writable until ejected | Returns to read-only after each batch |

For **Verified copy**, start with the drive mounted read-only. If needed, forget it, eject it and reconnect it. Drop files or folders into the app, confirm the drive and folder name, then wait for **Copy verified**. This mode copies ordinary file contents and structure. It skips nested .DS_Store files, rejects symbolic links and omits Mac metadata, resource forks and timestamps. Keep the originals.

## What to expect

- Finder mode uses a private Unix socket on this Mac with [OpenMacFUSE](https://github.com/ntfstool/openmacfuse) and the built-in NFS client. Files go to the NTFS disk. The app opens no network port. macOS treats the writable mount as a network volume. You may see hidden `._` metadata files on Windows. Running programs from the mounted volume is disabled.
- Only external read-only NTFS mounts on writable media are eligible. Internal drives, locked BitLocker volumes and volumes already mounted writable are skipped. Avoid application bundles and Photos libraries.
- A busy, dirty or hibernated drive may be refused. Close files, check the drive on Windows and shut Windows down completely. NTFS Writer does not force a busy physical disk offline or repair it. An interruption can leave incomplete data or damage a filesystem.
- To uninstall, turn off **Open at login** if enabled, eject writable drives, quit from the menu bar and move NTFS Writer to the Trash.

## For developers

[Build, test and translate the app](Docs/development.md) · [Report a problem](https://github.com/BackPackerDz/ntfs-writer/issues/new)

NTFS Writer is distributed under [GPL v2 or later](LICENSE), without warranty. It uses [NTFS-3G](https://github.com/tuxera/ntfs-3g) by Tuxera and contributors and [OpenMacFUSE](https://github.com/ntfstool/openmacfuse) by the OpenMacFUSE Authors (MIT). The DMG includes the corresponding source and notices in the application bundle.
