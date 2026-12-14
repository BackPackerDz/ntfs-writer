// SPDX-License-Identifier: GPL-2.0-or-later
import SwiftUI
import AppKit
import ServiceManagement

#if !PREVIEW
@main
struct WriterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        Window("NTFS Writer", id: "copy") {
            CopyView(model: delegate.model)
                .onAppear { NSApp.activate(ignoringOtherApps: true) }
        }
        .windowResizability(.contentSize)
        .windowStyle(.hiddenTitleBar)
        .commands { CommandGroup(replacing: .newItem) { } }
        MenuBarExtra("NTFS Writer", systemImage: "externaldrive.badge.checkmark") {
            FinderMenu(model: delegate.model)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = CopyModel()
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if !model.sessions.isEmpty {
            let alert = NSAlert()
            alert.messageText = localized("Eject your drives first")
            alert.informativeText = localized("Wait for copies to finish, then eject the writable drives in Finder or the menu bar before quitting.")
            alert.runModal()
            return .terminateCancel
        }
        if model.busy {
            NSSound.beep()
            sender.windows.first?.makeKeyAndOrderFront(nil)
            return .terminateCancel
        }
        return .terminateNow
    }
}

#endif

@MainActor
final class CopyModel: ObservableObject {
    @Published var finderMode = true
    @Published var sessions: [FinderSession] = []
    @Published var finderNote: String?
    @Published var remembered = UserDefaults.standard.dictionary(forKey: CopyModel.trustKey) as? [String:String] ?? [:]
    @Published var startsAtLogin = SMAppService.mainApp.status == .enabled
    var finderPolicy = FinderPolicy()
    @Published var files: [URL] = []
    @Published var volumes: [Volume] = []
    @Published var selected: UInt64?
    @Published var folder = Transfer.defaultName()
    private var automaticFolder = ""

    func updateLanguage() {
        if folder == automaticFolder {
            folder = Transfer.defaultName()
            automaticFolder = folder
        }
    }
    @Published var status: Transfer.Status?
    @Published var issue: String?
    @Published var complete: URL?
    @Published var testPassed = false
    @Published var testing = false
    @Published var scanning = false
    private var needsSelection = false
    private var refreshAgain = false
    private var activity: NSObjectProtocol?
    private var observation: [NSObjectProtocol] = []

    var busy: Bool { status != nil }
    var target: Volume? { volumes.first { $0.id == selected } }

    init() {
        automaticFolder = folder
        let center = NSWorkspace.shared.notificationCenter
        for event in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
                      NSWorkspace.didRenameVolumeNotification] {
            observation.append(center.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            })
        }
    }

    func refresh() {
        guard !busy else { return }
        if scanning { refreshAgain = true; return }
        scanning = true
        Task {
            let found = await Task.detached(priority: .userInitiated) { Volume.list() }.value
            scanning = false
            if !busy {
                let previous = selected
                volumes = found.filter { v in !sessions.contains { $0.id == v.id } }
                let active = Set(sessions.compactMap { $0.drive.recognitionKey })
                let candidates = finderPolicy.select(volumes, remembered: Set(remembered.keys), active: active)
                for drive in candidates { activate(drive, remember: false) }
                if target == nil {
                    // Replacing an unplugged device must never silently redirect a queued batch.
                    if previous != nil && !files.isEmpty { needsSelection = true }
                    if files.isEmpty { needsSelection = false }
                    selected = volumes.count == 1 && !needsSelection ? volumes[0].id : nil
                }
                if let complete, !found.contains(where: { $0.mount.path == complete.deletingLastPathComponent().path }) {
                    self.complete = nil
                }
            }
            if refreshAgain { refreshAgain = false; refresh() }
        }
    }

    func add(_ urls: [URL]) {
        guard !busy else { return }
        complete = nil
        testPassed = false
        for url in urls where url.isFileURL && !files.contains(url) { files.append(url) }
    }

    var folderIssue: String? {
        guard !files.isEmpty, !folder.isEmpty else { return nil }
        do { try Transfer.validateFolder(folder); return nil }
        catch { return error.localizedDescription }
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.prompt = localized("Add")
        if panel.runModal() == .OK { add(panel.urls) }
    }

    func start(test: Bool) {
        guard !busy, test || (target != nil && !files.isEmpty && folderIssue == nil) else { return }
        testing = test
        let finderTest = test && finderMode
        finderNote = nil
        let volume = target, sources = files, directory = folder
        status = .init(label: localized("Preparing your files…"), fraction: 0)
        complete = nil
        issue = nil
        testPassed = false
        let window = NSApp.mainWindow
        window?.standardWindowButton(.closeButton)?.isEnabled = false
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled],
                                                             reason: "Copying files to NTFS")
        DispatchQueue.global(qos: .userInitiated).async {
            var lastUpdate = -1.0
            let update: Transfer.Update = { value in
                guard value.fraction - lastUpdate >= 0.003 || value.fraction >= 1 else { return }
                lastUpdate = value.fraction
                DispatchQueue.main.async { self.status = value }
            }
            let result = Result<URL?, Error> {
                if test {
                    try SelfTest.run(finder: finderTest, update: update)
                    return nil
                }
                guard let volume else { throw Problem("Choose a drive first.") }
                let transfer = try Transfer(sources: sources, folder: directory, volume: volume)
                return try transfer.run(on: volume, update: update)
            }
            DispatchQueue.main.async {
                if let activity = self.activity { ProcessInfo.processInfo.endActivity(activity) }
                self.activity = nil
                window?.standardWindowButton(.closeButton)?.isEnabled = true
                self.status = nil
                self.testing = false
                switch result {
                case .success(let url):
                    if test { self.testPassed = true }
                    else {
                        self.complete = url
                        self.files = []
                        self.folder = Transfer.defaultName()
                        self.automaticFolder = self.folder
                    }
                case .failure(let error): self.issue = error.localizedDescription
                }
                self.refresh()
            }
        }
    }
}

