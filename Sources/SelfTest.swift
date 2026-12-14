// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

enum SelfTest {
    private static func hdiutil(_ arguments: [String]) throws -> Data {
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
        tool.arguments = arguments
        let pipe = Pipe()
        tool.standardOutput = pipe
        tool.standardError = FileHandle.nullDevice
        try tool.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        tool.waitUntilExit()
        guard tool.terminationStatus == 0 else {
            throw Problem("macOS couldn’t manage the test image. Check the free space on this Mac.")
        }
        return data
    }

    static func run(finder: Bool, update: Transfer.Update) throws {
        update(.init(label: localized("Creating the test drive…"), fraction: 0.01))
        let files = FileManager.default
        let dir = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        var attached = false
        defer { if !attached { try? files.removeItem(at: dir) } }
        let image = dir.appendingPathComponent("Essai.img")
        let sample = dir.appendingPathComponent("Hello.txt")
        let original = Data("Hello! NTFS Writer copied this file to an NTFS volume.\n".utf8)
        try original.write(to: sample)
        guard let resource = Bundle.main.url(forResource: "Essai", withExtension: "lzfse") else {
            throw Problem("The test image is missing. Reinstall NTFS Writer.")
        }
        let template = try (Data(contentsOf: resource) as NSData).decompressed(using: .lzfse)
        try template.write(to: image, options: .withoutOverwriting)
        let response = try hdiutil(["attach", "-plist", "-nobrowse", "-noautoopen",
                                    "-imagekey", "diskimage-class=CRawDiskImage", image.path])
        attached = true
        let plist = try PropertyListSerialization.propertyList(from: response, format: nil) as? [String: Any]
        guard let nodes = plist?["system-entities"] as? [[String: Any]], nodes.count == 1,
              let node = nodes.first, let path = node["dev-entry"] as? String,
              path.range(of: #"^/dev/disk[0-9]+$"#, options: .regularExpression) != nil else {
            throw Problem("Couldn’t identify the virtual drive. Eject “NTFS Test” in Finder.")
        }
        let bsd = String(path.dropFirst(5))
        let identity = nw_identity(bsd)
        let result = Result<Void, Error> {
            guard let destination = Volume.list().first(where: { $0.id == identity && $0.bsd == bsd && $0.image }),
                  destination.capacity < 70_000_000 else {
                throw Problem("macOS couldn’t open the test drive in read-only mode.")
            }
            if finder {
                update(.init(label: localized("Enabling writing…"), fraction: 0.15))
                let folder = "Test"
                let restored = try FinderMount(destination).run(test: true) { point in
                    update(.init(label: localized("Writing a sample file…"), fraction: 0.50))
                    // Match the integration test. A metadata-preserving copyfile
                    // on a newly created local NFS mount can block macOS.
                    let output = point.appendingPathComponent(folder, isDirectory: true)
                    try files.createDirectory(at: output, withIntermediateDirectories: false)
                    try original.write(to: output.appendingPathComponent(sample.lastPathComponent))
                    update(.init(label: localized("Verifying files…"), fraction: 0.75))
                }
                guard let restored,
                      try Data(contentsOf: restored.mount.appendingPathComponent(folder)
                        .appendingPathComponent(sample.lastPathComponent)) == original else {
                    throw Problem("The test copy didn’t match its original.")
                }
                return
            }
            let transfer = try Transfer(sources: [sample], folder: "Test", volume: destination)
            let output = try transfer.run(on: destination, allowPrompt: false, update: update)
            guard try Data(contentsOf: output.appendingPathComponent(sample.lastPathComponent)) == original else {
                throw Problem("The test copy didn’t match its original.")
            }
        }
        if identity != 0 && nw_identity(bsd) == identity {
            _ = try hdiutil(["detach", path])
            attached = false
        } else {
            throw Problem("The virtual drive disconnected during the test.")
        }
        try result.get()
    }
}
