// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

struct FinderMount {
    let drive: Volume
    let helper: URL

    init(_ drive: Volume, helper: URL = Bundle.main.bundleURL
        .appendingPathComponent("Contents/Helpers/NTFSFinder")) {
        self.drive = drive
        self.helper = helper
    }

    private var label: String {
        let invalid = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/:,\\"))
        let cleaned = drive.name.components(separatedBy: invalid).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        return cleaned.isEmpty ? "NTFS" : String(cleaned.prefix(64))
    }

    // Runs on a worker thread until Finder or the app ejects this mount.
    // Only self-tests request a read-only remount on success.
    @discardableResult
    func run(test: Bool = false, prepareTestImage: (Int32) throws -> Void = { _ in },
             ready: (URL) throws -> Void) throws -> Volume? {
        guard !test || drive.image else { throw Problem("The drive changed. Select it again.") }
        let files = FileManager.default
        guard files.isExecutableFile(atPath: helper.path) else {
            throw Problem("The Finder component is missing. Reinstall NTFS Writer.")
        }
        let base = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                 appropriateFor: nil, create: true)
            .appendingPathComponent("NTFS Writer/Volumes", isDirectory: true)
        try files.createDirectory(at: base, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let session = base.appendingPathComponent(UUID().uuidString)
        let parent = session.appendingPathComponent("NTFS Writer", isDirectory: true)
        let requested = parent.appendingPathComponent(label, isDirectory: true)
        try files.createDirectory(at: session, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { _ = rmdir(session.path) }
        try files.createDirectory(at: parent, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        // Never recursively remove a mount directory, even after an error.
        defer {
            _ = chmod(parent.path, 0o700)
            _ = rmdir(requested.path)
            _ = rmdir(parent.path)
        }
        try files.createDirectory(at: requested, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        // Finder can show the local enclosing folder, but pastes must go
        // into the volume itself, never into this local directory.
        guard chmod(parent.path, 0o500) == 0 else { throw POSIXError(.EACCES) }
        // Foundation presents /private/var as /var. The kernel mount table
        // always contains the real path, which must match byte for byte.
        guard let canonical = realpath(requested.path, nil) else { throw POSIXError(.ENOENT) }
        let point = URL(fileURLWithPath: String(cString: canonical), isDirectory: true)
        free(canonical)
        let (_, restored) = try drive.exclusive(allowPrompt: !drive.image, restore: test) { fd in
            if test { try prepareTestImage(fd) }
            let worker = Process()
            worker.executableURL = helper
            worker.arguments = [point.path, label, "/dev/\(drive.bsd)"]
            worker.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
                                  "TMPDIR": files.temporaryDirectory.path, "LANG": "en_US.UTF-8"]
            if test { worker.environment?["NW_PRIVATE_TEST"] = "1" }
            worker.standardInput = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
            worker.standardOutput = FileHandle.nullDevice
            try worker.run()
            var activated = false
            var failure: Error?
            while worker.isRunning {
                if nw_finder_mounted(point.path) {
                    activated = true
                    do { try ready(point) } catch { failure = error }
                    if test || failure != nil {
                        for _ in 0..<40 {
                            if nw_eject_finder(point.path) || !nw_finder_mounted(point.path) { break }
                            Thread.sleep(forTimeInterval: 0.25)
                        }
                    }
                    break
                }
                Thread.sleep(forTimeInterval: 0.12)
            }
            worker.waitUntilExit()
            if let failure { throw failure }
            guard nw_identity(drive.bsd) == drive.id else { throw Problem("The drive was disconnected.") }
            guard worker.terminationReason == .exit else { throw Problem("The Finder component stopped. Check the drive before using it again.") }
            switch Int(worker.terminationStatus) {
            case 0 where activated: return
            case 30 + NW_FORMAT, 30 + NW_UNSAFE: throw Problem("Writing is unavailable. Check this disk in Windows and shut Windows down completely.")
            case 42: throw Problem("Couldn’t finish syncing the drive. Check it in Windows before the next transfer.")
            default: throw Problem("Couldn’t mount the drive in Finder. Close open files and try again.")
            }
        }
        return restored
    }
}

// An attachment is tried only once, including after cancellation or a refusal.
// A new IOKit registry ID on reconnect allows a new attempt.
struct FinderPolicy {
    private var attempted = Set<UInt64>()

    mutating func select(_ drives: [Volume], remembered: Set<String>, active: Set<String> = []) -> [Volume] {
        drives.filter { drive in
            guard let key = drive.recognitionKey, remembered.contains(key), !active.contains(key),
                  drives.filter({ $0.recognitionKey == key }).count == 1 else { return false }
            return attempted.insert(drive.id).inserted
        }
    }

    mutating func mark(_ drive: Volume) { attempted.insert(drive.id) }
}
