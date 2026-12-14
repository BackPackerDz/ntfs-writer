// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

@main
struct FinderIntegration {
    static func main() {
        do { try run() }
        catch {
            FileHandle.standardError.write(Data("Finder test failed — \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    static func run() throws {
        let args = CommandLine.arguments
        guard args.count == 4, args[2].hasPrefix("NWTEST"),
              let disk = Volume.list().first(where: {
                $0.bsd == args[1] && $0.image && $0.name == args[2] && $0.capacity < 140_000_000
              }), let key = disk.recognitionKey else { throw Problem("Test image not found.") }
        var policy = FinderPolicy()
        precondition(policy.select([disk], remembered: []).isEmpty)
        precondition(policy.select([disk], remembered: [key], active: [key]).isEmpty)
        precondition(policy.select([disk,disk], remembered: [key]).isEmpty)
        precondition(policy.select([disk], remembered: [key]) == [disk])
        precondition(policy.select([disk], remembered: [key]).isEmpty)
        var bytes = Data((0..<(12 * 1024 * 1024 + 33)).map { UInt8($0 % 251) })
        let title = "Voyage à Alger"
        let name = "Fichier مرحبا.bin"
        let mount = FinderMount(disk, helper: URL(fileURLWithPath: args[3]))
        let restored = try mount.run(test: true) { point in
            print("Finder mount ready", point.path)
            let folder = point.appendingPathComponent(title)
            let fm = FileManager.default
            try fm.createDirectory(at: folder, withIntermediateDirectories: false)
            let item = folder.appendingPathComponent("Draft.bin")
            try bytes.write(to: item)
            let renamed = folder.appendingPathComponent(name)
            try fm.moveItem(at: item, to: renamed)
            let edit = try FileHandle(forWritingTo: renamed)
            try edit.seek(toOffset: 1023)
            let patch = Data("A saved change".utf8)
            try edit.write(contentsOf: patch)
            try edit.synchronize()
            try edit.close()
            bytes.replaceSubrange(1023..<(1023 + patch.count), with: patch)
            let copy = folder.appendingPathComponent("DeleteMe.bin")
            try Data("temporary".utf8).write(to: copy)
            try fm.removeItem(at: copy)
            let listed = try fm.contentsOfDirectory(atPath: folder.path)
            guard listed.contains(name), !listed.contains("DeleteMe.bin"),
                  try Data(contentsOf: renamed) == bytes else { throw Problem("Wrong contents during mount.") }
        }
        guard let restored, restored.recognitionKey == key,
              nw_read_only_ntfs(restored.mount.path),
              try Data(contentsOf: restored.mount.appendingPathComponent(title).appendingPathComponent(name)) == bytes
              else { throw Problem("Readback from original NTFS mount failed.") }
        guard !FileManager.default.fileExists(atPath: restored.mount.appendingPathComponent(title)
                .appendingPathComponent("DeleteMe.bin").path) else { throw Problem("A deletion did not persist.") }
        print("Verified \(bytes.count) bytes after eject and Apple NTFS remount. Edit, rename, delete, case, Unicode and automatic selection passed.")
        // Simulate a worker refusing activation. The original read-only drive
        // should come back, with the edits from the first session intact.
        let broken = FinderMount(restored, helper: URL(fileURLWithPath: "/usr/bin/false"))
        do {
            try broken.run { _ in preconditionFailure("Refused worker unexpectedly mounted") }
            throw Problem("Worker failure not reported.")
        } catch let failure as Problem {
            guard failure.message == localized("Couldn’t mount the drive in Finder. Close open files and try again.") else { throw failure }
        }
        guard let recovered = Volume.list().first(where: { $0.id == disk.id }),
              nw_read_only_ntfs(recovered.mount.path),
              try Data(contentsOf: recovered.mount.appendingPathComponent(title).appendingPathComponent(name)) == bytes
              else { throw Problem("Read-only recovery failed.") }
        print("Refused worker restored the same volume read-only.")
    }
}