struct CopyView: View {
    @ObservedObject var model: CopyModel
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system
    @State private var hovering = false
    @State private var help = false
    @State private var confirmation: Volume?
    @State private var confirming = false
    @Environment(\.colorScheme) private var scheme

    private var dark: Bool { scheme == .dark }
    private var blue: Color { dark ? Color(red: 0.42, green: 0.67, blue: 1) : Color(red: 0.14, green: 0.33, blue: 0.82) }
    private var ink: Color { dark ? .white : Color(red: 0.075, green: 0.13, blue: 0.26) }
    private var paper: Color { dark ? Color(white: 0.16) : .white }
    private var showTrial: Bool { model.files.isEmpty && model.complete == nil && model.volumes.isEmpty }
    private var canCopy: Bool {
        !model.busy && !model.scanning && !model.files.isEmpty && model.target != nil &&
        !model.folder.isEmpty && model.folderIssue == nil
    }

    var body: some View {
        VStack(spacing: 18) {
            header
            Picker(localized("Mode"), selection: $model.finderMode) {
                Text(verbatim: "Finder").tag(true)
                Text(localized("Verified copy")).tag(false)
            }.pickerStyle(.segmented).labelsHidden().controlSize(.large).disabled(model.busy)
            if model.finderMode {
                FinderPanel(model: model)
            } else {
                dropZone
                destination
                footer
            }
        }
        .padding(.horizontal, 26).padding(.top, 20).padding(.bottom, 24)
        .frame(width: 570).foregroundStyle(ink)
        .background(dark ? Color(white: 0.105) : Color(red: 0.965, green: 0.976, blue: 0.996))
        #if !PREVIEW
        .onAppear { model.refresh() }
        #endif
        .environment(\.locale, Locale(identifier: language.code))
        .onChange(of: model.finderMode) { model.testPassed = false }
        .onChange(of: language) { model.updateLanguage() }
        .alert(localized("Copy to “\(confirmation?.name ?? "")”?"), isPresented: $confirming) {
            Button(localized("Cancel"), role: .cancel) {}
            Button(localized("Copy")) {
                guard let confirmation, model.target?.id == confirmation.id else {
                    model.issue = localized("The drive changed. Check the destination and try again.")
                    return
                }
                model.start(test: false)
            }
        } message: {
            Text(localized("NTFS Writer will create “\(model.folder)” at the top level of the drive. The drive will briefly disappear from Finder. macOS may ask for permission.\n\nThis is a beta. Use a spare or backed-up drive and keep it connected until verification finishes."))
        }
        .alert(localized("NTFS Writer needs attention"), isPresented: Binding(get: { model.issue != nil },
                                                           set: { if !$0 { model.issue = nil } })) {
            Button("OK") { model.issue = nil }
        } message: { Text(model.issue ?? "") }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: "NTFS Writer").font(.system(size: 23, weight: .bold))
                Text(model.finderMode ? localized("Write to NTFS drives in Finder") : localized("Copy from your Mac to an NTFS drive")).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Picker(localized("Language"), selection: $language) {
                    ForEach(AppLanguage.allCases, id: \.self) { option in
                        Text(verbatim: option.title).tag(option)
                    }
                }.pickerStyle(.inline)
            } label: {
                Image(systemName: "globe").font(.system(size: 18))
            }
            // Native menus cache their item titles independently of the window.
            .id(language)
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().disabled(model.busy)
            .help(localized("Language")).accessibilityLabel(localized("Language"))
            Button { help.toggle() } label: {
                Image(systemName: "questionmark.circle").font(.system(size: 20)).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain).help(localized("How it works")).accessibilityLabel(localized("How it works"))
            .popover(isPresented: $help, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    if model.finderMode {
                        Text(localized("Writing in Finder")).font(.headline)
                        Text(localized("Enable a trusted drive once. Then use ⌘C and ⌘V in Finder, or drag files onto the drive."))
                        Text(localized("Keep NTFS Writer running. Eject the drive and wait for writing to finish before unplugging it."))
                        Text(localized("Finder can change and delete files. Use a backed-up drive. Choose Verified copy for SHA-256 checks."))
                    } else {
                        Text(localized("Your first transfer")).font(.headline)
                        Text(localized("1. Connect a backed-up NTFS drive and close any files open on it."))
                        Text(localized("2. Drop files into this window. Check the drive and the new folder name."))
                        Text(localized("3. Confirm the copy. Wait for verification before ejecting the drive in Finder."))
                        Divider()
                        Text(localized("Finder stays read-only. Each transfer creates a new folder. Symbolic links and Mac metadata aren’t supported."))
                    }
                    Text(localized("The test uses a temporary 64 MB disk image and a sample file."))
                    Button(localized("Run a test copy")) {
                        help = false
                        model.start(test: true)
                    }.disabled(model.busy)
                    Text(verbatim: "NTFS Writer 0.3  •  Beta  •  NTFS-3G + OpenMacFUSE").font(.caption).foregroundStyle(.secondary)
                }.frame(width: 310, alignment: .leading).padding(20).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var dropZone: some View {
        Group {
            if let status = model.status {
                VStack(spacing: 14) {
                    HStack {
                        Text(status.label).font(.headline).lineLimit(1).truncationMode(.middle)
                        Spacer()
                        if status.fraction > 0.03 {
                            Text(status.fraction, format: .percent.precision(.fractionLength(0))).monospacedDigit()
                        }
                    }
                    if status.fraction <= 0.03 { ProgressView().controlSize(.regular) }
                    else { ProgressView(value: status.fraction).progressViewStyle(.linear).tint(blue) }
                    Text(model.testing ? localized("Testing with a temporary disk image") : localized("Keep the drive connected until verification finishes."))
                        .foregroundStyle(.secondary)
                }.padding(32)
            } else if let output = model.complete {
                VStack(spacing: 12) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).font(.system(size: 40))
                    Text(localized("Copy verified")).font(.title2.bold())
                    Text(output.lastPathComponent).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Button(localized("Show in Finder")) { NSWorkspace.shared.open(output) }.controlSize(.large)
                }.padding(20)
            } else if model.files.isEmpty {
                VStack(spacing: 9) {
                    FileArt().scaleEffect(hovering ? 1.08 : 1).padding(.bottom, 4)
                    Text(hovering ? localized("Release to add files") : localized("Drop files or folders here"))
                        .font(.system(size: 18, weight: .semibold))
                    Button(localized("Browse files…")) { model.choose() }.controlSize(.large).keyboardShortcut("o")
                }
            } else { queue }
        }
        .frame(maxWidth: .infinity).frame(height: 204)
        .background(
            LinearGradient(colors: [blue.opacity(hovering ? 0.19 : 0.08), blue.opacity(0.018)],
                           startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .stroke(blue.opacity(hovering ? 0.95 : 0.45),
                        style: StrokeStyle(lineWidth: hovering ? 2 : 1.2, dash: [6, 5]))
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { urls, _ in
            guard !model.busy && urls.contains(where: \.isFileURL) else { return false }
            model.add(urls)
            return true
        } isTargeted: { hovering = $0 && !model.busy }
        .animation(.easeOut(duration: 0.16), value: hovering)
    }

    private var destination: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: "externaldrive.fill").font(.system(size: 24))
                    .foregroundStyle(blue).frame(width: 44, height: 44)
                    .background(blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 5) {
                    if model.testing {
                        Text(localized("Virtual NTFS drive")).font(.headline)
                        Text(localized("This test uses a sample file.")).foregroundStyle(.secondary)
                    } else if model.volumes.isEmpty {
                        Text(model.scanning ? localized("Looking for drives…") : localized("Connect an NTFS drive")).font(.headline)
                        Text(localized("Your drive will appear here automatically.")).foregroundStyle(.secondary)
                    } else {
                        Picker(localized("Destination"), selection: $model.selected) {
                            Text(localized("Choose a drive…")).tag(nil as UInt64?)
                            ForEach(model.volumes) { v in
                                Text(verbatim: "\(v.name)  ·  \(v.image ? localized("Disk image") : "NTFS")  ·  \(v.bsd)")
                                    .tag(Optional(v.id))
                            }
                        }.labelsHidden().disabled(model.complete != nil).lineLimit(1)
                        if let v = model.target {
                            let formatter = ByteCountFormatStyle(style: .file).locale(Locale(identifier: language.code))
                            let free = formatter.format(v.free)
                            let size = formatter.format(v.capacity)
                            Text(localized("\(free) free of \(size)")).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer()
                Button { model.refresh() } label: { Image(systemName: "arrow.clockwise").frame(width: 24, height: 24) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).help(localized("Refresh drives"))
                    .disabled(model.scanning)
            }.frame(height: 50)
            if !model.testing && model.complete == nil && (!model.files.isEmpty || model.target != nil) {
                Divider()
                HStack(spacing: 10) {
                    Image(systemName: "folder.badge.plus").foregroundStyle(.secondary)
                    Text(localized("New folder")).fontWeight(.medium)
                    TextField(localized("Folder name"), text: $model.folder).textFieldStyle(.roundedBorder).controlSize(.large)
                }
                if let warning = model.folderIssue {
                    Text(warning).font(.callout).foregroundStyle(.orange).lineLimit(2).truncationMode(.middle)
                }
            }
        }
        .disabled(model.busy).padding(16)
        .background(paper, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).stroke(.secondary.opacity(0.16)) }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if model.testPassed {
                Label(localized("Test copy verified"), systemImage: "checkmark.circle.fill").foregroundStyle(.green).fontWeight(.medium)
            } else if showTrial || model.testing {
                Text(localized("Try it without a real drive")).foregroundStyle(.secondary)
            } else if !model.busy {
                Label(localized("Automatic verification"), systemImage: "checkmark.shield").foregroundStyle(.secondary)
            }
            Spacer()
            if model.complete != nil {
                Button(localized("New transfer")) { model.complete = nil }.controlSize(.large)
            } else if showTrial || model.testing {
                Button { model.start(test: true) } label: {
                    Label(model.testPassed ? localized("Run test again") : localized("Try a test copy"), systemImage: "play.circle.fill")
                        .fontWeight(.semibold)
                }.buttonStyle(.borderedProminent).controlSize(.extraLarge).disabled(model.busy)
            } else {
                Button { confirmation = model.target; confirming = true } label: {
                    Label(localized("Copy to drive"), systemImage: "arrow.right.circle.fill")
                        .fontWeight(.semibold).padding(.horizontal, 4)
                }
                .buttonStyle(.borderedProminent).controlSize(.extraLarge).disabled(!canCopy)
            }
        }.frame(height: 40)
    }
    private var queue: some View {
        VStack(spacing: 8) {
            HStack {
                Text(model.files.count == 1 ? localized("1 item") : localized("\(model.files.count) items")).font(.headline)
                Spacer()
                Button(localized("Remove all")) { model.files.removeAll() }.buttonStyle(.link)
                Button(localized("Add…")) { model.choose() }
            }
            Divider()
            ScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(model.files, id: \.self) { url in
                        HStack {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 24, height: 24)
                            Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle).help(url.path)
                            Spacer()
                            Button { model.files.removeAll { $0 == url } } label: {
                                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                            }.buttonStyle(.plain).help(localized("Remove from list"))
                        }.padding(.vertical, 2)
                    }
                }
            }
        }.padding(16)
    }
}

private struct FileArt: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9).fill(Color.indigo.opacity(0.85))
                .frame(width: 68, height: 46).rotationEffect(.degrees(-10)).offset(y: 3)
            ForEach(0..<2) { i in
                RoundedRectangle(cornerRadius: 5).fill(.white)
                    .frame(width: 49, height: 42)
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 4) {
                            Capsule().fill(.blue.opacity(0.3)).frame(width: 26, height: 3)
                            Capsule().fill(.blue.opacity(0.2)).frame(width: 18, height: 3)
                        }.padding(7)
                    }
                    .shadow(color: .indigo.opacity(0.18), radius: 4)
                    .rotationEffect(.degrees(i == 0 ? -12 : 9)).offset(x: i == 0 ? -8 : 6, y: -6)
            }
            RoundedRectangle(cornerRadius: 9)
                .fill(LinearGradient(colors: [Color(red: 0.35, green: 0.66, blue: 1), .blue],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 74, height: 37)
                .overlay(Image(systemName: "arrow.down").font(.title3.bold()).foregroundStyle(.white))
                .offset(y: 13).shadow(color: .blue.opacity(0.20), radius: 5, y: 4)
        }.frame(width: 90, height: 72)
    }
}
