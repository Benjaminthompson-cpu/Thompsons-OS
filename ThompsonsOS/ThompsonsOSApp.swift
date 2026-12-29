import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import WebKit
import UIKit

@main
struct ThompsonsOSApp: App {
    var body: some Scene {
        WindowGroup {
            DesktopView().preferredColorScheme(.dark)
        }
    }
}

struct DesktopView: View {
    @State private var showLauncher = false
    @State private var selectedApp: String?
    private let apps = ["Files", "Browser", "Gallery", "Settings", "Terminal", "About"]

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.07, green: 0.10, blue: 0.20), Color(red: 0.18, green: 0.12, blue: 0.30), .black], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Image(systemName: "circle.hexagongrid.fill")
                    Text("Thompsons OS").fontWeight(.semibold)
                    Spacer()
                    Text(Date.now, style: .time).monospacedDigit()
                }
                .font(.subheadline).padding(.horizontal, 18).padding(.vertical, 12).background(.ultraThinMaterial)
                Spacer()
                VStack(spacing: 12) {
                    Image(systemName: "sparkles").font(.system(size: 44, weight: .light))
                    Text("Thompsons OS").font(.system(size: 32, weight: .bold, design: .rounded))
                    Text("Your iPhone desktop").font(.subheadline).foregroundStyle(.white.opacity(0.72))
                }
                Spacer()
                if showLauncher {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 18) {
                        ForEach(apps, id: \.self) { app in
                            Button {
                                selectedApp = app
                                showLauncher = false
                            } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: icon(for: app)).font(.system(size: 25)).frame(width: 58, height: 58).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 17))
                                    Text(app).font(.caption)
                                }.frame(maxWidth: .infinity)
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(20).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26)).padding(.horizontal, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                HStack(spacing: 18) {
                    Button { withAnimation(.spring(response: 0.35)) { showLauncher.toggle() } } label: {
                        Image(systemName: "square.grid.2x2.fill").font(.system(size: 22)).frame(width: 54, height: 54).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                    }
                    dockButton("folder.fill", app: "Files")
                    dockButton("globe", app: "Browser")
                    dockButton("gearshape.fill", app: "Settings")
                }
                .padding(12).background(.ultraThinMaterial, in: Capsule()).padding(.bottom, 14)
            }.foregroundStyle(.white)
        }
        .sheet(item: Binding(get: { selectedApp.map(AppSheet.init) }, set: { selectedApp = $0?.name })) { item in
            AppWindow(name: item.name).presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
    }

    private func dockButton(_ symbol: String, app: String) -> some View {
        Button { selectedApp = app } label: {
            Image(systemName: symbol).font(.system(size: 20)).frame(width: 48, height: 48).background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain)
    }

    private func icon(for app: String) -> String {
        switch app {
        case "Files": return "folder.fill"
        case "Browser": return "globe"
        case "Gallery": return "photo.on.rectangle"
        case "Settings": return "gearshape.fill"
        case "Terminal": return "terminal.fill"
        default: return "info.circle.fill"
        }
    }
}

struct AppSheet: Identifiable {
    let name: String
    var id: String { name }
    init(_ name: String) { self.name = name }
}

struct AppWindow: View {
    let name: String
    var body: some View {
        NavigationStack {
            Group {
                switch name {
                case "Files": FilesPanel()
                case "Browser": BrowserPanel()
                case "Gallery": GalleryPanel()
                case "Settings": SettingsPanel()
                case "Terminal": TerminalPanel()
                default: AboutPanel()
                }
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct FilesPanel: View {
    @State private var showingImporter = false
    @State private var files: [URL] = []
    @State private var message: String?

    private var folder: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    var body: some View {
        List {
            Section {
                Button { showingImporter = true } label: {
                    Label("Import files from iPhone", systemImage: "square.and.arrow.down")
                }
                Text("Imported files are copied into Thompsons OS storage on this iPhone.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("On this iPhone") {
                if files.isEmpty {
                    ContentUnavailableView("No files yet", systemImage: "folder", description: Text("Import a document or file to get started."))
                } else {
                    ForEach(files, id: \.absoluteString) { file in
                        ShareLink(item: file) {
                            Label(file.lastPathComponent, systemImage: "doc")
                        }
                    }
                    .onDelete(perform: deleteFiles)
                }
            }
            if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
        }
        .onAppear(perform: refresh)
        .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            do {
                for source in try result.get() {
                    let access = source.startAccessingSecurityScopedResource()
                    defer { if access { source.stopAccessingSecurityScopedResource() } }
                    let destination = folder.appendingPathComponent(source.lastPathComponent)
                    let unique = uniqueURL(for: destination)
                    try FileManager.default.copyItem(at: source, to: unique)
                }
                message = "Import complete."
                refresh()
            } catch { message = "Could not import: \(error.localizedDescription)" }
        }
    }

    private func refresh() {
        let urls = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        files = urls.sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }
    private func uniqueURL(for url: URL) -> URL {
        guard FileManager.default.fileExists(atPath: url.path) else { return url }
        let ext = url.pathExtension
        let base = url.deletingPathExtension().lastPathComponent
        return url.deletingLastPathComponent().appendingPathComponent("\(base)-\(UUID().uuidString.prefix(6))").appendingPathExtension(ext)
    }
    private func deleteFiles(at offsets: IndexSet) {
        for index in offsets { try? FileManager.default.removeItem(at: files[index]) }
        refresh()
    }
}

struct BrowserPanel: View {
    @State private var address = "https://www.google.com"
    @State private var loadedAddress = "https://www.google.com"
    @State private var reloadID = UUID()

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                TextField("Enter website address", text: $address)
                    .textInputAutocapitalization(.never).keyboardType(.URL).autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder).submitLabel(.go).onSubmit(loadAddress)
                Button(action: loadAddress) { Image(systemName: "arrow.go").padding(10) }
                    .buttonStyle(.borderedProminent)
            }.padding(.horizontal)
            WebView(address: loadedAddress, reloadID: reloadID)
        }
        .padding(.top, 10)
    }

