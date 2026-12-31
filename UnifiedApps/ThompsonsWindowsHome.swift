
// Thompson OS Windows workspace. Uses the existing Wine engine and its real
// library/session APIs; the app catalogue fetches pinned publisher binaries.
import CryptoKit
import UniformTypeIdentifiers

private struct ThompsonsWinPackage: Identifiable, Sendable {
    let id: String
    let name: String
    let detail: String
    let version: String
    let symbol: String
    let url: String
    let digest: String
    let file: String
    let installed: String?
    static let catalog: [Self] = [
        .init(id: "notepad", name: "Notepad++", detail: "Text and code editor", version: "8.9.9.1", symbol: "doc.text",
              url: "https://github.com/notepad-plus-plus/notepad-plus-plus/releases/download/v8.9.9.1/npp.8.9.9.1.Installer.x64.exe",
              digest: "ce3267f5c4e7e42f847e00f4b20234da6150647203033cdde34a69593efc3152", file: "npp-setup.exe",
              installed: "Program Files/Notepad++/notepad++.exe"),
        .init(id: "7zip", name: "7-Zip", detail: "Archive and file manager", version: "26.07", symbol: "archivebox",
              url: "https://github.com/ip7z/7zip/releases/download/26.07/7z2607-x64.exe",
              digest: "8e060d5a418d7f546bfe731676c8eccf7955f529f17b15a33bf4059200c37e49", file: "7zip-setup.exe",
              installed: "Program Files/7-Zip/7zFM.exe"),
        .init(id: "putty", name: "PuTTY", detail: "SSH terminal client · portable", version: "0.85", symbol: "terminal",
              url: "https://the.earth.li/~sgtatham/putty/0.85/w64/putty.exe",
              digest: "d01fdb5aae8f112526040a39b0bfb9e27d813003178645e65f8d1cfdb2a26c87", file: "putty.exe", installed: nil),
        .init(id: "git", name: "Git for Windows", detail: "Version control · installer", version: "2.56.1.2", symbol: "point.3.connected.trianglepath.dotted",
              url: "https://github.com/git-for-windows/git/releases/download/v2.56.1.windows.2/Git-2.56.1.2-64-bit.exe",
              digest: "4666c08263a3d9e2b2631cc27a4b4b4fac67ce9815470b8fe10219dc09bd8b1f", file: "git-setup.exe",
              installed: "Program Files/Git/git-bash.exe")
    ]
    var downloaded: String { "ThompsonsStore/" + id + "/" + version + "/" + file }
}

