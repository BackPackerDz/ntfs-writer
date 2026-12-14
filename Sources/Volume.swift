// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

struct Problem: LocalizedError {
    let message: String
    init(_ message: String.LocalizationValue) { self.message = localized(message) }
    var errorDescription: String? { message }
}

struct Volume: Identifiable, Equatable {
    let id: UInt64
    let bsd: String
    let name: String
    let mount: URL
    let capacity: Int64
    let free: Int64
    let image: Bool
    let recognitionKey: String?

    private static func diskutil(_ arguments: [String]) throws -> Data {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
        task.arguments = arguments
        let output = Pipe()
        task.standardOutput = output
        task.standardError = FileHandle.nullDevice
        try task.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        if task.terminationStatus != 0 { throw Problem("The drive is busy or unavailable.") }
        return data
    }

    static func inspect(_ url: URL) -> Volume? {
        guard nw_read_only_ntfs(url.path),
              let data = try? diskutil(["info", "-plist", url.path]),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let bsd = info["DeviceIdentifier"] as? String,
              bsd.range(of: #"^disk[0-9]+(s[0-9]+)?$"#, options: .regularExpression) != nil,
              info["DeviceNode"] as? String == "/dev/\(bsd)",
              info["MountPoint"] as? String == url.path,
              info["FilesystemType"] as? String == "ntfs",
              info["Internal"] as? Bool == false,
              info["WritableMedia"] as? Bool == true,
              info["WritableVolume"] as? Bool == false,
              let size = info["TotalSize"] as? Int64, size > 0,
              let free = info["FreeSpace"] as? Int64, free >= 0,
              info["VirtualOrPhysical"] as? String == "Physical" || info["BusProtocol"] as? String == "Disk Image"
        else { return nil }
        let id = nw_identity(bsd)
        guard id != 0 else { return nil }
        let image = info["BusProtocol"] as? String == "Disk Image"
        let uuid = (info["DiskUUID"] as? String ?? info["VolumeUUID"] as? String)
            .flatMap { UUID(uuidString: $0)?.uuidString }
        let serial = nw_volume_serial(bsd, id)
        let stableID = serial == 0 ? uuid : String(serial, radix: 16)
        let key = stableID.map { "\(image ? "image" : "physical")-\(size)-\($0)" }
        return Volume(id: id, bsd: bsd, name: url.lastPathComponent, mount: url,
                      capacity: size, free: free, image: image, recognitionKey: key)
    }

    static func list() -> [Volume] {
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil) ?? []
        return urls.filter { $0.path.hasPrefix("/Volumes/") }.compactMap(inspect)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    // Disk Arbitration owns the claim until the last descriptor is closed.
    // A completed Finder session was ejected. A verified copy, test or failed
    // activation needs the original read-only mount back.
    func exclusive<T>(allowPrompt: Bool, restore: Bool,
                      _ operation: (Int32) throws -> T) throws -> (T, Volume?) {
        guard let now = Self.inspect(mount), now.id == id, now.bsd == bsd,
              now.capacity == capacity, now.recognitionKey == recognitionKey else { throw Problem("The drive changed. Select it again.") }
        do { _ = try Self.diskutil(["unmount", mount.path]) }
        catch { throw Problem("“\(name)” is busy. Close any files open on it and try again.") }

        let result: Result<T, Error> = Result {
            guard let claim = nw_claim(bsd, id) else {
                throw Problem("Couldn’t get exclusive access. Close other apps using the drive and try again.")
            }
            defer { nw_release(claim) }
            let fd = nw_open(claim, allowPrompt)
            guard fd >= 0 else { throw Problem("Drive access was denied or canceled. Check your macOS permissions.") }
            defer { close(fd) }
            return try operation(fd)
        }

        if !restore, case .success(let value) = result { return (value, nil) }
        let restored: Volume?
        if nw_identity(bsd) == id {
            _ = try? Self.diskutil(["mount", "readOnly", bsd])
            restored = Self.list().first { $0.id == id && $0.bsd == bsd }
        } else {
            restored = nil
        }
        guard let restored else {
            let cause: String
            switch result {
            case .success: cause = localized("The copy hasn’t been verified yet.")
            case .failure(let error): cause = error.localizedDescription
            }
            throw Problem("\(cause) The drive is no longer visible. Check it in Disk Utility.")
        }
        return (try result.get(), restored)
    }

    func access<T>(allowPrompt: Bool, _ operation: (Int32) throws -> T) throws -> (T, Volume) {
        let (value, volume) = try exclusive(allowPrompt: allowPrompt, restore: true, operation)
        guard let volume else { throw Problem("The drive was disconnected.") }
        return (value, volume)
    }
}