    private func loadAddress() {
        var value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !value.contains("://") { value = "https://" + value }
        guard let url = URL(string: value), let scheme = url.scheme, ["http", "https"].contains(scheme), url.host != nil else { return }
        loadedAddress = value
        address = value
        reloadID = UUID()
    }
}

struct WebView: UIViewRepresentable {
    let address: String
    let reloadID: UUID
    func makeUIView(context: Context) -> WKWebView {
        let view = WKWebView()
        view.allowsBackForwardNavigationGestures = true
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {
        guard context.coordinator.lastID != reloadID else { return }
        context.coordinator.lastID = reloadID
        if let url = URL(string: address) { view.load(URLRequest(url: url)) }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { var lastID: UUID? }
}

struct GalleryPanel: View {
    @State private var selection: [PhotosPickerItem] = []
    @State private var images: [UIImage] = []
    @State private var loading = false

    private let columns = [GridItem(.flexible()), GridItem(.flexible())]
    var body: some View {
        VStack {
            PhotosPicker(selection: $selection, maxSelectionCount: 30, matching: .images) {
                Label("Choose photos", systemImage: "photo.badge.plus").frame(maxWidth: .infinity).padding()
            }.buttonStyle(.borderedProminent).padding(.horizontal)
            if loading { ProgressView("Loading photos…") }
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(images.indices, id: \.self) { index in
                        Image(uiImage: images[index]).resizable().scaledToFill().frame(height: 150).frame(maxWidth: .infinity).clipped().clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }.padding()
            }
            if images.isEmpty && !loading {
                ContentUnavailableView("Your gallery is empty", systemImage: "photo.on.rectangle", description: Text("Choose photos from your library to view them here."))
            }
        }
        .onChange(of: selection) { _, newItems in
            Task {
                loading = true
                var loaded: [UIImage] = []
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { loaded.append(image) }
                }
                images = loaded
                loading = false
            }
        }
    }
}

struct TerminalPanel: View {
    @State private var command = ""
    @State private var output = ["Thompsons OS Terminal", "Type help to see available demo commands.", ""]
    private let commands = ["help", "clear", "date", "whoami", "pwd", "ls", "about"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(output.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.system(.caption, design: .monospaced)).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }.padding()
            }
            HStack {
                Text("guest@thompsons:~$").font(.system(.caption, design: .monospaced)).foregroundStyle(.green)
                TextField("command", text: $command).font(.system(.caption, design: .monospaced)).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.go).onSubmit(runCommand)
            }.padding().background(.quaternary, in: RoundedRectangle(cornerRadius: 10)).padding(.horizontal)
        }.padding(.bottom)
    }

    private func runCommand() {
        let value = command.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        output.append("guest@thompsons:~$ \(value)")
        switch value.lowercased() {
        case "help": output.append("Available demo commands: \(commands.joined(separator: ", "))")
        case "clear": output = []
        case "date": output.append(Date.now.formatted(date: .complete, time: .standard))
        case "whoami": output.append("guest")
        case "pwd": output.append("/home/guest")
        case "ls": output.append("Desktop  Documents  Downloads  Pictures")
        case "about": output.append("Thompsons OS is a native iPhone desktop experience. This panel simulates a terminal; it does not execute shell commands.")
        default: output.append("Command not found: \(value). Type help for available commands.")
        }
        command = ""
    }
}

struct SettingsPanel: View {
    @AppStorage("thompsonsReduceMotion") private var reduceMotion = false
    @AppStorage("thompsonsShowClock") private var showClock = true
    @AppStorage("thompsonsHaptics") private var haptics = true

    var body: some View {
        Form {
            Section("Desktop") {
                Toggle("Show desktop clock", isOn: $showClock)
                Toggle("Reduce animations", isOn: $reduceMotion)
                Toggle("Haptic feedback preference", isOn: $haptics)
            }
            Section("Storage") {
                LabeledContent("App documents", value: "On this iPhone")
                Text("Files imported in the Files app stay in this app's private storage.").font(.caption).foregroundStyle(.secondary)
            }
            Section("About") {
                Text("Thompsons OS is an independent native iOS project inspired by desktop operating systems.")
            }
        }
    }
}

struct AboutPanel: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "desktopcomputer").font(.system(size: 48)).foregroundStyle(.tint)
            Text("Thompsons OS").font(.title.bold())
            Text("A desktop-inspired iPhone experience with a file workspace, web browser, photo gallery and terminal-style command demo.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Text("This is a native iOS app. It does not run Debian or Linux, and the terminal is a safe command simulator.")
                .font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }.padding(30).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
