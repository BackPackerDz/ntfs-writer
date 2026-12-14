// SPDX-License-Identifier: GPL-2.0-or-later
import AppKit
import ServiceManagement

struct FinderSession: Identifiable {
    let drive: Volume
    var point: URL?
    var ejecting = false
    var id: UInt64 { drive.id }
}

@MainActor
extension CopyModel {
    static let trustKey = "finder.remembered.v1"

    func forget(_ key: String) {
        remembered.removeValue(forKey: key)
        UserDefaults.standard.set(remembered, forKey: Self.trustKey)
    }

    func activate(_ drive: Volume, remember: Bool) {
        guard !busy, !sessions.contains(where: { $0.id == drive.id }),
              volumes.contains(where: { $0.id == drive.id }) else { return }
        finderPolicy.mark(drive)
        sessions.append(FinderSession(drive: drive))
        volumes.removeAll { $0.id == drive.id }
        if selected == drive.id { selected = nil }
        finderNote = nil
        testPassed = false
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result {
                try FinderMount(drive).run { url in
                    DispatchQueue.main.async {
                        guard let i = self.sessions.firstIndex(where: { $0.id == drive.id }) else { return }
                        self.sessions[i].point = url
                        if remember, let key = drive.recognitionKey {
                            self.remembered[key] = drive.name
                            UserDefaults.standard.set(self.remembered, forKey: Self.trustKey)
                        }
                    }
                }
            }
            DispatchQueue.main.async {
                self.sessions.removeAll { $0.id == drive.id }
                switch result {
                case .success:
                    self.finderNote = localized("“\(drive.name)” was ejected. Writing has finished.")
                case .failure(let error):
                    self.issue = "\(drive.name)\n\(error.localizedDescription)"
                    self.finderMode = true
                }
                self.refresh()
            }
        }
    }

    func eject(_ session: FinderSession) {
        guard let point = session.point, !session.ejecting,
              let index = sessions.firstIndex(where: { $0.id == session.id }) else { return }
        sessions[index].ejecting = true
        DispatchQueue.global(qos: .userInitiated).async {
            if !nw_eject_finder(point.path) && nw_finder_mounted(point.path) {
                DispatchQueue.main.async {
                    guard let index = self.sessions.firstIndex(where: { $0.id == session.id }) else { return }
                    self.sessions[index].ejecting = false
                    self.issue = localized("“\(session.drive.name)” is busy. Close any files open on it and try again.")
                }
            }
        }
    }

    func changeLoginItem(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled { try service.register() } else { try service.unregister() }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            issue = localized("Move NTFS Writer to Applications and check Login Items in System Settings.")
        }
        startsAtLogin = service.status == .enabled
    }
}
