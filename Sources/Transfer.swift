// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation
import CryptoKit

struct Transfer {
    struct Entry {
        let source: URL
        let relative: String
        let parent: String
        let name: String
        let folder: Bool
        let size: Int64
        let device: dev_t
        let inode: ino_t
        let modified: timespec

        func matches(_ status: stat) -> Bool {
            status.st_dev == device && status.st_ino == inode && status.st_size == size &&
            status.st_mtimespec.tv_sec == modified.tv_sec && status.st_mtimespec.tv_nsec == modified.tv_nsec
        }
    }

    struct Status {
        let label: String
        let fraction: Double
    }
    typealias Update = (Status) -> Void

    let folder: String
    private(set) var entries: [Entry] = []
    private(set) var bytes: Int64 = 0
    private var names = Set<String>()

    static func validateFolder(_ folder: String) throws {
        try validate(folder)
        let reserved = ["HIBERFIL.SYS", "PAGEFILE.SYS", "SWAPFILE.SYS", "SYSTEM VOLUME INFORMATION", "RECYCLER"]
        if folder.hasPrefix("$") || reserved.contains(folder.uppercased()) {
            throw Problem("Windows reserves this name. Choose a different folder name.")
        }
    }

    static func defaultName() -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return localized("Transfer") + " " + format.string(from: Date())
    }

    static func validate(_ name: String) throws {
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters)
        let stem = name.components(separatedBy: ".")[0].trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.utf16.count <= 255,
              !name.hasSuffix(" "), !name.hasSuffix("."),
              name.rangeOfCharacter(from: forbidden) == nil,
              stem.range(of: #"^(CON|PRN|AUX|NUL|COM[0-9¹²³]|LPT[0-9¹²³])$"#,
                         options: [.caseInsensitive, .regularExpression]) == nil else {
            throw Problem("“\(name)” is incompatible with Windows. Rename this item.")
        }
    }

    init(sources: [URL], folder: String, volume: Volume) throws {
        guard !sources.isEmpty else { throw Problem("Add at least one item.") }
        self.folder = folder.precomposedStringWithCanonicalMapping
        try Self.validateFolder(self.folder)
        var destination = stat()
        guard lstat(volume.mount.path, &destination) == 0,
              nw_identity(volume.bsd) == volume.id else { throw Problem("The drive was disconnected.") }
        // Avoid unmounting a drive or requesting authorization for a known conflict.
        if FileManager.default.fileExists(atPath: volume.mount.appendingPathComponent(self.folder).path) {
            throw Problem("“\(self.folder)” already exists. Choose a different name. No existing files were replaced.")
        }
        for url in sources {
            try add(url, parent: "", excluding: destination.st_dev, sourceDevice: nil)
        }
        guard bytes <= volume.free else { throw Problem("There isn’t enough space on “\(volume.name)”.") }
    }

    private mutating func add(_ source: URL, parent: String, excluding: dev_t, sourceDevice: dev_t?) throws {
        let name = source.lastPathComponent.precomposedStringWithCanonicalMapping
        try Self.validate(name)
        let relative = parent.isEmpty ? name : parent + "/" + name
        guard relative.utf8.count + folder.utf8.count < 960 else {
            throw Problem("The path to “\(name)” is too long. Shorten a folder name and try again.")
        }
        guard names.insert(relative.uppercased()).inserted else {
            throw Problem("Two items have the same name on Windows (“\(relative)”). Rename one of them.")
        }
        var status = stat()
        guard source.isFileURL, lstat(source.path, &status) == 0, status.st_dev != excluding,
              sourceDevice == nil || status.st_dev == sourceDevice else {
            throw Problem("“\(name)” is inaccessible or already on the destination drive.")
        }
        let kind = status.st_mode & S_IFMT
        guard kind == S_IFDIR || kind == S_IFREG else {
            throw Problem("“\(name)” is a symbolic link or special file. Only regular files and folders are supported.")
        }
        let directory = kind == S_IFDIR
        entries.append(Entry(source: source, relative: relative, parent: parent, name: name, folder: directory,
                             size: status.st_size, device: status.st_dev, inode: status.st_ino, modified: status.st_mtimespec))
        if directory {
            let children = try FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)
            for child in children where child.lastPathComponent != ".DS_Store" {
                try add(child, parent: relative, excluding: excluding, sourceDevice: status.st_dev)
            }
        } else {
            guard access(source.path, R_OK) == 0, status.st_size >= 0, bytes <= Int64.max - status.st_size else {
                throw Problem("Couldn’t read “\(name)”.")
            }
            bytes += status.st_size
        }
    }

    private func check(_ status: Int32, name: String) throws {
        switch Int(status) {
        case NW_OK: return
        case NW_FORMAT: throw Problem("Couldn’t read this NTFS volume. Check the drive in Windows.")
        case NW_UNSAFE: throw Problem("This drive isn’t ready for writing. Check it in Windows, fully shut down Windows and reconnect the drive.")
        case NW_SPACE: throw Problem("The drive needs more free space to finish this transfer.")
        case NW_CONFLICT: throw Problem("“\(name)” already exists. Choose a different name. No existing files were replaced.")
        case NW_INVALID: throw Problem("NTFS rejected the name “\(name)”.")
        default: throw Problem("Couldn’t write “\(name)”. Check the drive before trying again.")
        }
    }

    // Caller must hold the exclusive claim until the writer has closed.
    func write(to fd: Int32, update: Update) throws -> [String: SHA256.Digest] {
        var writer: OpaquePointer?
        let status = nw_begin(fd, UInt64(bytes), UInt64(entries.count + 1), &writer)
        try check(status, name: folder)
        guard let writer else { throw Problem("The drive is unavailable.") }
        var hashes = [String: SHA256.Digest]()
        var folders = [String: UInt64]()
        var copied: Int64 = 0
        var created = false
        do {
            var root: UInt64 = 0
            try check(nw_create(writer, 0, folder, true, &root), name: folder)
            created = true
            folders[""] = root
            for entry in entries {
                guard let parent = folders[entry.parent] else { throw Problem("Couldn’t find the parent folder.") }
                var id: UInt64 = 0
                if entry.folder {
                    try check(nw_create(writer, parent, entry.name, true, &id), name: entry.name)
                    folders[entry.relative] = id
                    continue
                }
                let input = open(entry.source.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
                guard input >= 0 else { throw Problem("Couldn’t open “\(entry.name)”.") }
                let file = FileHandle(fileDescriptor: input, closeOnDealloc: true)
                defer { try? file.close() }
                var metadata = stat()
                let changed = Problem("“\(entry.name)” changed during the transfer. Close the file and try again.")
                guard fstat(input, &metadata) == 0, entry.matches(metadata) else { throw changed }
                try check(nw_create(writer, parent, entry.name, false, &id), name: entry.name)
                var digest = SHA256()
                var remaining = entry.size
                while remaining > 0 {
                    let limit = Int(min(remaining, 1024 * 1024))
                    guard let data = try file.read(upToCount: limit), !data.isEmpty else { throw changed }
                    try check(data.withUnsafeBytes { nw_write(writer, $0.baseAddress, $0.count) }, name: entry.name)
                    digest.update(data: data)
                    copied += Int64(data.count)
                    remaining -= Int64(data.count)
                    update(Status(label: localized("Copying \(entry.name)"), fraction: 0.05 + ratio(copied) * 0.68))
                }
                guard fstat(input, &metadata) == 0, entry.matches(metadata) else { throw changed }
                try check(nw_finish_file(writer), name: entry.name)
                hashes[entry.relative] = digest.finalize()
            }
        } catch {
            let closed = nw_end(writer)
            if closed != 0 { throw Problem("Couldn’t finish syncing the drive. Check it in Windows before the next transfer.") }
            if created { throw Problem("\(error.localizedDescription) The folder “\(folder)” may be incomplete.") }
            throw error
        }
        update(Status(label: localized("Syncing the drive…"), fraction: 0.74))
        try check(nw_end(writer), name: folder)
        return hashes
    }

    private func ratio(_ amount: Int64) -> Double { Double(amount) / Double(max(bytes, 1)) }

    func run(on volume: Volume, allowPrompt: Bool = true, update: Update) throws -> URL {
        update(Status(label: localized("Preparing the drive…"), fraction: 0.03))
        let (hashes, restored) = try volume.access(allowPrompt: allowPrompt) { fd in
            try write(to: fd, update: update)
        }
        let output = restored.mount.appendingPathComponent(folder, isDirectory: true)
        update(Status(label: localized("Verifying files…"), fraction: 0.75))
        var verified: Int64 = 0
        for entry in entries {
            let target = output.appendingPathComponent(entry.relative)
            var info = stat()
            let invalid = Problem("Couldn’t verify “\(entry.name)”. Keep the original files.")
            guard lstat(target.path, &info) == 0 else { throw invalid }
            if entry.folder {
                guard info.st_mode & S_IFMT == S_IFDIR else { throw invalid }
                continue
            }
            guard info.st_mode & S_IFMT == S_IFREG, info.st_size == entry.size else { throw invalid }
            let file = try FileHandle(forReadingFrom: target)
            defer { try? file.close() }
            var digest = SHA256()
            while let data = try file.read(upToCount: 1024 * 1024), !data.isEmpty {
                digest.update(data: data)
                verified += Int64(data.count)
                update(Status(label: localized("Verifying \(entry.name)"), fraction: 0.75 + ratio(verified) * 0.25))
            }
            guard hashes[entry.relative] == digest.finalize() else { throw invalid }
        }
        return output
    }
}
