<div align="center">

# NTFS Writer

**Copy files from your Mac to an NTFS drive. Verify every copy.**

[**Download NTFS Writer for Mac ↓**](https://github.com/BackPackerDz/ntfs-writer/releases/download/v0.2.0-beta.1/NTFS-Writer.dmg) · [Install guide](#install) · [Français](Docs/fr.md) · [Release files](https://github.com/BackPackerDz/ntfs-writer/releases/tag/v0.2.0-beta.1)

Apple Silicon · macOS 26 · English and French · Free and open source

<img src="Docs/app.png" width="680" alt="NTFS Writer with a file drop area, drive selector and Try a test copy button">

</div>

If Finder can read your Windows drive but won’t let you paste files onto it, drop them into NTFS Writer. The app creates a new folder on the drive, copies your files, then reads them back through macOS to check the contents. Finder stays read-only.

**Public beta.** Tested on NTFS disk images. Physical USB drives and Windows readback still need testing. Start with the built-in test and use a spare or backed-up drive. The beta has a local signature and hasn’t been notarized by Apple.

## Install

1. [Download the DMG](https://github.com/BackPackerDz/ntfs-writer/releases/download/v0.2.0-beta.1/NTFS-Writer.dmg). Open it, then drag **NTFS Writer** onto **Applications**.
2. Eject the installer. Open **NTFS Writer** from Applications.
3. With no external drive connected, choose **Try a test copy**. Wait for **Test copy verified**. This writes and checks a sample file on a temporary 64 MiB NTFS image, then removes the image.

No Terminal commands, Homebrew, macFUSE, kernel extension or restart are needed to use the app. All transfers run locally. There’s no account, telemetry or background service.

### If macOS blocks the first launch

This beta has no Developer ID signature. If you trust this project and have verified the download, try opening the app once, then go to **System Settings → Privacy & Security**. Look for **Open Anyway** next to NTFS Writer and review the confirmation. [Apple explains the risks and steps here](https://support.apple.com/en-us/102445).

If the file is reported as damaged or malicious, stop. Keep Gatekeeper enabled. The [release page](https://github.com/BackPackerDz/ntfs-writer/releases/tag/v0.2.0-beta.1) includes SHA-256 checksums and the complete source archive.

## Copy your files

1. Connect a trusted NTFS data drive. Close any files open on it.
2. Drop files or folders into the app, or choose **Browse files**. Check the drive name and the new folder name.
3. Select **Copy to drive** and confirm. macOS may ask for access to the drive. It briefly disappears from Finder while NTFS Writer has exclusive access.
4. Keep the drive connected until **Copy verified** appears. Choose **Show in Finder** to review the folder. Eject the drive in Finder before disconnecting it.

Each transfer goes into a fresh folder at the top level of the drive. The app refuses name collisions. It compares a SHA-256 digest for each file after the drive returns to Finder. Keep your originals, especially if the copy was interrupted.

## Language

Click the **globe** in the top right to choose **Use macOS language**, **English** or **Français**. The app follows macOS by default and falls back to English. The choice is saved on this Mac. Native macOS dialogs follow the system’s app language. [French guide](Docs/fr.md) · [Add a translation](Docs/development.md#translations)

## Common questions

<details>
<summary>Why isn’t my drive listed?</summary>

Check that Finder can open the drive. Select it and press **⌘I** to check the format. NTFS Writer lists external NTFS volumes that macOS mounted read-only on writable media. It skips internal drives, locked BitLocker volumes, and drives already mounted for writing. Use the refresh arrow after reconnecting the drive.

</details>

<details>
<summary>Why did the transfer stop?</summary>

A busy disk, a duplicate name, a Windows-incompatible filename or insufficient space can stop a transfer. If Windows left the drive hibernated or flagged it for checking, inspect it in Windows and fully shut down Windows before reconnecting it. NTFS Writer does not force an unmount or attempt disk repairs. An interrupted transfer may leave an incomplete folder. Losing power or unplugging the drive during a write can damage the filesystem.

</details>

<details>
<summary>What gets copied?</summary>

Regular files, their data and the folder structure, including empty folders. The app skips nested .DS_Store files. It rejects symbolic links and special files. Mac permissions, original timestamps, extended attributes and resource forks are not preserved. Avoid copying applications or Photos libraries with this beta.

</details>

<details>
<summary>How do I uninstall it?</summary>

Wait for any transfer to finish, quit NTFS Writer and move the app from Applications to the Trash. There’s no separate driver to remove.

</details>

## For developers

[Build, test and translate the app](Docs/development.md) · [Report a problem](https://github.com/BackPackerDz/ntfs-writer/issues/new)

NTFS Writer is distributed under [GPL v2 or later](LICENSE), without warranty. It links the open-source [NTFS-3G library](https://github.com/tuxera/ntfs-3g) by Tuxera and contributors. The DMG includes the corresponding sources in the application bundle.
