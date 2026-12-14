// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI
import ServiceManagement

private func revealDrive(_ url: URL) {
    // On macOS 26 asking Launch Services to open the NFS root itself can
    // block while issuing a sandbox extension. Show the enclosing read-only
    // local directory containing just the volume, as a double-click target.
    guard nw_finder_mounted(url.path) else { return }
    NSWorkspace.shared.open(url.deletingLastPathComponent(), configuration: NSWorkspace.OpenConfiguration()) { _, error in
        if error != nil { DispatchQueue.main.async { NSSound.beep() } }
    }
}

struct FinderMenu: View {
    @ObservedObject var model: CopyModel
    @Environment(\.openWindow) var openWindow
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system

    var body: some View {
        Group {
            Button(localized("Open NTFS Writer")) {
                openWindow(id: "copy")
                NSApp.activate(ignoringOtherApps: true)
            }
            if let issue = model.issue { Text(issue) }
            if !model.sessions.isEmpty { Divider() }
            ForEach(model.sessions) { session in
                Button(session.drive.name) {
                    if let point = session.point { revealDrive(point) }
                }.disabled(session.point == nil || session.ejecting)
                Button(localized("Eject “\(session.drive.name)”")) { model.eject(session) }
                    .disabled(session.point == nil || session.ejecting)
            }
            Divider()
            Button(localized("Quit NTFS Writer")) { NSApp.terminate(nil) }.keyboardShortcut("q")
        }.id(language)
    }
}

struct FinderPanel: View {
    @ObservedObject var model: CopyModel
    @State private var pending: Volume?
    @State private var settings = false
    @Environment(\.colorScheme) private var scheme
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system
    private var empty: Bool { model.volumes.isEmpty && model.sessions.isEmpty }
    private var paper: Color { scheme == .dark ? Color(white: 0.16) : .white }

