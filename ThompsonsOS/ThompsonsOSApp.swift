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
    @AppStorage("thompsonsWallpaper") private var wallpaper = "Midnight"
    @AppStorage("thompsonsTheme") private var theme = "Aurora"
    @AppStorage("thompsonsShowClock") private var showClock = true
    @AppStorage("thompsonsReduceMotion") private var reduceMotion = false
    @State private var showLauncher = false
    @State private var showQuickPanel = false
    @State private var showNotifications = false
    @State private var selectedApp: String?
    @State private var windowOffset: CGSize = .zero
    @State private var dragStart: CGSize = .zero
    @State private var recentApps: [String] = []
    private let apps = ["Files", "Browser", "Gallery", "Settings", "Terminal", "About"]
    private let wallpapers = ["Midnight", "Ocean", "Violet", "Sunset"]
    private let themes = ["Aurora", "Ocean", "Sakura", "Emerald", "Sunset Gold", "Graphite"]

    private var themeAccent: Color {
        switch theme {
        case "Ocean": return Color(red: 0.20, green: 0.72, blue: 0.95)
        case "Sakura": return Color(red: 1.00, green: 0.48, blue: 0.68)
        case "Emerald": return Color(red: 0.22, green: 0.82, blue: 0.58)
        case "Sunset Gold": return Color(red: 1.00, green: 0.67, blue: 0.25)
        case "Graphite": return Color(red: 0.72, green: 0.76, blue: 0.82)
        default: return Color(red: 0.48, green: 0.55, blue: 1.00)
        }
    }

    private var wallpaperColors: [Color] {
        switch wallpaper {
        case "Ocean": return [Color(red: 0.02, green: 0.20, blue: 0.32), Color(red: 0.02, green: 0.42, blue: 0.48), .black]
        case "Violet": return [Color(red: 0.20, green: 0.08, blue: 0.35), Color(red: 0.40, green: 0.16, blue: 0.48), .black]
        case "Sunset": return [Color(red: 0.38, green: 0.12, blue: 0.10), Color(red: 0.55, green: 0.25, blue: 0.20), .black]
        default: return [Color(red: 0.07, green: 0.10, blue: 0.20), Color(red: 0.18, green: 0.12, blue: 0.30), .black]
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let isInnerDisplay = geometry.size.width >= 520
            ZStack {
            LinearGradient(colors: wallpaperColors, startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            VStack(spacing: 0) {
                if selectedApp == nil {
                    HStack {
                        Image(systemName: "circle.hexagongrid.fill")
                        Text("Thompsons OS").fontWeight(.semibold)
                        Spacer()
                        if showClock { Text(Date.now, style: .time).monospacedDigit() }
                        Button { showNotifications.toggle() } label: { Image(systemName: "bell.badge").padding(.leading, 8) }
                        Button { showQuickPanel.toggle() } label: { Image(systemName: "slider.horizontal.3").padding(.leading, 8) }
                    }
                    .font(.subheadline).padding(.horizontal, 18).padding(.vertical, 12).background(.ultraThinMaterial)
                }

                Group {
                    if let app = selectedApp {
                        AppWindow(name: app)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color(uiColor: .systemBackground))
                            .id(app)
                    } else {
                        desktopWorkspace(isInnerDisplay: isInnerDisplay)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                taskbar(isInnerDisplay: isInnerDisplay)
            }
            .foregroundStyle(.white)

            if showQuickPanel && selectedApp == nil {
                VStack(alignment: .leading, spacing: 16) {
                    HStack { Text("Quick settings").font(.headline); Spacer(); Button { showQuickPanel = false } label: { Image(systemName: "xmark.circle.fill") } }
                    Toggle("Reduce animations", isOn: $reduceMotion).tint(.cyan)
                    Text("Wallpaper").font(.subheadline.weight(.semibold))
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(wallpapers, id: \.self) { item in
                            Button { wallpaper = item } label: {
                                HStack { Text(item); Spacer(); if wallpaper == item { Image(systemName: "checkmark") } }
                                    .font(.caption.weight(.medium)).padding(10)
                                    .background(wallpaper == item ? .white.opacity(0.22) : .white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                            }.buttonStyle(.plain)
                        }
                    }
                    HStack {
                        Label("Recent", systemImage: "clock")
                        Spacer()
                        Text(recentApps.isEmpty ? "No recent apps" : recentApps.prefix(3).joined(separator: " · ")).font(.caption).lineLimit(1)
                    }.foregroundStyle(.secondary)
                }
                .padding(18).foregroundStyle(.white)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
                .padding(.horizontal, 18).frame(maxHeight: .infinity, alignment: .top).padding(.top, 56)
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            if showNotifications && selectedApp == nil {
                VStack(alignment: .leading, spacing: 12) {
                    HStack { Text("Notification centre").font(.headline); Spacer(); Button { showNotifications = false } label: { Image(systemName: "xmark.circle.fill") } }
                    Label("You're all caught up", systemImage: "checkmark.circle")
                    Text("App notifications will appear here when supported.").font(.caption).foregroundStyle(.secondary)
                }
                .padding(18).foregroundStyle(.white)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
                .padding(.horizontal, 18).frame(maxHeight: .infinity, alignment: .top).padding(.top, 56)
            }
            }
        }
        .tint(themeAccent)
    }

    private func desktopWorkspace(isInnerDisplay: Bool) -> some View {
        VStack {
            if isInnerDisplay {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 26), count: 3), spacing: 28) {
                    ForEach(apps, id: \.self) { app in desktopIcon(app, large: true) }
                }
                .padding(.horizontal, 38).padding(.top, 36)
            } else {
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 18) {
                        ForEach(["Files", "Browser", "Gallery"], id: \.self) { app in desktopIcon(app) }
                    }
                    Spacer()
                    VStack(spacing: 18) {
                        ForEach(["Settings", "Terminal", "About"], id: \.self) { app in desktopIcon(app) }
                    }
                }.padding(.horizontal, 22).padding(.top, 24)
            }
            Spacer()
            if showLauncher {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: isInnerDisplay ? 4 : 3), spacing: 18) {
                    ForEach(apps, id: \.self) { app in launcherButton(app, large: isInnerDisplay) }
                }
                .padding(isInnerDisplay ? 28 : 20).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26)).padding(.horizontal, 18)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            Spacer()
        }
    }

    private func taskbar(isInnerDisplay: Bool) -> some View {
        HStack(spacing: isInnerDisplay ? 8 : 3) {
            Button {
                if selectedApp != nil { selectedApp = nil }
                else { animate { showLauncher.toggle() } }
            } label: {
                Image(systemName: selectedApp == nil ? "square.grid.2x2.fill" : "house.fill")
                    .font(.system(size: isInnerDisplay ? 21 : 18, weight: .semibold))
                    .frame(width: isInnerDisplay ? 58 : 43, height: 44)
                    .background(.white.opacity(0.13), in: RoundedRectangle(cornerRadius: 13))
            }
            .buttonStyle(.plain)
            if isInnerDisplay {
                ForEach(apps, id: \.self) { app in taskbarAppButton(app, large: true) }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 3) {
                        ForEach(apps, id: \.self) { app in taskbarAppButton(app, large: false) }
                    }
                }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.12)).frame(height: 0.5) }
    }

    private func animate(_ action: () -> Void) {
        if reduceMotion { action() } else { withAnimation(.spring(response: 0.35)) { action() } }
    }
    private func open(_ app: String) {
        recentApps.removeAll { $0 == app }
        recentApps.insert(app, at: 0)
        selectedApp = app
        showLauncher = false
        windowOffset = .zero
        dragStart = .zero
    }
    private func desktopIcon(_ app: String, large: Bool = false) -> some View {
        Button { open(app) } label: {
            VStack(spacing: large ? 10 : 6) {
                Image(systemName: icon(for: app))
                    .font(.system(size: large ? 32 : 23))
                    .frame(width: large ? 76 : 54, height: large ? 76 : 54)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: large ? 21 : 16))
                Text(app).font(large ? .subheadline : .caption).shadow(color: .black.opacity(0.7), radius: 3)
            }.frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
    }
    private func launcherButton(_ app: String, large: Bool = false) -> some View {
        Button { open(app) } label: {
            VStack(spacing: 8) {
                Image(systemName: icon(for: app)).font(.system(size: large ? 31 : 25))
                    .frame(width: large ? 70 : 58, height: large ? 70 : 58)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 17))
                Text(app).font(large ? .subheadline : .caption)
            }.frame(maxWidth: .infinity)
        }.buttonStyle(.plain)
    }
    private func taskbarAppButton(_ app: String, large: Bool) -> some View {
        Button { open(app) } label: {
            VStack(spacing: 3) {
                Image(systemName: icon(for: app)).font(.system(size: large ? 20 : 17))
                Capsule().fill(selectedApp == app ? .white : .clear).frame(width: 15, height: 3)
            }
            .frame(maxWidth: large ? .infinity : 46).frame(height: 44)
            .background(selectedApp == app ? .white.opacity(0.18) : .clear, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain)
    }
    private func dockButton(_ symbol: String, app: String) -> some View {
        Button { open(app) } label: {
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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemBackground))
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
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
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .systemBackground))
        }
        .padding(.top, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(uiColor: .systemBackground))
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
    @AppStorage("thompsonsWallpaper") private var wallpaper = "Midnight"
    @AppStorage("thompsonsTheme") private var theme = "Aurora"

    private let themes = ["Aurora", "Ocean", "Sakura", "Emerald", "Sunset Gold", "Graphite"]

    var body: some View {
        Form {
            Section("Desktop") {
                Toggle("Show desktop clock", isOn: $showClock)
                Toggle("Reduce animations", isOn: $reduceMotion)
                Toggle("Haptic feedback preference", isOn: $haptics)
            }
            Section("Appearance") {
                Picker("Colour theme", selection: $theme) {
                    ForEach(themes, id: \.self) { Text($0).tag($0) }
                }
                Text("Changes the accent colour across the desktop and built-in apps.")
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Wallpaper", selection: $wallpaper) {
                    ForEach(["Midnight", "Ocean", "Violet", "Sunset"], id: \.self) { Text($0).tag($0) }
                }
                Text("You can also change the wallpaper from Quick settings on the desktop.").font(.caption).foregroundStyle(.secondary)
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
