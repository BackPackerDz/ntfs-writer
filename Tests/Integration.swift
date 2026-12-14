// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

@main
struct Integration {
    static func main() {
        do { try exercise() }
        catch {
            FileHandle.standardError.write(Data("FAIL — \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    static func expectRefusal(_ part: String, operation: () throws -> Void) throws {
        do { try operation() }
        catch where error.localizedDescription.contains(part) {
            print("Expected refusal —", error.localizedDescription)
            return
        }
        throw Problem("Unexpected success (\(part))")
    }

    static func exercise() throws {
        let args = CommandLine.arguments
        guard args.count == 3, args[2].hasPrefix("NWTEST"),
              let target = Volume.list().first(where: {
                  $0.image && $0.bsd == args[1] && $0.name == args[2] && $0.capacity < 140_000_000
              }) else { throw Problem("Test image not found.") }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let folder = temp.appendingPathComponent("Photos d’été")
        let empty = folder.appendingPathComponent("Dossier vide")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let file = folder.appendingPathComponent("مرحبا 2026.txt")
        let sample = Data("Un test écrit depuis macOS. 🌍".utf8)
        try sample.write(to: file)
        let large = temp.appendingPathComponent("Échantillon.bin")
        let buffer = Data((0..<251).map(UInt8.init))
        var content = Data()
        for _ in 0..<43001 { content.append(buffer) }
        try content.write(to: large)
        try Data().write(to: folder.appendingPathComponent("Vide.txt"))
        for n in 0..<75 {
            try Data("Entrée \(n)".utf8).write(to: folder.appendingPathComponent("Note \(n).txt"))
        }
        try expectRefusal("incompatible") { try Transfer.validate("AUX.txt") }
        try expectRefusal("incompatible") { try Transfer.validate("a:b") }
        try expectRefusal("same name") {
            _ = try Transfer(sources: [large, large], folder: "Test", volume: target)
        }
        let link = temp.appendingPathComponent("Lien")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: large)
        try expectRefusal("symbolic link") {
            _ = try Transfer(sources: [link], folder: "Test", volume: target)
        }
        try expectRefusal("destination") {
            _ = try Transfer(sources: [target.mount], folder: "Test", volume: target)
        }
        try expectRefusal("reserves") {
            try Transfer.validateFolder("HiBeRfIl.SyS")
        }
        let transfer = try Transfer(sources: [folder, large], folder: "Mes essais", volume: target)
        var progress = 0.0
        let output = try transfer.run(on: target, allowPrompt: false) { status in
            precondition(status.fraction >= progress && status.fraction <= 1)
            progress = status.fraction
        }
        guard progress == 1, try Data(contentsOf: output.appendingPathComponent(large.lastPathComponent)) == content,
              try Data(contentsOf: output.appendingPathComponent("Photos d’été/مرحبا 2026.txt")) == sample else {
            throw Problem("Byte comparison failed")
        }
        print("Verified via macOS — \(transfer.entries.count) entries, \(transfer.bytes) bytes")
        try expectRefusal("already exists") {
            let duplicate = try Transfer(sources: [file], folder: "MES ESSAIS", volume: target)
            _ = try duplicate.run(on: target, allowPrompt: false) { _ in }
        }
        guard try Data(contentsOf: output.appendingPathComponent(large.lastPathComponent)) == content else {
            throw Problem("Existing files changed")
        }
        print("Volume remounted with original data intact.")
    }
}