    var body: some View {
        VStack(spacing: 16) {
            if model.busy || empty {
                VStack(spacing: 11) {
                    if let status = model.status {
                        ProgressView().controlSize(.large)
                        Text(status.label).font(.headline)
                        Text(localized("Testing on a temporary NTFS drive")).foregroundStyle(.secondary)
                    } else {
                        Image(systemName: model.testPassed ? "checkmark.circle.fill" : "externaldrive.badge.plus")
                            .font(.system(size: 52, weight: .medium)).symbolRenderingMode(.hierarchical)
                            .foregroundStyle(model.testPassed ? Color.green : Color.blue)
                        Text(model.testPassed ? localized("Finder test passed") : localized("Connect an NTFS drive"))
                            .font(.system(size: 20, weight: .semibold))
                        Text(model.testPassed ? localized("Your Mac wrote a file and read it back after ejecting.")
                             : localized("Enable writing once per drive. Next time, just plug it in and paste your files in Finder."))
                        .multilineTextAlignment(.center).foregroundStyle(.secondary)
                        .frame(maxWidth: 370).fixedSize(horizontal: false, vertical: true)
                    }
                }.frame(maxWidth: .infinity, minHeight: 192).padding(.vertical, 8)
                    .background(paper, in: RoundedRectangle(cornerRadius: 16))
            } else {
                ScrollView {
                    VStack(spacing: 9) {
                        ForEach(model.sessions) { session in driveRow(session.drive, session) }
                        ForEach(model.volumes) { drive in driveRow(drive, nil) }
                    }
                }.frame(height: CGFloat(min(model.sessions.count + model.volumes.count, 3)) * 115 - 9)
                if model.sessions.contains(where: { $0.point != nil }) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(localized("Double-click the drive in Finder. You can also find it with ⇧⌘C."))
                            .fontWeight(.medium)
                        Text(localized("Eject the drive when you’re done. Wait for writing to finish before unplugging."))
                            .foregroundStyle(.secondary)
                    }.font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let note = model.finderNote {
                Label(note, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
            HStack(spacing: 12) {
                Button { settings.toggle() } label: {
                    Label(localized("Automatic access"), systemImage: "gearshape")
                }.buttonStyle(.plain).foregroundStyle(.secondary)
                .popover(isPresented: $settings) { options }
                Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).disabled(model.scanning)
                    .accessibilityLabel(localized("Refresh"))
                Spacer()
                if empty {
                    Button { model.start(test: true) } label: {
                        Label(model.testPassed ? localized("Run test again") : localized("Test Finder access"),
                              systemImage: "play.circle.fill").fontWeight(.semibold)
                    }.controlSize(.large).buttonStyle(.borderedProminent)
                } else {
                    Text(localized("Local to this Mac")).foregroundStyle(.secondary)
                }
            }.frame(height: 36).disabled(model.busy)
        }
        .confirmationDialog(localized("Enable writing on “\(pending?.name ?? "")”?"),
            isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
            titleVisibility: .visible, presenting: pending) { drive in
            if drive.recognitionKey != nil {
                Button(localized("Enable and remember")) { model.activate(drive, remember: true) }
            }
            Button(localized("Enable once")) { model.activate(drive, remember: false) }
            Button(localized("Cancel"), role: .cancel) { }
        } message: { drive in
            Text(localized("Deletions in Finder may bypass the Trash. Use a backed-up drive and close open files. macOS may ask for permission.") +
                (drive.recognitionKey == nil ? "" : "\n\n" + localized("Remembering this drive turns on writing whenever you connect it while NTFS Writer is running.")))
        }
    }

    private func driveRow(_ drive: Volume, _ session: FinderSession?) -> some View {
        HStack(spacing: 14) {
            Image(systemName: session?.point == nil ? "externaldrive.fill" : "externaldrive.fill.badge.checkmark")
                .font(.system(size: 33)).foregroundStyle(session?.point == nil ? Color.blue : Color.green)
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: drive.name).font(.headline).lineLimit(1).truncationMode(.middle)
                if let session {
                    Text(session.ejecting ? localized("Finishing writes…") :
                            session.point == nil ? localized("Enabling writing…") : localized("Read & write in Finder"))
                        .foregroundStyle(session.point == nil ? Color.secondary : .green)
                } else {
                    Text(localized("Read-only") + "  ·  " + (drive.image ? localized("Disk image") : "NTFS"))
                        .foregroundStyle(.secondary)
                }
                Text(verbatim: drive.bsd + "  ·  " + ByteCountFormatStyle(style: .file)
                    .locale(Locale(identifier: language.code)).format(drive.capacity))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let session {
                if let url = session.point, !session.ejecting {
                    Button(localized("Show in Finder")) { revealDrive(url) }.controlSize(.large)
                    Button { model.eject(session) } label: { Image(systemName: "eject.fill") }
                        .buttonStyle(.plain).help(localized("Eject")).accessibilityLabel(localized("Eject"))
                } else { ProgressView().controlSize(.small) }
            } else {
                Button(localized("Enable writing")) { pending = drive }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            }
        }.padding(18).frame(minHeight: 104)
        .background(paper, in: RoundedRectangle(cornerRadius: 16))
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(localized("Automatic access")).font(.headline)
            Toggle(localized("Open at login"), isOn: Binding(get: { model.startsAtLogin },
                                                              set: { model.changeLoginItem($0) }))
                .toggleStyle(.switch)
            Text(localized("Closing the window keeps NTFS Writer in the menu bar. Quit to stop watching for drives."))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
            Text(localized("Remembered drives")).fontWeight(.semibold)
            if model.remembered.isEmpty {
                Text(localized("No drives remembered yet.")).foregroundStyle(.secondary)
            } else {
                ForEach(model.remembered.keys.sorted(), id: \.self) { key in
                    HStack {
                        Text(verbatim: model.remembered[key] ?? "").lineLimit(1)
                        Spacer()
                        Button(localized("Forget")) { model.forget(key) }
                    }
                }
            }
        }.padding(20).frame(width: 330)
        .onAppear { model.startsAtLogin = SMAppService.mainApp.status == .enabled }
    }
}