@MainActor private enum ThompsonsWinFiles {
    static let limit = 100 * 1024 * 1024
    static func problem(_ message: String) -> LibraryError { LibraryError.message(message) }
    static func drive() throws -> URL {
        let fm = FileManager.default
        let docs = LibraryModel.documents.resolvingSymlinksInPath().standardizedFileURL
        let prefix = docs.appendingPathComponent("wine", isDirectory: true)
        guard prefix.resolvingSymlinksInPath().path == prefix.path else { throw problem("Windows storage is not in the expected folder.") }
        guard wine_process_is_running() == 0, wineserver_is_running() == 0 else { throw problem("Close the Windows session before changing its files.") }
        if !fm.fileExists(atPath: prefix.appendingPathComponent(".update-timestamp").path) {
            prefix.path.withCString { madeira_seed_prefix_if_needed($0) }
        }
        let disk = prefix.appendingPathComponent("drive_c", isDirectory: true)
        guard disk.resolvingSymlinksInPath().path == disk.path, fm.fileExists(atPath: disk.path) else {
            throw problem("Windows system files could not be prepared. Try Boot desktop first.")
        }
        return disk
    }
    static func checkSize(_ file: URL) throws {
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true,
              let size = values.fileSize, size > 0, size <= limit else {
            throw problem("Choose a regular executable under 100 MB.")
        }
    }
    static func sha(_ file: URL) throws -> String {
        try checkSize(file)
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let bytes = try handle.read(upToCount: 1024 * 1024), !bytes.isEmpty { hasher.update(data: bytes) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
    static func register(_ path: URL, title: String? = nil) throws -> LibraryEntry {
        let model = LibraryModel.shared
        var entry = try LibraryModel.inspect(path)
        if let existing = model.entries.first(where: { $0.relativePath.lowercased() == entry.relativePath.lowercased() }) { return existing }
        if let title { entry.title = title }
        model.save(entry)
        return entry
    }
    static func copy(_ file: URL, relative: String, title: String? = nil) throws -> LibraryEntry {
        try checkSize(file)
        let root = try drive()
        let dest = root.appendingPathComponent(relative).standardizedFileURL
        guard dest.path.hasPrefix(root.path + "/"),
              dest.resolvingSymlinksInPath().path == dest.path else { throw problem("Unsafe Windows file path.") }
        let fm = FileManager.default
        guard !fm.fileExists(atPath: dest.path) else { return try register(dest, title: title) }
        try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: file, to: dest)
        do { return try register(dest, title: title) }
        catch { try? fm.removeItem(at: dest); throw error }
    }
    static func existing(_ relative: String) -> URL? {
        let root = LibraryModel.drive
        let candidate = root.appendingPathComponent(relative).standardizedFileURL
        guard candidate.resolvingSymlinksInPath().path.hasPrefix(root.path + "/"),
              FileManager.default.fileExists(atPath: candidate.path) else { return nil }
        return candidate
    }
}
private final class ThompsonsStoreRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    static let hosts: Set<String> = ["github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com", "the.earth.li"]
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        guard let url = request.url, url.scheme == "https", Self.hosts.contains(url.host ?? "") else { completionHandler(nil); return }
        completionHandler(request)
    }
}
@MainActor private struct ThompsonsWindowsHome: View {
    @ObservedObject private var model = LibraryModel.shared
    @ObservedObject private var jit = LibraryJITState.shared
    let play: (LibraryEntry) -> Void
    let enableJIT: () -> Void
    let advanced: () -> AnyView
    init(play: @escaping (LibraryEntry) -> Void, enableJIT: @escaping () -> Void, advanced: @escaping () -> AnyView) {
        self.play = play; self.enableJIT = enableJIT; self.advanced = advanced
    }
    @State private var page = "Home"
    @State private var importer = false
    @State private var browser = false
    @State private var oldUI = false
    @State private var status = ""
    @State private var downloading: String?
    @State private var search = ""
    @State private var filesRefresh = 0
    @State private var removal: LibraryEntry?
    private var busy: Bool { model.preparing != nil || model.current != nil || downloading != nil }
    private var entries: [LibraryEntry] {
        model.entries.filter { $0.desktop != true && $0.steamAppID == nil && !$0.relativePath.lowercased().hasPrefix("steamapps/") }
            .filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 12) {
                        Image(systemName: "macwindow.on.rectangle").font(.system(size: 30, weight: .semibold)).foregroundStyle(.cyan)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Windows Apps").font(.title2.bold())
                            Text("Thompsons OS · Wine workspace").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    HStack {
                        Label(jit.enabled ? "JIT ready" : "JIT not detected", systemImage: jit.enabled ? "checkmark.circle.fill" : "bolt.slash")
                            .font(.caption.weight(.semibold)).foregroundStyle(jit.enabled ? Color.green : Color.orange)
                        Spacer()
                        Text(page).font(.caption).foregroundStyle(.secondary)
                    }
                    Picker("Workspace", selection: $page) {
                        Text("Home").tag("Home")
                        Text("My apps").tag("My apps")
                        Text("App Store").tag("App Store")
                    }.pickerStyle(.segmented)
                    if let preparing = model.preparing {
                        HStack { ProgressView(); Text("Preparing \(preparing.title)…") }
                    }
                    if page == "Home" {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Windows desktop").font(.title3.bold())
                            Text("Start the real Wine Explorer desktop, with your C: drive and installed programs. No Steam account or Windows image required.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Button { play(model.entries.first(where: { $0.desktop == true }) ?? .desktopEntry) } label: {
                                Label("Boot desktop", systemImage: "desktopcomputer").frame(maxWidth: .infinity, minHeight: 32)
                            }.buttonStyle(.borderedProminent).tint(.blue).disabled(busy)
                        }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))], spacing: 12) {
                            tile("App Store", "bag.fill", .cyan) { page = "App Store" }
                            tile("My apps", "square.grid.2x2.fill", .blue) { page = "My apps" }
                            tile("C: drive", "folder.fill", .orange) { browse() }
                            tile("Import EXE", "square.and.arrow.down", .green) { importer = true }
                        }.disabled(busy)
                        Text("Enable your existing FlekJIT before starting Windows apps. Wine permits one session per app run; install or run another program from Explorer, or close and reopen Thompson OS to start another session.")
                            .font(.footnote).foregroundStyle(.secondary)
                        if !jit.enabled { Button("JIT settings", action: enableJIT).disabled(busy) }
                        Button("Advanced compatibility settings") { oldUI = true }.font(.footnote).disabled(busy)
                        Text("Wine is a compatibility environment, not Microsoft Windows. App compatibility varies.").font(.caption).foregroundStyle(.secondary)
                    } else if page == "My apps" {
                        TextField("Find an app", text: $search).textFieldStyle(.roundedBorder)
                        HStack {
                            Button("Import EXE") { importer = true }
                            Spacer()
                            Button("Browse C: drive") { browse() }
                        }.disabled(busy)
                        if entries.isEmpty { Text("No added Windows apps. Download one from App Store or import an existing EXE.").foregroundStyle(.secondary) }
                        ForEach(entries) { entry in
                            HStack {
                                Image(systemName: "app").foregroundStyle(.cyan)
                                VStack(alignment: .leading) {
                                    Text(entry.title).font(.headline)
                                    Text(entry.relativePath).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Button("Open") { play(entry) }.buttonStyle(.borderedProminent).disabled(busy)
                                Menu {
                                    Button("Remove from library", role: .destructive) { removal = entry }
                                } label: { Image(systemName: "ellipsis.circle") }.disabled(busy)
                            }.padding(10).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                        }
                    } else {
                        Text("Free Windows software").font(.title3.bold())
                        Text("Publisher downloads are checked against pinned SHA-256 hashes. No account, paid apps, or automatic execution. Installers must be opened and completed before they become installed applications.").font(.footnote).foregroundStyle(.secondary)
                        ForEach(ThompsonsWinPackage.catalog) { package in
                            storeRow(package)
                        }
                        Text("More apps: download an EXE from a trusted publisher, then use Import EXE or browse its installed program on C:.").font(.caption).foregroundStyle(.secondary)
                    }
                    if let downloading {
                        HStack { ProgressView(); Text("Downloading and verifying \(downloading)…").font(.footnote) }
                    }
                    if !status.isEmpty { Text(status).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled) }
                }.padding(18)
            }
            .background(LinearGradient(colors: [Color.blue.opacity(0.15), Color(uiColor: .systemBackground)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .navigationTitle("Windows")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Refresh") { filesRefresh += 1 }.disabled(busy) } }
        }
        .id(filesRefresh)
        .onAppear {
            EndedSessionSurface.install()
            EndedSessionSurface.hide(reason: "thompsons-windows-home")
        }
        .onChange(of: model.current) { _, _ in filesRefresh += 1 }
        .fileImporter(isPresented: $importer, allowedContentTypes: [UTType(filenameExtension: "exe") ?? .data]) { result in
            do {
                let file = try result.get()
                guard file.pathExtension.lowercased() == "exe" else { throw ThompsonsWinFiles.problem("Choose a Windows EXE file.") }
                let scoped = file.startAccessingSecurityScopedResource()
                defer { if scoped { file.stopAccessingSecurityScopedResource() } }
                let entry = try ThompsonsWinFiles.copy(file, relative: "ThompsonsApps/" + UUID().uuidString + "/" + file.lastPathComponent)
                status = "\(entry.title) added. Open it when JIT is ready."; page = "My apps"
            } catch { status = error.localizedDescription }
        }
        .sheet(isPresented: $browser) {
            NavigationStack {
                ThompsonsWinBrowser(folder: LibraryModel.drive, select: { url in
                    do { _ = try ThompsonsWinFiles.register(url); status = "App added to My apps."; page = "My apps"; browser = false }
                    catch { status = error.localizedDescription; browser = false }
                })
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { browser = false } } }
            }
        }
        .fullScreenCover(isPresented: $oldUI) {
            VStack(spacing: 0) {
                HStack {
                    Text("Advanced Windows compatibility").font(.headline); Spacer()
                    Button("Back") { oldUI = false }
                }.padding()
                advanced()
            }
            .onChange(of: model.current) { _, current in if current != nil { oldUI = false } }
        }
        .alert("Windows app", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK", role: .cancel) { model.error = nil }
        } message: { Text(model.error ?? "") }
        .alert("Remove shortcut?", isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } })) {
            Button("Remove", role: .destructive) { if let entry = removal { model.remove(entry.id) }; removal = nil }
            Button("Cancel", role: .cancel) { removal = nil }
        } message: { Text("Program files and saves will stay on C:.") }
    }
    private func tile(_ name: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon).font(.title).foregroundStyle(color)
                Text(name).font(.headline)
            }.padding(14).frame(maxWidth: .infinity, minHeight: 100, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain)
    }
    private func browse() {
        do { _ = try ThompsonsWinFiles.drive(); browser = true }
        catch { status = error.localizedDescription }
    }
    private func storeRow(_ item: ThompsonsWinPackage) -> some View {
        let installed = item.installed.flatMap { ThompsonsWinFiles.existing($0) }
        let downloaded = ThompsonsWinFiles.existing(item.downloaded)
        return HStack(spacing: 10) {
            Image(systemName: item.symbol).font(.title2).foregroundStyle(.cyan).frame(width: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.name).font(.headline)
                Text(item.detail + " · " + item.version).font(.caption).foregroundStyle(.secondary)
                Text(installed != nil ? "Installed" : downloaded != nil ? (item.installed == nil ? "Ready to open" : "Installer downloaded") : "Free download")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button(installed != nil || (downloaded != nil && item.installed == nil) ? "Open" : downloaded != nil ? "Run installer" : "Get") {
                if let file = installed ?? downloaded {
                    do {
                        if installed == nil {
                            guard try ThompsonsWinFiles.sha(file) == item.digest else { throw ThompsonsWinFiles.problem("The downloaded file changed. Do not run it.") }
                        }
                        let entry = try ThompsonsWinFiles.register(file, title: installed != nil || item.installed == nil ? item.name : "Install " + item.name)
                        play(entry)
                    } catch { status = error.localizedDescription }
                } else { download(item) }
            }.buttonStyle(.borderedProminent).disabled(busy)
        }.padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
    private func download(_ item: ThompsonsWinPackage) {
        downloading = item.name; status = ""
        Task {
            defer { downloading = nil; filesRefresh += 1 }
            do {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.timeoutIntervalForRequest = 90
                configuration.timeoutIntervalForResource = 180
                configuration.httpShouldSetCookies = false
                let session = URLSession(configuration: configuration, delegate: ThompsonsStoreRedirect(), delegateQueue: nil)
                defer { session.invalidateAndCancel() }
                let (file, response) = try await session.download(from: URL(string: item.url)!)
                defer { try? FileManager.default.removeItem(at: file) }
                guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                      http.url?.scheme == "https", ThompsonsStoreRedirect.hosts.contains(http.url?.host ?? "") else {
                    throw ThompsonsWinFiles.problem("Publisher download failed.")
                }
                guard try ThompsonsWinFiles.sha(file) == item.digest else {
                    throw ThompsonsWinFiles.problem("Publisher checksum did not match. Nothing was installed.")
                }
                _ = try ThompsonsWinFiles.copy(file, relative: item.downloaded, title: item.installed == nil ? item.name : "Install " + item.name)
                status = item.installed == nil ? "\(item.name) is ready to open." : "\(item.name) installer verified and downloaded. Tap Run installer to install it in Windows."
            } catch { status = error.localizedDescription }
        }
    }
}
@MainActor private struct ThompsonsWinBrowser: View {
    let folder: URL
    let select: (URL) -> Void
    @State private var files: [URL] = []
    @State private var error = ""
    var body: some View {
        List {
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            ForEach(files, id: \.path) { url in
                if url.hasDirectoryPath {
                    NavigationLink { ThompsonsWinBrowser(folder: url, select: select) } label: { Label(url.lastPathComponent, systemImage: "folder") }
                } else if url.pathExtension.lowercased() == "exe" {
                    Button { select(url) } label: { Label(url.lastPathComponent, systemImage: "app.badge.plus") }
                } else { Label(url.lastPathComponent, systemImage: "doc").foregroundStyle(.secondary) }
            }
        }.navigationTitle(folder.lastPathComponent == "drive_c" ? "C: drive" : folder.lastPathComponent)
        .task {
            do {
                let root = LibraryModel.drive.resolvingSymlinksInPath().path
                let safeFolder = folder.resolvingSymlinksInPath()
                guard safeFolder.path == root || safeFolder.path.hasPrefix(root + "/") else { throw ThompsonsWinFiles.problem("Folder is outside C:.") }
                files = try FileManager.default.contentsOfDirectory(at: safeFolder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: .skipsHiddenFiles)
                    .compactMap { file -> URL? in
                        guard let values = try? file.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]), values.isSymbolicLink != true else { return nil }
                        return URL(fileURLWithPath: file.path, isDirectory: values.isDirectory == true)
                    }.sorted { $0.hasDirectoryPath != $1.hasDirectoryPath ? $0.hasDirectoryPath : $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            } catch { self.error = error.localizedDescription }
        }
    }
}
