// iPhone Duo display layout compatibility
import SwiftUI
import ImageIO
import LocalAuthentication
import PhotosUI
import UniformTypeIdentifiers
import WebKit
import UIKit
import Vision
import Speech
import AVFoundation
import Security
import CoreLocation
import QuickLook

@main
struct ThompsonsOSApp: App {
    var body: some Scene {
        WindowGroup {
            ProtectedDesktop()
                .preferredColorScheme(.dark)
        }
    }
}

// The combined iOS host supplies this action only when a real LinuxRunner
// runtime is present. A standalone UI build never advertises a Linux app.
private struct ThompsonsLinuxAppsActionKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}
extension EnvironmentValues {
    var thompsonsOpenLinuxApps: (() -> Void)? {
        get { self[ThompsonsLinuxAppsActionKey.self] }
        set { self[ThompsonsLinuxAppsActionKey.self] = newValue }
    }
}
struct ThompsonsDesktopEntry: View {
    var body: some View { ProtectedDesktop().preferredColorScheme(.dark) }
}

private struct WorkspaceSizeKey: EnvironmentKey {
    static let defaultValue = CGSize.zero
}

private extension EnvironmentValues {
    var workspaceSize: CGSize {
        get { self[WorkspaceSizeKey.self] }
        set { self[WorkspaceSizeKey.self] = newValue }
    }
}

private struct ScaledDesktop: View {
    @AppStorage("extendSide") private var extendSide = false
    @AppStorage("extendBottom") private var extendBottom = false
    @AppStorage("thompsonsFullScreen") private var fullScreen = true
    private var expandedEdges: Edge.Set {
        var edges: Edge.Set = []
        if fullScreen && extendSide { edges.insert(.trailing) }
        if fullScreen && extendBottom { edges.insert(.bottom) }
        return edges
    }
    @AppStorage("workspacePercent") private var resolution = 100
    @AppStorage("interfacePercent") private var zoom = 100

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            let ratio = CGFloat(min(130, max(80, resolution))) / CGFloat(min(125, max(80, zoom)))
            // Preserve the window aspect ratio and a usable minimum layout width.
            let factor = max(min(1.5, ratio), min(1, 320 / max(width, 1)))
            let size = CGSize(width: width * factor, height: height * factor)
            DesktopView()
                .environment(\.workspaceSize, size)
                .frame(width: size.width, height: size.height)
                .scaleEffect(1 / factor, anchor: .topLeading)
                .frame(width: width, height: height, alignment: .topLeading)
        }
        .ignoresSafeArea(.container, edges: expandedEdges)
    }
}

// Keep home navigation adaptive to the available safe-area geometry across iPhone Duo poses.
struct DesktopView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.thompsonsOpenLinuxApps) private var openLinuxApps
    @AppStorage("featureMiniApps") private var miniAppsEnabled = true
    @AppStorage("featureQuickSwitcher") private var quickSwitcherEnabled = true
    @AppStorage("miniCatalogueInstalled") private var installedMini = ""
    @AppStorage("splitAxisPreference") private var splitAxis = "Automatic"
    @State private var showSwitchSheet = false
    @AppStorage("wallpaperEffects") private var wallpaperEffects = true
    @AppStorage("iconAppearance") private var iconAppearance = "Gradient"
    @AppStorage("featureSplit") private var allowSplit = true
    @AppStorage("featureFolders") private var allowFolders = true
    @AppStorage("featureIcons") private var allowIcons = true
    @AppStorage("featureCache") private var allowCache = true
    @AppStorage("folderMap") private var folders = ""
    @AppStorage("iconMap") private var symbols = ""
    @AppStorage("widgetLarge") private var bigWidget = true
    @AppStorage("widgetBelow") private var below = false
    @AppStorage("widgetKind") private var widgetKind = "Day"
    @AppStorage("autoDesktop") private var autoDesktop = false
    @AppStorage("quickAI") private var quickAI = true
    @State private var secondary: String?
    @State private var split = 0.5
    @State private var splitStart: CGFloat?
    @State private var showingAI = false
    @State private var aiLeft = false
    @State private var windowScale: CGFloat = 0.82
    @State private var initialScale: CGFloat?
    @State private var cached = [String]()
    @State private var browserAlive = false
    @State private var aiLoaded = false
    @AppStorage("featureNotices") private var noticesEnabled = true
    @AppStorage("osNotices") private var notices = 0
    private func mapped(_ raw: String) -> [String:String] {
        (try? JSONDecoder().decode([String:String].self, from: Data(raw.utf8))) ?? [:]
    }
    private func entry(_ source: Binding<String>, _ app: String) -> Binding<String> {
        Binding(get: { mapped(source.wrappedValue)[app] ?? "" }, set: { value in
            var map = mapped(source.wrappedValue)
            map[app] = String(value.prefix(32))
            if let data = try? JSONEncoder().encode(map) { source.wrappedValue = String(decoding: data, as: UTF8.self) }
        })
    }
    private var homeGroups: [String:String] {
        mapped(folders).mapValues { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
    @ViewBuilder private var designOptions: some View {
        if homeWidget {
            Section("Widget") {
                Picker("Content", selection: $widgetKind) {
                    ForEach(["Day","Clock","Calendar","Recent apps","Focus timer"], id: \.self) { Text($0) }
                }
                Toggle("Large widget", isOn: $bigWidget)
                Toggle("Place below apps", isOn: $below)
            }
        }
        if allowFolders || allowIcons {
            Section("Folders and icons") {
                Text("Give apps the same folder name to group them. Clear the name to remove an app.").font(.caption)
                ForEach(apps, id: \.self) { app in
                    DisclosureGroup(app) {
                        if allowFolders { TextField("Folder name", text: entry($folders, app)) }
                        if allowIcons {
                            Picker("Icon", selection: entry($symbols, app)) {
                                Text("Original").tag("")
                                ForEach(["heart.fill","star.fill","bolt.fill","moon.fill","flame.fill","leaf.fill","gamecontroller.fill","camera.fill","music.note","cloud.fill","book.fill","terminal.fill","sun.max.fill","waveform","shippingbox.fill","paperplane.fill","pencil","bookmark.fill"], id: \.self) { symbol in
                                    Image(systemName: symbol).tag(symbol)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    private var dayCard: some View {
        Button {
            if widgetKind == "Recent apps", let app = recentApps.first { open(app) }
            else if widgetKind == "Focus timer" { open(apps.contains("Timer") ? "Timer" : "Store") }
            else { open("Widgets") }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: widgetKind == "Clock" ? "clock.fill" : "calendar")
                    .font(bigWidget ? .largeTitle : .title3)
                VStack(alignment: .leading) {
                    if widgetKind == "Clock" {
                        TimelineView(.periodic(from: .now, by: 1)) { tick in Text(tick.date, style: .time).font(.title2) }
                    } else if widgetKind == "Recent apps" {
                        Text(recentApps.isEmpty ? "No recent apps" : recentApps.prefix(3).joined(separator: " · ")).font(.headline).lineLimit(2)
                    } else if widgetKind == "Focus timer" {
                        Text(apps.contains("Timer") ? "Open focus timer" : "Get the free Timer").font(.headline)
                    } else {
                        Text(widgetKind == "Day" ? "Your day at a glance" : Date.now.formatted(.dateTime.weekday(.wide))).font(.headline)
                    }
                    if bigWidget { Text(Date.now, style: .date).font(.subheadline) }
                }
                Spacer()
                Image(systemName: "chevron.right")
            }.padding(bigWidget ? 22 : 12).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        }.buttonStyle(.plain)
    }
    private var homeItems: some View {
        let groups = allowFolders ? homeGroups : [:]
        return ForEach(orderedApps, id: \.self) { app in
            if let folder = groups[app], !folder.isEmpty {
                if orderedApps.first(where: { groups[$0] == folder }) == app {
                    Menu {
                        ForEach(orderedApps.filter { groups[$0] == folder }, id: \.self) { item in
                            Button(item, systemImage: icon(for: item)) { open(item) }
                        }
                    } label: {
                        VStack(spacing: 7) {
                            Image(systemName: "folder.fill").font(.title).frame(width: 59,height: 59).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
                            Text(folder).font(.caption).lineLimit(1)
                        }.foregroundStyle(.white)
                    }
                }
            } else { desktopIcon(app, large: true) }
        }
    }

    @AppStorage("thompsonsFullScreen") private var fullScreen = true
    @AppStorage("thompsonsWallpaper") private var wallpaper = "Aurora Peaks"
    @AppStorage("thompsonsTheme") private var theme = "Aurora Glass"
    @AppStorage("thompsonsShowClock") private var showClock = true
    @AppStorage("thompsonsReduceMotion") private var reduceMotion = false
    @State private var showLauncher = false
    @State private var showQuickPanel = false
    @State private var showNotifications = false
    @State private var selectedApp: String?
    @State private var minimizedApps: Set<String> = []
    @State private var windowOffset: CGSize = .zero
    @State private var dragStart: CGSize = .zero
    @State private var isHandDraggingWindow = false
    @State private var recentApps: [String] = []
    @State private var launcherSearch = ""
    @State private var showAppSwitcher = false
    @AppStorage("homeIconScale") private var iconScale = 1.0
    @AppStorage("homeColumns") private var homeColumns = 0
    @AppStorage("homeWidget") private var homeWidget = true
    @AppStorage("homeDockOrder") private var dockOrder = ""
    @State private var editingHome = false
    @State private var resetHome = false

    private var dockApps: [String] {
        let defaults = ["Browser", "Files", "AI Agent", "Settings", "Clipboard", "Widgets"]
        let saved = dockOrder.split(separator: "|").map(String.init)
        var result = [String]()
        for app in saved + defaults where apps.contains(app) && !result.contains(app) { result.append(app) }
        return Array(result.prefix(6))
    }

    private func dockSlot(_ index: Int) -> Binding<String> {
        Binding(get: { dockApps[index] }, set: { name in
            var list = dockApps
            if let other = list.firstIndex(of: name) { list.swapAt(index, other) }
            else { list[index] = name }
            dockOrder = list.joined(separator: "|")
        })
    }

    private var layoutEditor: some View {
        NavigationStack {
            List {
                Section("Home Screen") {
                    Picker("Columns", selection: $homeColumns) {
                        Text("Automatic").tag(0)
                        ForEach(3...6, id: \.self) { Text(String($0)).tag($0) }
                    }
                    Text("Columns adjust to fit narrow screens.").font(.caption).foregroundStyle(.secondary)
                    Toggle("Show day widget", isOn: $homeWidget)
                    Picker("Icon appearance", selection: $iconAppearance) {
                        ForEach(["Gradient","Solid","Outline"], id: \.self) { Text($0) }
                    }
                    HStack {
                        Text("Icon size")
                        Slider(value: $iconScale, in: 0.75...1.35, step: 0.05)
                        Text("\(Int((iconScale * 100).rounded()))%").monospacedDigit()
                    }
                }
                designOptions
                Section("Dock") {
                    ForEach(0..<6, id: \.self) { index in
                        Picker(index < 4 ? "Slot \(index + 1)" : "Wide only \(index + 1)", selection: dockSlot(index)) {
                            ForEach(apps, id: \.self) { Text($0).tag($0) }
                        }
                    }
                }
                Section("Drag to reorder apps") {
                    ForEach(orderedApps, id: \.self) { app in
                        Label(app, systemImage: icon(for: app))
                    }.onMove { offsets, destination in
                        var order = orderedApps
                        order.move(fromOffsets: offsets, toOffset: destination)
                        savedAppOrder = order.joined(separator: "|")
                    }
                }
                Button("Reset Home Screen layout", role: .destructive) { resetHome = true }
                    .confirmationDialog("Restore the original layout?", isPresented: $resetHome) {
                        Button("Reset layout", role: .destructive) {
                            folders = ""; symbols = ""; bigWidget = true; below = false; widgetKind = "Day"
                            savedAppOrder = ""
                            dockOrder = ""
                            homeColumns = 0
                            homeWidget = true
                            iconScale = 1
                            iconAppearance = "Gradient"
                        }
                    }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Edit Home Screen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { editingHome = false }
                }
            }
        }
    }
    @State private var showTaskbarLabels = false
    @State private var desktopLayout = "Adaptive"
    @State private var wifiEnabled = true
    @State private var bluetoothEnabled = true
    @State private var focusEnabled = false
    @State private var isWindowMaximized = true
    @StateObject private var handTracking = HandTrackingManager()
    @AppStorage("thompsonsAppOrder") private var savedAppOrder = ""
    @AppStorage("thompsonsBrowserRequest") private var browserRequest = ""
    @AppStorage("thompsonsAgentVoiceRequest") private var agentVoiceRequest = ""
    private let builtInApps = ["Files", "Clipboard", "Browser", "YouTube", "Flixed", "Gallery", "AI Agent", "Dot", "Linux Apps", "Store", "Widgets", "Personalisation", "Voice Control", "Hand Control", "Settings", "Terminal", "About"]
    private var apps: [String] { builtInApps.filter { $0 != "Linux Apps" || openLinuxApps != nil } + (miniAppsEnabled ? MiniCatalogue.installed(installedMini) : []) }
    private let wallpapers = ["Aurora Peaks", "Deep Space", "Sakura Garden", "Emerald Coast", "Golden Dunes", "Glacier Blue", "Midnight City", "Autumn Forest", "Crimson Nebula", "Moonlit Lake", "Soft Graphite", "Ocean Mist", "My Photo"]
    private var orderedApps: [String] {
        let saved = savedAppOrder.split(separator: "|").map(String.init).filter { apps.contains($0) }
        var order = [String]()
        for app in saved + apps where !order.contains(app) { order.append(app) }
        return order
    }
    private func moveApp(_ source: String, before destination: String) {
        guard apps.contains(source), source != destination else { return }
        var order = orderedApps
        order.removeAll { $0 == source }
        guard let index = order.firstIndex(of: destination) else { return }
        order.insert(source, at: index)
        savedAppOrder = order.joined(separator: "|")
    }
    private func minimizeApp() {
        guard let app = selectedApp else { return }
        cached = allowCache ? [app] : []
        handTracking.stop()
        animate {
            minimizedApps.insert(app)
            selectedApp = nil
        }
        isWindowMaximized = true
    }
    private func closeApp() {
        handTracking.stop()
        if selectedApp == "Browser" { browserAlive = false }
        if let app = selectedApp { minimizedApps.remove(app); cached.removeAll { $0 == app } }
        if reduceMotion { selectedApp = nil }
        else { withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) { selectedApp = nil } }
        isWindowMaximized = true
    }
    private let themes = ["Aurora Glass", "Obsidian", "Ocean Luxe", "Sakura Bloom", "Emerald Isle", "Solar Flare", "Arctic Glow", "Cyber Neon", "Royal Amethyst", "Desert Dusk", "Graphite Pro", "Rose Gold", "Copper", "Mint Frost"]

    private var themeAccent: Color {
        switch theme {
        case "Obsidian", "Graphite Pro": return Color(red: 0.72, green: 0.78, blue: 0.88)
        case "Ocean Luxe": return Color(red: 0.20, green: 0.78, blue: 0.96)
        case "Sakura Bloom", "Rose Gold": return Color(red: 1.00, green: 0.48, blue: 0.70)
        case "Emerald Isle": return Color(red: 0.20, green: 0.86, blue: 0.62)
        case "Solar Flare", "Desert Dusk": return Color(red: 1.00, green: 0.67, blue: 0.28)
        case "Arctic Glow": return Color(red: 0.48, green: 0.86, blue: 1.00)
        case "Cyber Neon": return Color(red: 0.76, green: 0.36, blue: 1.00)
        case "Copper": return Color(red: 0.94, green: 0.49, blue: 0.28)
        case "Mint Frost": return Color(red: 0.49, green: 0.92, blue: 0.81)
        case "Royal Amethyst": return Color(red: 0.68, green: 0.48, blue: 1.00)
        default: return Color(red: 0.42, green: 0.76, blue: 1.00)
        }
    }

    private var wallpaperImageName: String {
        switch wallpaper {
        case "Deep Space": return "deep-space.jpg"
        case "Sakura Garden": return "sakura-garden.jpg"
        case "Emerald Coast": return "emerald-coast.jpg"
        case "Golden Dunes": return "golden-dunes.jpg"
        case "Glacier Blue": return "glacier-blue.jpg"
        case "Soft Graphite", "Ocean Mist": return ""
        case "My Photo": return "user-wallpaper.jpg"
        default: return "aurora-peaks.jpg"
        }
    }

    private var wallpaperColors: [Color] {
        switch wallpaper {
        case "Deep Space": return [Color(red: 0.02, green: 0.03, blue: 0.13), Color(red: 0.12, green: 0.08, blue: 0.30), Color(red: 0.01, green: 0.02, blue: 0.08)]
        case "Sakura Garden": return [Color(red: 0.20, green: 0.05, blue: 0.17), Color(red: 0.48, green: 0.12, blue: 0.28), Color(red: 0.08, green: 0.03, blue: 0.12)]
        case "Emerald Coast": return [Color(red: 0.01, green: 0.16, blue: 0.15), Color(red: 0.02, green: 0.42, blue: 0.36), Color(red: 0.01, green: 0.07, blue: 0.10)]
        case "Golden Dunes": return [Color(red: 0.24, green: 0.09, blue: 0.05), Color(red: 0.68, green: 0.32, blue: 0.12), Color(red: 0.12, green: 0.04, blue: 0.04)]
        case "Glacier Blue": return [Color(red: 0.03, green: 0.12, blue: 0.24), Color(red: 0.10, green: 0.42, blue: 0.58), Color(red: 0.02, green: 0.06, blue: 0.16)]
        case "Midnight City": return [Color(red: 0.015, green: 0.025, blue: 0.10), Color(red: 0.10, green: 0.16, blue: 0.32), Color(red: 0.025, green: 0.035, blue: 0.12)]
        case "Autumn Forest": return [Color(red: 0.16, green: 0.055, blue: 0.025), Color(red: 0.48, green: 0.20, blue: 0.055), Color(red: 0.08, green: 0.035, blue: 0.025)]
        case "Crimson Nebula": return [Color(red: 0.12, green: 0.015, blue: 0.10), Color(red: 0.42, green: 0.055, blue: 0.22), Color(red: 0.055, green: 0.015, blue: 0.10)]
        case "Soft Graphite": return [Color(white: 0.08), Color(white: 0.25), Color(white: 0.04)]
        case "Ocean Mist": return [Color(red: 0.02, green: 0.18, blue: 0.23), Color(red: 0.16, green: 0.49, blue: 0.53), Color(red: 0.01, green: 0.08, blue: 0.13)]
        case "Moonlit Lake": return [Color(red: 0.025, green: 0.07, blue: 0.16), Color(red: 0.12, green: 0.23, blue: 0.34), Color(red: 0.015, green: 0.035, blue: 0.10)]
        default: return [Color(red: 0.04, green: 0.09, blue: 0.24), Color(red: 0.12, green: 0.32, blue: 0.48), Color(red: 0.02, green: 0.04, blue: 0.14)]
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let isInnerDisplay = geometry.size.width >= 520
            ZStack {
            PremiumWallpaper(name: wallpaper, colors: wallpaperColors, imageName: wallpaperImageName, effects: wallpaperEffects && !reduceMotion).ignoresSafeArea()
                .opacity(selectedApp != nil && isWindowMaximized && !autoDesktop ? 0 : 1)
            ZStack {
                Group {
                    if selectedApp == nil && geometry.size.width > geometry.size.height {
                        HStack(spacing: 0) {
                            taskbar(isInnerDisplay: isInnerDisplay, vertical: true)
                                .padding(.leading, 8)
                                .padding(.trailing, 12)
                            VStack(spacing: 0) {
                                homeStatusBar
                                    .padding(.horizontal, 20)
                                    .padding(.top, 8)
                                    .padding(.bottom, 10)
                                desktopWorkspace(isInnerDisplay: isInnerDisplay)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                        }
                    } else {
                        VStack(spacing: 0) {
                            if selectedApp == nil {
                                homeStatusBar
                                    .padding(.horizontal, 20)
                                    .padding(.top, 8)
                                    .padding(.bottom, 10)
                            }
                            desktopWorkspace(isInnerDisplay: isInnerDisplay)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            if selectedApp == nil {
                                taskbar(isInnerDisplay: isInnerDisplay, vertical: false)
                                    .padding(.horizontal, 24)
                                    .padding(.top, 8)
                                    .padding(.bottom, 7)
                            }
                        }
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            // Home grid overflow must never shift an open window.
            .overlay {
                ZStack { appWindows(in: geometry) }
            }
            .clipped()
            .simultaneousGesture(TapGesture(count: 3).onEnded {
                if selectedApp != nil { closeApp() }
            })
            .foregroundStyle(.white)

            quickPanelOverlay
            notificationCentreOverlay
            appSwitcherOverlay
            handTrackingOverlay
        }
        .onChange(of: handTracking.isRunning) { _, running in
                if running && selectedApp == "Hand Control" {
                    minimizedApps.insert("Hand Control")
                    selectedApp = nil
                }
            }
            .onChange(of: handTracking.gestureSequence) { _, _ in
                if handTracking.lastGesture == .openPalm {
                    selectedApp = nil
                    minimizedApps.removeAll()
                    showLauncher = false
                    showQuickPanel = false
                    showNotifications = false
                } else if handTracking.lastGesture == .pinch {
                    if selectedApp == nil {
                        handTap(at: handTracking.normalizedPoint, size: geometry.size, isInnerDisplay: isInnerDisplay)
                    } else {
                        let point = handTracking.normalizedPoint
                        if !isWindowMaximized && point.y > 0.055 && point.y < 0.19 {
                            if !activateHandControl(at: point, size: geometry.size) { isHandDraggingWindow = true }
                        } else {
                            _ = activateHandControl(at: point, size: geometry.size)
                        }
                    }
                }
            }
            .onChange(of: handTracking.normalizedPoint) { oldPoint, newPoint in
                guard handTracking.isPinching, isHandDraggingWindow, selectedApp != nil else { return }
                let dx = (newPoint.x - oldPoint.x) * geometry.size.width
                let dy = (newPoint.y - oldPoint.y) * geometry.size.height
                windowOffset = CGSize(width: windowOffset.width + dx, height: windowOffset.height + dy)
            }
            .onChange(of: handTracking.isPinching) { _, pinching in
                if !pinching {
                    isHandDraggingWindow = false
                    dragStart = windowOffset
                }
            }
        }
        .onChange(of: selectedApp) { _, app in
            if app == "Browser" { browserAlive = true }
            if app == nil { secondary = nil; showingAI = false }
        }
        .onChange(of: secondary) { _, app in if app == "Browser" { browserAlive = true } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in
            cached = []
            if selectedApp != "Browser" && secondary != "Browser" { browserAlive = false }
            if !showingAI && selectedApp != "AI Agent" && secondary != "AI Agent" { aiLoaded = false }
            WallpaperCache.images.removeAllObjects()
        }
        .onChange(of: quickSwitcherEnabled) { _, enabled in if !enabled { showSwitchSheet = false } }
        .onChange(of: miniAppsEnabled) { _, _ in syncAppAvailability() }
        .onChange(of: installedMini) { _, _ in syncAppAvailability() }

        .sheet(isPresented: $showSwitchSheet) { switchSheet }
        .sheet(isPresented: $editingHome) { layoutEditor }
        .onChange(of: allowSplit) { _, allowed in
            if !allowed {
                if secondary == "Settings" { selectedApp = "Settings" }
                secondary = nil
            }
        }
        .onChange(of: allowCache) { _, allowed in if !allowed { cached = [] } }
        .onChange(of: showingAI) { _, shown in if shown { aiLoaded = true } }
        .onChange(of: selectedApp) { _, app in if app == "AI Agent" { aiLoaded = true } }
        .onChange(of: secondary) { _, app in if app == "AI Agent" { aiLoaded = true } }
        .onChange(of: quickAI) { _, allowed in if !allowed { showingAI = false } }
        .statusBarHidden(fullScreen)
        .persistentSystemOverlays(fullScreen ? .hidden : .automatic)
        .tint(themeAccent)
        // Keep controls inside the safe area while extending the surface to the edges.
        .background {
            if selectedApp != nil && isWindowMaximized {
                Color(uiColor: .systemBackground).ignoresSafeArea()
            }
        }
    }


    private var homeStatusBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Thompsons").font(.system(size: 23, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.65)
                Button { editingHome = true } label: {
                    HStack(spacing: 6) {
                        Label("Edit", systemImage: "pencil")
                        Text(Date.now.formatted(.dateTime.month(.abbreviated).day()))
                    }.lineLimit(1).minimumScaleFactor(0.75).padding(.vertical, 5)
                }.buttonStyle(.plain).accessibilityLabel("Edit Home Screen")
                    .font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.72))
            }
            Spacer()
            Button { showLauncher = true; launcherSearch = "" } label: {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 42, height: 42)
                    .background(.ultraThinMaterial, in: Circle())
            }.buttonStyle(.plain).accessibilityLabel("App Library")
            Button { showNotifications.toggle(); showQuickPanel = false } label: {
                Image(systemName: "bell.badge")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 42, height: 42)
                    .background(.ultraThinMaterial, in: Circle())
            }.buttonStyle(.plain).accessibilityLabel("Notifications")
            Button { showQuickPanel.toggle(); showNotifications = false } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 42, height: 42)
                    .background(.ultraThinMaterial, in: Circle())
            }.buttonStyle(.plain).accessibilityLabel("Control Centre")
        }
        .foregroundStyle(.white)
    }

    @ViewBuilder
    private var quickPanelOverlay: some View {
        if showQuickPanel {
            VStack(alignment: .leading, spacing: 16) {
                HStack { Text("Control Centre").font(.headline); Spacer(); Button { showQuickPanel = false } label: { Image(systemName: "xmark.circle.fill") } }
                VStack(alignment: .leading, spacing: 8) {
                    Label("Screen brightness", systemImage: "sun.max.fill")
                    Slider(value: Binding(get: { Double(UIScreen.main.brightness) }, set: { UIScreen.main.brightness = CGFloat($0) }), in: 0...1)
                }
                Toggle("Reduce animations", isOn: $reduceMotion).tint(.cyan)
                Toggle("Thompsons focus preference", isOn: $focusEnabled).tint(.cyan)
                Text("Wi-Fi, Bluetooth and iOS Focus are controlled by iPhone. Thompsons OS cannot switch those system settings directly.")
                    .font(.caption).foregroundStyle(.secondary)
                Divider().overlay(.white.opacity(0.15))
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
                Divider().overlay(.white.opacity(0.15))
                Text("Personalisation").font(.subheadline.weight(.semibold))
                Picker("Desktop layout", selection: $desktopLayout) {
                    Text("Adaptive").tag("Adaptive")
                    Text("Compact").tag("Compact")
                    Text("Spacious").tag("Spacious")
                }.pickerStyle(.segmented)
                HStack { Text("Icon size"); Slider(value: $iconScale, in: 0.75...1.35, step: 0.05) }
                Toggle("Taskbar app labels", isOn: $showTaskbarLabels).tint(.cyan)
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
    }

    @ViewBuilder
    private var notificationCentreOverlay: some View {
        if showNotifications {
        VStack(alignment: .leading, spacing: 14) {
        HStack { Text("Notification centre").font(.headline); Spacer(); Button { showNotifications = false } label: { Image(systemName: "xmark.circle.fill") } }
        VStack(alignment: .leading, spacing: 10) {
        Label("Notification centre", systemImage: "bell.badge.fill").font(.subheadline.weight(.semibold))
        if noticesEnabled && notices > 0 {
            Button("AI replies: \(notices) · Open chat") { notices = 0; showNotifications = false; open("AI Agent") }
            Button("Clear notifications") { notices = 0 }
        }
        Text("Your Thompsons OS activity and quick actions appear here. iOS push notifications are not mirrored into this panel.")
        .font(.caption).foregroundStyle(.secondary)
        HStack {
        Label("Display", systemImage: "sun.max")
        Spacer()
        Text(showClock ? "Clock on" : "Clock off").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 13))
        Text("Recent apps").font(.subheadline.weight(.semibold))
        ForEach(recentApps.prefix(4), id: \.self) { app in
        Button { open(app); showNotifications = false } label: { Label(app, systemImage: icon(for: app)).frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.plain)
        }
        if recentApps.isEmpty { Text("Apps you open will appear here.").font(.caption).foregroundStyle(.secondary) }
        }
        .padding(18).foregroundStyle(.white)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22))
        .padding(.horizontal, 18).frame(maxHeight: .infinity, alignment: .top).padding(.top, 56)
        }
    }

    @ViewBuilder
    private var appSwitcherOverlay: some View {
        if showAppSwitcher {
        VStack(alignment: .leading, spacing: 14) {
        HStack { Text("App switcher").font(.headline); Spacer(); Button { showAppSwitcher = false } label: { Image(systemName: "xmark.circle.fill") } }
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
        ForEach(recentApps, id: \.self) { app in
        Button { open(app); showAppSwitcher = false } label: {
        VStack(spacing: 9) { Image(systemName: icon(for: app)).font(.system(size: 25)); Text(app).font(.subheadline.weight(.medium)); Text(selectedApp == app ? "Open now" : "Switch to app").font(.caption2).foregroundStyle(.secondary) }
        .frame(maxWidth: .infinity).padding(16).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain)
        }
        }
        if recentApps.isEmpty { Text("Open an app to add it to the switcher.").font(.caption).foregroundStyle(.secondary) }
        }.padding(18).foregroundStyle(.white).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22)).padding(.horizontal, 18).frame(maxHeight: .infinity, alignment: .top).padding(.top, 56)
        }
        }

    private var switchSheet: some View {
        NavigationStack {
            List {
                if allowSplit {
                    Section("Split layout") {
                        Picker("Direction", selection: $splitAxis) {
                            ForEach(["Automatic","Horizontal","Vertical"], id: \.self) { Text($0) }
                        }
                        Text("Horizontal requires at least 480 points of available width.").font(.caption)
                        if let current = selectedApp {
                            Menu("Add or replace second app") {
                                ForEach(apps.filter { $0 != current && $0 != "Dot" && $0 != "Linux Apps" }, id: \.self) { app in
                                    Button(app) { secondary = app; split = 0.5; showSwitchSheet = false }
                                }
                            }
                        }
                    }
                }
                Section("Switch to app") {
                    ForEach((recentApps + apps.filter { !recentApps.contains($0) }), id: \.self) { app in
                        Button { open(app); showSwitchSheet = false } label: { Label(app, systemImage: icon(for: app)) }
                    }
                }
            }.navigationTitle("App switcher")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showSwitchSheet = false } } }
        }
    }

    @ViewBuilder private func appWindows(in geometry: GeometryProxy) -> some View {
        let size = geometry.size
        let wide = splitAxis == "Vertical" ? false : (splitAxis == "Horizontal" ? size.width >= 480 : size.width >= 660)
        let paired = allowSplit && selectedApp != nil && secondary != nil && secondary != selectedApp
        let floating = autoDesktop && size.width >= 660 && !paired && selectedApp != nil
        let axis = wide ? size.width : size.height
        let limit = min(0.5, (wide ? 240 : 230) / max(axis - 14, 1))
        let share = min(1 - limit, max(limit, CGFloat(split)))
        let first = (axis - 14) * share
        let second = axis - 14 - first
        let ratio = floating ? windowScale : (isWindowMaximized ? 1 : 0.86)
        let visible = apps.filter { $0 == selectedApp || (paired && $0 == secondary) || ($0 == "AI Agent" && (showingAI || aiLoaded)) || (cached.contains($0) && $0 != "Voice Control") || ($0 == "Browser" && browserAlive) }
        ZStack {
            ForEach(visible, id: \.self) { app in
                let right = paired && secondary == app
                let active = selectedApp == app || right
                let part = max(1, right ? second : first)
                let shift = right ? (first + 14) / 2 : -(second + 14) / 2
                let popup = showingAI && app == "AI Agent" && !active
                let w = popup ? min(450, size.width * 0.94) : (paired ? (wide ? part : size.width) : size.width * ratio)
                let h = popup ? size.height * 0.85 : (paired ? (wide ? size.height : part) : max(1, size.height - (floating ? 80 : 0)) * ratio)
                let x = paired ? (wide ? shift : 0) : min((size.width-w)/2, max((w-size.width)/2, windowOffset.width))
                let y = paired ? (wide ? 0 : shift) : min((size.height-h)/2 - (floating ? 80 : 0), max((h-size.height)/2, windowOffset.height))
                AppWindow(name: app, handTracking: handTracking, isMaximized: !floating,
                    onMinimize: { if right { secondary = nil } else { minimizeApp() } },
                    onToggleMaximize: { isWindowMaximized.toggle() },
                    onClose: {
                        if app == "Browser" { browserAlive = false; cached.removeAll { $0 == app } }
                        if right { secondary = nil }
                        else if paired, let other = secondary { open(other) }
                        else { closeApp() }
                    }, onVoiceCommand: { handleVoiceCommand($0) },
                    onWindowDragChanged: { delta in
                        windowOffset = CGSize(width: dragStart.width + delta.width, height: dragStart.height + delta.height)
                    }, onWindowDragEnded: { dragStart = windowOffset },
                    partners: allowSplit ? apps.filter { $0 != app && $0 != "Dot" && $0 != "Linux Apps" } : [], paired: paired,
                    pair: { choice in selectedApp = app; secondary = choice; showingAI = false; split = 0.5 },
                    quickSwitcherEnabled: quickSwitcherEnabled, switchApps: { showSwitchSheet = true },
                    swap: { if let other = secondary, let current = selectedApp { selectedApp = other; secondary = current; split = 1 - split } },
                    equalize: { split = 0.5 })
                    .frame(width: w, height: h)
                    .background(Color(uiColor: .systemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: floating || popup ? 18 : 0))
                    .overlay(alignment: .bottomTrailing) {
                        if floating && active {
                            Image(systemName: "arrow.up.left.and.arrow.down.right").padding(10).background(.regularMaterial, in: Circle())
                                .gesture(DragGesture().onChanged { drag in
                                    if initialScale == nil { initialScale = windowScale }
                                    windowScale = min(1, max(0.55, (initialScale ?? windowScale) + 2 * drag.translation.width / size.width))
                                }.onEnded { _ in initialScale = nil })
                        }
                    }
                    .offset(x: popup ? 0 : x, y: popup ? 0 : y)
                    .opacity(active || popup ? 1 : 0)
                    .allowsHitTesting(active || popup)
                    .accessibilityHidden(!active && !popup)
                    .zIndex(popup ? 5 : (active ? 2 : 0))
            }
            if paired {
                Rectangle().fill(.regularMaterial)
                    .frame(width: wide ? 14 : size.width, height: wide ? size.height : 14)
                    .overlay { Capsule().fill(.secondary).frame(width: wide ? 4 : 44, height: wide ? 44 : 4) }
                    .contentShape(Rectangle())
                    .gesture(DragGesture().onChanged { drag in
                        if splitStart == nil { splitStart = share }
                        let delta = wide ? drag.translation.width : drag.translation.height
                        split = Double(min(1-limit,max(limit,(splitStart ?? share) + delta / max(1,axis-14))))
                    }.onEnded { _ in splitStart = nil })
                    .offset(x: wide ? first+7-size.width/2 : 0, y: wide ? 0 : first+7-size.height/2).zIndex(3)
            }
            if floating && !showingAI {
                HStack(spacing: 14) {
                    Button { minimizeApp() } label: { Image(systemName: "house.fill").frame(width: 40,height: 40) }
                    ForEach(dockApps, id: \.self) { item in dockIconButton(item, size: 38) }
                }.padding(8).background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 5).frame(maxHeight: .infinity,alignment: .bottom).zIndex(3)
            }
            if showingAI {
                Color.black.opacity(0.45).onTapGesture { showingAI = false }.zIndex(4)
            }
            if (quickAI || showingAI) && selectedApp != "AI Agent" && secondary != "AI Agent" {
                Button { showingAI.toggle() } label: {
                    Image(systemName: showingAI ? "xmark" : "sparkles").font(.headline).frame(width: 44,height: 44)
                        .background(themeAccent.gradient, in: Circle()).foregroundStyle(.white)
                }.accessibilityLabel(showingAI ? "Dismiss AI" : "Ask AI Agent")
                .contextMenu { Button("Switch side") { aiLeft.toggle() } }
                .padding(8).frame(maxWidth: .infinity,maxHeight: .infinity,alignment: aiLeft ? .leading : .trailing).zIndex(6)
            }
        }.frame(width: size.width,height: size.height)
    }

    @ViewBuilder
    private var handTrackingOverlay: some View {
        if handTracking.isRunning {
            VStack(alignment: .trailing, spacing: 8) {
                HandCameraPreview(session: handTracking.captureSession)
                    .frame(width: 132, height: 82).clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.45), lineWidth: 1))
                Text("HAND CONTROL ACTIVE").font(.system(size: 8, weight: .bold, design: .rounded)).tracking(1)
            }
            .padding(.top, 12).padding(.trailing, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .allowsHitTesting(false).zIndex(39)
            GeometryReader { pointerGeometry in
                Circle().fill(Color.cyan.opacity(0.22)).frame(width: 42, height: 42)
                    .overlay(Circle().stroke(.white, lineWidth: 2).padding(5))
                    .overlay(Circle().fill(handTracking.isPinching ? Color.green : Color.cyan).frame(width: 8, height: 8))
                    .position(x: handTracking.normalizedPoint.x * pointerGeometry.size.width, y: handTracking.normalizedPoint.y * pointerGeometry.size.height)
                    .allowsHitTesting(false)
            }
            .zIndex(40)
        }
    }

    private func desktopWorkspace(isInnerDisplay: Bool) -> some View {
        GeometryReader { area in
        let gap: CGFloat = isInnerDisplay ? 24 : 13
        let available = area.size.width - (isInnerDisplay ? 68 : 40)
        let capacity = max(1, Int((available + gap) / (59 + gap)))
        let count = min(capacity, homeColumns == 0 ? (isInnerDisplay ? 6 : 4) : homeColumns)
        let columns = Array(repeating: GridItem(.flexible(), spacing: gap), count: max(1, count))
        ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                if !showLauncher {
                    if homeWidget && !below { dayCard }
                    LazyVGrid(columns: columns, spacing: isInnerDisplay ? 24 : 19) {
                        homeItems
                    }
                    .padding(.top, 4)
                    if homeWidget && below { dayCard }
                } else {
                    VStack(alignment: .leading, spacing: 15) {
                        HStack {
                            Text("App Library").font(.system(size: 27, weight: .bold, design: .rounded))
                            Spacer()
                            Button { showLauncher = false; launcherSearch = "" } label: {
                                Image(systemName: "xmark").font(.system(size: 14, weight: .bold))
                                    .frame(width: 34, height: 34).background(.ultraThinMaterial, in: Circle())
                            }.buttonStyle(.plain)
                        }
                        HStack(spacing: 10) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            TextField("Search your apps", text: $launcherSearch)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                            if !launcherSearch.isEmpty {
                                Button { launcherSearch = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            }
                        }
                        .padding(13).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 15))
                        LazyVGrid(columns: columns, spacing: isInnerDisplay ? 24 : 19) {
                            ForEach(apps.filter { launcherSearch.isEmpty || $0.localizedCaseInsensitiveContains(launcherSearch) }, id: \.self) { app in
                                desktopIcon(app, large: true)
                            }
                        }
                        if !recentApps.isEmpty {
                            Divider().overlay(.white.opacity(0.2))
                            Text("Recently opened").font(.subheadline.weight(.semibold))
                            HStack(spacing: 12) {
                                ForEach(recentApps.prefix(5), id: \.self) { app in
                                    Button { open(app) } label: {
                                        VStack(spacing: 6) {
                                            Image(systemName: icon(for: app)).font(.system(size: 19))
                                            Text(app).font(.caption2).lineLimit(1)
                                        }.frame(maxWidth: .infinity)
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(18)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 27, style: .continuous))
                }
            }
            .padding(.horizontal, isInnerDisplay ? 34 : 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        }
    }

    private func taskbar(isInnerDisplay: Bool, vertical: Bool) -> some View {
        let pinned = Array(dockApps.prefix(isInnerDisplay ? 6 : 4))
        return Group {
            if vertical {
                VStack(spacing: 17) {
                    ForEach(pinned, id: \.self) { app in dockIconButton(app, size: 43) }
                    appLibraryDockButton(size: 43)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 17)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.16), lineWidth: 1))
                .shadow(color: .black.opacity(0.20), radius: 18, y: 8)
            } else {
                HStack(spacing: isInnerDisplay ? 18 : 20) {
                    ForEach(pinned, id: \.self) { app in dockIconButton(app, size: isInnerDisplay ? 48 : 46) }
                    appLibraryDockButton(size: 46)
                }
                .padding(.horizontal, 17)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.16), lineWidth: 1))
                .shadow(color: .black.opacity(0.20), radius: 18, y: 8)
            }
        }
        .frame(maxWidth: vertical ? nil : .infinity, maxHeight: vertical ? .infinity : nil)
    }

    private func dockIconButton(_ app: String, size: CGFloat) -> some View {
        Button { open(app) } label: {
            VStack(spacing: 3) {
                Image(systemName: icon(for: app))
                    .font(.system(size: 22, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: size, height: size)
                    .background(selectedApp == app ? themeAccent.opacity(0.28) : .white.opacity(0.10),
                                in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                if selectedApp == app {
                    Capsule().fill(themeAccent).frame(width: 13, height: 3)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open \(app)")
    }

    private func appLibraryDockButton(size: CGFloat) -> some View {
        Button {
            showLauncher = true
            launcherSearch = ""
        } label: {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 21, weight: .semibold))
                .frame(width: size, height: size)
                .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("App Library")
    }

    private func animate(_ action: () -> Void) {
        if reduceMotion { action() } else { withAnimation(.spring(response: 0.35)) { action() } }
    }
    private func handleVoiceCommand(_ input: String) {
        let raw = input.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let command = raw.lowercased()
        if command.hasPrefix("ask ai agent ") {
            aiLoaded = true
            open("AI Agent")
            let question = String(raw.dropFirst("ask ai agent ".count))
            DispatchQueue.main.async { agentVoiceRequest = question }
        } else if command == "open ai agent" {
            open("AI Agent")
        } else if command == "open clipboard" || command == "open clipboard manager" {
            open("Clipboard")
        } else if command == "open weather" || command == "show weather" {
            open("Widgets")
        } else if command.hasPrefix("search web for ") || command.hasPrefix("search for ") || command.hasPrefix("look up ") || command.hasPrefix("find online ") || command.hasPrefix("find a stream for ") || command.hasPrefix("where can i watch ") {
            let prefixes = ["search web for ", "search for ", "look up ", "find online ", "find a stream for ", "where can i watch "]
            var query = command
            if let prefix = prefixes.first(where: { query.hasPrefix($0) }) { query = String(query.dropFirst(prefix.count)) }
            if query.contains("stream") || query.contains("live tv") || query.contains("watch ") { query += " official legal streaming options" }
            let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
            browserRequest = "https://www.google.com/search?q=" + encoded
            open("Browser")
        } else         if command.contains("go home") || command == "home" || command.contains("show desktop") {
            selectedApp = nil; minimizedApps.removeAll(); showLauncher = false
        } else if command.contains("start hand tracking") || command.contains("start hand control") {
            open("Hand Control")
            handTracking.start()
        } else if command.contains("open hand control") {
            open("Hand Control")
        } else if command.contains("stop hand control") || command.contains("stop hand tracking") || command.contains("disable hand tracking") {
            handTracking.stop()
        } else if command.contains("open launcher") || command.contains("show apps") {
            showLauncher = true; selectedApp = nil
        } else if command.contains("show notification") || command.contains("open notification") {
            showNotifications = true; showQuickPanel = false
        } else if command.contains("quick settings") || command.contains("quick panel") {
            showQuickPanel = true; showNotifications = false
        } else if command.contains("maximise window") || command.contains("maximize window") {
            isWindowMaximized = true
            windowOffset = .zero
            dragStart = .zero
        } else if command.contains("restore window") || command.contains("unmaximise window") || command.contains("unmaximize window") {
            isWindowMaximized = false
        } else if command.contains("close app") || command == "close" {
            closeApp()
        } else if command.contains("minimise") || command.contains("minimize") {
            minimizeApp()
        } else if command.contains("open ") {
            let requested = command.replacingOccurrences(of: "open ", with: "", options: [.anchored]).trimmingCharacters(in: .whitespaces)
            let match = apps.first { $0.lowercased() == requested || $0.lowercased().replacingOccurrences(of: " ", with: "") == requested.replacingOccurrences(of: " ", with: "") }
            if let match { open(match) }
        }
    }
    private func handTap(at point: CGPoint, size: CGSize, isInnerDisplay: Bool) {
        guard size.width > 0, size.height > 0 else { return }
        let x = max(0, min(0.999, point.x))
        let y = max(0, min(0.999, point.y))
        let index: Int
        if isInnerDisplay {
            let column = min(2, Int(x * 3))
            let row = max(0, Int((y - 0.12) / 0.17))
            index = row * 3 + column
        } else {
            let row = max(0, Int((y - 0.10) / 0.18))
            index = x < 0.5 ? row : orderedApps.count - min(4, orderedApps.count) + row
        }
        if orderedApps.indices.contains(index) { open(orderedApps[index]) }
    }
    @discardableResult
    private func activateHandControl(at normalizedPoint: CGPoint, size: CGSize) -> Bool {
        guard size.width > 0, size.height > 0 else { return false }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        guard let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first else { return false }
        let localPoint = CGPoint(x: normalizedPoint.x * size.width, y: normalizedPoint.y * size.height)
        let screenPoint = window.convert(localPoint, to: nil)
        var matches: [(NSObject, CGFloat)] = []
        func inspect(_ element: Any) {
            if let view = element as? UIView {
                if view.isHidden || view.alpha < 0.01 || !view.isUserInteractionEnabled { return }
                if view.isAccessibilityElement && view.accessibilityFrame.contains(screenPoint) {
                    matches.append((view, view.accessibilityFrame.width * view.accessibilityFrame.height))
                }
                if let children = view.accessibilityElements {
                    children.forEach { inspect($0) }
                }
                view.subviews.forEach { inspect($0) }
            } else if let accessible = element as? UIAccessibilityElement {
                if accessible.accessibilityFrame.contains(screenPoint) { matches.append((accessible, accessible.accessibilityFrame.width * accessible.accessibilityFrame.height)) }
            }
        }
        inspect(window)
        if let target = matches.sorted(by: { $0.1 < $1.1 }).first?.0 {
            _ = target.accessibilityActivate()
            UISelectionFeedbackGenerator().selectionChanged()
            return true
        }
        return false
    }

    private func syncAppAvailability() {
        recentApps.removeAll { !apps.contains($0) }
        cached.removeAll { !apps.contains($0) }
        minimizedApps = Set(minimizedApps.filter { apps.contains($0) })
        if let other = secondary, !apps.contains(other) { secondary = nil }
        if let current = selectedApp, !apps.contains(current) { selectedApp = nil }
    }
    private func open(_ app: String) {
        guard apps.contains(app) else { return }
        if app == "Dot" {
            showLauncher = false
            showSwitchSheet = false
            if let url = URL(string: "https://chatgpt.com/dots") { openURL(url) }
            return
        }
        if app == "Linux Apps", let openLinuxApps {
            showingAI = false
            showLauncher = false
            showSwitchSheet = false
            handTracking.stop()
            openLinuxApps()
            return
        }
        showingAI = false
        secondary = nil
        if allowCache, let old = selectedApp, old != app { cached = Array(([old] + cached.filter { $0 != old && $0 != app }).prefix(2)) }
        cached.removeAll { $0 == app }
        if app != "Hand Control" { handTracking.stop() }
        recentApps.removeAll { $0 == app }
        recentApps.insert(app, at: 0)
        recentApps = Array(recentApps.prefix(12))
        minimizedApps.remove(app)
        selectedApp = app
        isWindowMaximized = true
        showLauncher = false
        windowOffset = .zero
        dragStart = .zero
    }
    private func desktopIcon(_ app: String, large: Bool = false) -> some View {
        Button { open(app) } label: {
            VStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: large ? 19 : 15, style: .continuous)
                        .fill(LinearGradient(colors: iconAppearance == "Outline" ? [.black.opacity(0.38), .black.opacity(0.18)] : (iconAppearance == "Solid" ? [themeAccent, themeAccent] : [themeAccent.opacity(0.95), themeAccent.opacity(0.48), .white.opacity(0.16)]),
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    RoundedRectangle(cornerRadius: large ? 19 : 15, style: .continuous)
                        .stroke(.white.opacity(0.30), lineWidth: 1)
                    Image(systemName: icon(for: app))
                        .font(.system(size: (large ? 29 : 23) * CGFloat(iconScale), weight: .semibold))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                }
                .frame(width: large ? 59 : 52, height: large ? 59 : 52)
                Text(app)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1).minimumScaleFactor(0.78)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.65), radius: 4, y: 1)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .draggable(app)
        .dropDestination(for: String.self) { items, _ in
            guard let source = items.first else { return false }
            moveApp(source, before: app)
            return true
        }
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
                Image(systemName: icon(for: app)).font(.system(size: (large ? 20 : 17) * CGFloat(iconScale)))
                if showTaskbarLabels { Text(app).font(.system(size: 8)).lineLimit(1) }
                Capsule().fill(selectedApp == app ? .white : (minimizedApps.contains(app) ? themeAccent : .clear)).frame(width: 15, height: 3)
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
        if allowIcons, let symbol = mapped(symbols)[app], !symbol.isEmpty { return symbol }
        if let i = MiniCatalogue.names.firstIndex(of: app) { return MiniCatalogue.icons[i] }
        if app == "Dot" { return "circle.fill" }
        if app == "Linux Apps" { return "terminal.fill" }
        if app == "AI Agent" { return "sparkles" }
        if app == "Clipboard" { return "doc.on.clipboard.fill" }
        if app == "Voice Control" { return "waveform" }
        if app == "Hand Control" { return "hand.point.up.left.fill" }
        if app == "YouTube" { return "play.rectangle.fill" }
        if app == "Flixed" { return "tv.fill" }
        switch theme {
        case "Cyber Neon":
            switch app { case "Files": return "externaldrive.fill"; case "Browser": return "network"; case "Gallery": return "sparkles.rectangle.stack.fill"; case "Settings": return "slider.horizontal.3"; case "Store": return "bag.fill"; case "Widgets": return "square.grid.2x2.fill"; case "Personalisation": return "paintpalette.fill"; case "Terminal": return "chevron.left.forwardslash.chevron.right"; default: return "atom" }
        case "Sakura Bloom", "Rose Gold":
            switch app { case "Files": return "folder.circle.fill"; case "Browser": return "safari.fill"; case "Gallery": return "photo.artframe"; case "Settings": return "gearshape.2.fill"; case "Store": return "bag.fill"; case "Widgets": return "calendar"; case "Personalisation": return "paintpalette.fill"; case "Terminal": return "curlybraces"; default: return "heart.text.square.fill" }
        case "Emerald Isle":
            switch app { case "Files": return "leaf.fill"; case "Browser": return "globe.europe.africa.fill"; case "Gallery": return "mountain.2.fill"; case "Settings": return "switch.2"; case "Store": return "bag.fill"; case "Widgets": return "square.grid.2x2.fill"; case "Personalisation": return "paintpalette.fill"; case "Terminal": return "terminal.fill"; default: return "info.square.fill" }
        case "Solar Flare", "Desert Dusk":
            switch app { case "Files": return "archivebox.fill"; case "Browser": return "safari.fill"; case "Gallery": return "sun.horizon.fill"; case "Settings": return "sun.max.fill"; case "Store": return "bag.fill"; case "Widgets": return "calendar"; case "Personalisation": return "paintpalette.fill"; case "Terminal": return "command"; default: return "sparkle" }
        case "Arctic Glow", "Ocean Luxe":
            switch app { case "Files": return "shippingbox.fill"; case "Browser": return "globe.americas.fill"; case "Gallery": return "water.waves"; case "Settings": return "gearshape.fill"; case "Store": return "bag.fill"; case "Widgets": return "square.grid.2x2.fill"; case "Personalisation": return "paintpalette.fill"; case "Terminal": return "chevron.left.forwardslash.chevron.right"; default: return "info.circle.fill" }
        case "Royal Amethyst":
            switch app { case "Files": return "folder.badge.gearshape"; case "Browser": return "globe"; case "Gallery": return "sparkles"; case "Settings": return "gearshape.2"; case "Store": return "bag.fill"; case "Widgets": return "calendar"; case "Personalisation": return "paintpalette.fill"; case "Terminal": return "terminal"; default: return "crown.fill" }
        default:
            switch app { case "Files": return "folder.fill"
        case "Clipboard": return "doc.on.clipboard.fill"; case "Browser": return "globe"; case "Gallery": return "photo.on.rectangle"; case "Settings": return "gearshape.fill"; case "Store": return "bag.fill"; case "Widgets": return "square.grid.2x2.fill"; case "Personalisation": return "paintpalette.fill"; case "Terminal": return "terminal.fill"; default: return "info.circle.fill" }
        }
    }
}
private enum WallpaperCache {
    static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        cache.countLimit = 2
        return cache
    }()
    static var photoURL: URL {
        URL.applicationSupportDirectory.appending(path: "ThompsonsOS-Wallpaper", directoryHint: .isDirectory).appending(path: "user-wallpaper.jpg")
    }
    static func savePhoto(_ data: Data) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048
              ] as CFDictionary),
              let jpeg = UIImage(cgImage: cg).jpegData(compressionQuality: 0.9) else { throw CocoaError(.fileReadCorruptFile) }
        try FileManager.default.createDirectory(at: photoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try jpeg.write(to: photoURL, options: .atomic)
        images.removeObject(forKey: "user-wallpaper.jpg")
    }
    static func image(_ name: String) -> UIImage? {
        guard !name.isEmpty else { return nil }
        let key = name as NSString
        if let cached = images.object(forKey: key) { return cached }
        let url = name == "user-wallpaper.jpg" ? photoURL : Bundle.main.bundleURL.appendingPathComponent("Wallpapers").appendingPathComponent(name)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 2048
              ] as CFDictionary) else { return nil }
        let image = UIImage(cgImage: cg)
        images.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
        return image
    }
}

struct PremiumWallpaper: View {
    let name: String
    let colors: [Color]
    let imageName: String
    let effects: Bool

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                if let image = WallpaperCache.image(imageName) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: size.width, height: size.height)
                        .clipped()
                        .overlay {
                            LinearGradient(stops: [
                                .init(color: .black.opacity(0.12), location: 0),
                                .init(color: .clear, location: 0.34),
                                .init(color: .black.opacity(0.18), location: 0.68),
                                .init(color: .black.opacity(0.56), location: 1)
                            ], startPoint: .top, endPoint: .bottom)
                        }
                }
                if effects {
                Circle().fill(colors[1].opacity(0.52)).frame(width: size.width * 0.72).blur(radius: 48)
                    .offset(x: size.width * 0.30, y: -size.height * 0.28)
                Circle().fill(colors[0].opacity(0.62)).frame(width: size.width * 0.58).blur(radius: 42)
                    .offset(x: -size.width * 0.34, y: size.height * 0.22)
                Canvas { context, canvasSize in
                    if name == "Deep Space" || name == "Aurora Peaks" || name == "Glacier Blue" {
                        for i in 0..<95 {
                            let x = CGFloat((i * 73 + 19) % 997) / 997 * canvasSize.width
                            let y = CGFloat((i * 137 + 41) % 991) / 991 * canvasSize.height
                            let d: CGFloat = i % 9 == 0 ? 2.4 : 1.1
                            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(.white.opacity(i % 9 == 0 ? 0.72 : 0.30)))
                        }
                    }
                    if name == "Aurora Peaks" || name == "Glacier Blue" {
                        for band in 0..<4 {
                            var aurora = Path()
                            let y = canvasSize.height * (0.22 + CGFloat(band) * 0.055)
                            aurora.move(to: CGPoint(x: 0, y: y))
                            aurora.addCurve(to: CGPoint(x: canvasSize.width, y: y - 18), control1: CGPoint(x: canvasSize.width * 0.28, y: y - 90 - CGFloat(band * 8)), control2: CGPoint(x: canvasSize.width * 0.68, y: y + 70))
                            context.stroke(aurora, with: .color([Color.cyan, Color.mint, Color.teal, Color.purple][band].opacity(0.20)), style: StrokeStyle(lineWidth: 24 - CGFloat(band * 3), lineCap: .round))
                        }
                    }
                    if name == "Sakura Garden" {
                        for i in 0..<38 {
                            let x = CGFloat((i * 83 + 17) % 991) / 991 * canvasSize.width
                            let y = CGFloat((i * 127 + 29) % 983) / 983 * canvasSize.height
                            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 5, height: 9)), with: .color(Color.pink.opacity(0.22)))
                        }
                    }
                    if name == "Emerald Coast" || name == "Golden Dunes" {
                        for band in 0..<5 {
                            var wave = Path()
                            let y = canvasSize.height * (0.56 + CGFloat(band) * 0.075)
                            wave.move(to: CGPoint(x: 0, y: y))
                            wave.addCurve(to: CGPoint(x: canvasSize.width, y: y + 12), control1: CGPoint(x: canvasSize.width * 0.32, y: y - 34), control2: CGPoint(x: canvasSize.width * 0.68, y: y + 36))
                            context.stroke(wave, with: .color(.white.opacity(0.09)), lineWidth: 2)
                        }
                    }
                }
                VStack {
                    Spacer()
                    HStack(alignment: .bottom, spacing: -18) {
                        mountain(height: size.height * 0.28, color: colors[2].opacity(0.48), width: size.width * 0.76)
                        mountain(height: size.height * 0.38, color: colors[0].opacity(0.70), width: size.width * 0.78).offset(y: 18)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                }
                LinearGradient(colors: [.clear, .black.opacity(0.12), .black.opacity(0.34)], startPoint: .center, endPoint: .bottom)
            }
            .frame(width: size.width, height: size.height)
            .clipped()
        }
    }

    private func mountain(height: CGFloat, color: Color, width: CGFloat) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: height * 0.45, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: height * 0.30)
            .fill(LinearGradient(colors: [color.opacity(0.55), color], startPoint: .top, endPoint: .bottom))
            .frame(width: width, height: height)
            .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.06)).frame(height: 1) }
    }
}

struct AppSheet: Identifiable {
    let name: String
    var id: String { name }
    init(_ name: String) { self.name = name }
}

struct AppWindow: View {
    @AppStorage("expandAppContent") private var expandAppContent = false
    let name: String
    let handTracking: HandTrackingManager
    let isMaximized: Bool
    let onMinimize: () -> Void
    let onToggleMaximize: () -> Void
    let onClose: () -> Void
    let onVoiceCommand: (String) -> Void
    let onWindowDragChanged: (CGSize) -> Void
    let onWindowDragEnded: () -> Void
    let partners: [String]
    let paired: Bool
    let pair: (String?) -> Void
    let quickSwitcherEnabled: Bool
    let switchApps: () -> Void
    let swap: () -> Void
    let equalize: () -> Void

    private var appSymbol: String {
        switch name {
        case "Files": return "folder.fill"
        case "Browser": return "globe"
        case "YouTube": return "play.rectangle.fill"
        case "Flixed": return "tv.fill"
        case "Gallery": return "photo.on.rectangle"
        case "Settings": return "gearshape.fill"
        case "Store": return "bag.fill"
        case "Widgets": return "square.grid.2x2.fill"
        case "Personalisation": return "paintpalette.fill"
        case "AI Agent": return "sparkles"
        case "Voice Control": return "waveform"
        case "Hand Control": return "hand.point.up.left.fill"
        case "Terminal": return "terminal.fill"
        default: return "info.circle.fill"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if name != "AI Agent" || paired || !isMaximized {
                HStack(spacing: 12) {
                    Button(action: onClose) {
                        HStack(spacing: 5) {
                            Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                            Text("Home").font(.system(size: 16, weight: .regular))
                        }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
                    Text(name).font(.system(size: 17, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Menu {
                        if !partners.isEmpty {
                        Menu("Split with") {
                            ForEach(partners, id: \.self) { partner in Button(partner) { pair(partner) } }
                        }
                        }
                        if paired {
                            Button("Swap panes", systemImage: "arrow.left.arrow.right", action: swap)
                            Button("Equal split", action: equalize)
                            Button("Keep only this app") { pair(nil) }
                        }
                        if quickSwitcherEnabled { Button("Switch apps", systemImage: "square.on.square", action: switchApps) }
                        Button("Minimise to Home", systemImage: "house") { onMinimize() }
                        Button("Close App", systemImage: "xmark", role: .destructive) { onClose() }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 21, weight: .medium))
                            .frame(width: 34, height: 34)
                            .contentShape(Rectangle())
                    }
                    .foregroundStyle(.primary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .simultaneousGesture(DragGesture().onChanged { drag in
                    if !isMaximized { onWindowDragChanged(drag.translation) }
                }.onEnded { _ in if !isMaximized { onWindowDragEnded() } })
                Divider().overlay(.primary.opacity(0.06))
            }
            Group {
                switch name {
                case "Notes": MiniNotes()
                case "Calculator": MiniCalculator()
                case "Timer": MiniTimer()
                case "Files": FilesPanel()
                case "Clipboard": ClipboardPanel()
                case "Browser": BrowserPanel()
                case "YouTube": YouTubePanel()
                case "Flixed": FlixedPanel()
                case "Gallery": GalleryPanel()
                case "Settings": SettingsPanel()
                case "Store": StorePanel()
                case "Widgets": WidgetsPanel()
                case "Personalisation": PersonalisationPanel()
                case "AI Agent": AIAgentPanel(onCommand: onVoiceCommand)
                case "Voice Control": VoiceControlPanel(onCommand: onVoiceCommand)
                case "Hand Control": HandControlPanel(tracker: handTracking)
                case "Terminal": TerminalPanel()
                default: AboutPanel()
                }
            }
            .ignoresSafeArea(.container, edges: expandAppContent ? .horizontal : [])
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(uiColor: .systemBackground))
    }
}



@MainActor
final class VoiceCommandRecognizer: ObservableObject {
    @Published var transcript = ""
    @Published var isListening = false
    @Published var status = "Ready to listen"
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-GB"))
    private let audioEngine = AVAudioEngine()
    private var generation = UUID()
    private var installed = false
    private var previous: (AVAudioSession.Category, AVAudioSession.Mode, AVAudioSession.CategoryOptions)?
    private var active = false
    @Published var requesting = false
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    var onFinalTranscript: ((String) -> Void)?

    @MainActor func start() {
        guard !isListening, !requesting else { return }
        guard Bundle.main.object(forInfoDictionaryKey: "NSMicrophoneUsageDescription") != nil,
              Bundle.main.object(forInfoDictionaryKey: "NSSpeechRecognitionUsageDescription") != nil else {
            status = "Host permission information unavailable. Use the command field below."
            return
        }
        let id = UUID()
        generation = id
        requesting = true
        status = "Requesting permissions…"
        Task { @MainActor [weak self] in
            let speech = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
            }
            guard let self, generation == id else { return }
            defer { if generation == id { requesting = false } }
            guard speech == .authorized else { status = "Speech recognition unavailable. Check Speech Recognition in iPhone privacy settings."; return }
            let granted = await AVAudioApplication.requestRecordPermission()
            guard generation == id else { return }
            guard granted else { status = "Microphone denied. Check FlekDeck mode and microphone permission."; return }
            beginRecognition()
        }
    }

    private func beginRecognition() {
        guard let recognizer, recognizer.isAvailable else { status = "Speech recognition unavailable. Use the command field."; return }
        let id = generation
        transcript = ""
        task?.cancel(); task = nil
        let audioSession = AVAudioSession.sharedInstance()
        do {
            previous = (audioSession.category, audioSession.mode, audioSession.categoryOptions)
            try audioSession.setCategory(.record, mode: .measurement)
            try audioSession.setActive(true)
            active = true
            guard audioSession.isInputAvailable else { stop(); status = "No microphone input. Use Single Mode or the command field."; return }
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            self.request = request
            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { stop(); status = "No usable audio input. Try the command field."; return }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
            installed = true
            audioEngine.prepare()
            try audioEngine.start()
            isListening = true
            status = "Listening… say a command"
            task = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                Task { @MainActor in
                    guard self.generation == id else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                        if result.isFinal {
                            let phrase = self.transcript
                            self.stop()
                            self.onFinalTranscript?(phrase)
                            return
                        }
                    }
                    if let error { self.stop(); self.status = error.localizedDescription }
                }
            }
        } catch {
            status = "Could not start the microphone: \(error.localizedDescription)"
            stop()
        }
    }

    @MainActor func stop() {
        generation = UUID()
        requesting = false
        if audioEngine.isRunning { audioEngine.stop() }
        if installed { audioEngine.inputNode.removeTap(onBus: 0); installed = false }
        request?.endAudio(); task?.cancel()
        request = nil; task = nil; isListening = false
        if active {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            active = false
        }
        if let previous {
            try? AVAudioSession.sharedInstance().setCategory(previous.0, mode: previous.1, options: previous.2)
            self.previous = nil
        }
        if status.hasPrefix("Listening") { status = "Ready to listen" }
    }
    deinit { audioEngine.stop(); task?.cancel() }
}

final class AIAgentTokenStore {
    static let shared = AIAgentTokenStore()
    private let service = "com.thompsons.os.ai-agent"
    private let account = "backend-bearer-token"
    func read() -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data, let value = String(data: data, encoding: .utf8) else { return "" }
        return value
    }
    @discardableResult
    func save(_ value: String) -> Bool {
        let key: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
        SecItemDelete(key as CFDictionary)
        guard !value.isEmpty else { return false }
        var item = key
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}

struct AIAgentPanel: View {
    @AppStorage("featureAIArchive") private var archiveEnabled = true
    @AppStorage("featureAIResearchMode") private var researchEnabled = true
    let onCommand: (String) -> Void
    @AppStorage("thompsonsAIEndpoint") private var endpoint = ""
    @AppStorage("thompsonsAgentVoiceRequest") private var voiceRequest = ""
    @AppStorage("featureNotices") private var noticesEnabled = true
    @AppStorage("osNotices") private var notices = 0
    @AppStorage("thompsonsAIChatHistory") private var savedChatHistory = ""
    @AppStorage("thompsonsAIConversationActive") private var conversationActive = true
    @AppStorage("thompsonsAIShowSuggestions") private var showSuggestions = true
    @AppStorage("aiConversationArchive") private var archiveJSON = "[]"
    @AppStorage("aiIncludeContext") private var includeContext = false
    @State private var showArchive = false
    @State private var webResearch = false
    @State private var accessToken = ""
    private struct SavedChat: Codable, Identifiable {
        let id: UUID
        let date: Date
        let title: String
        let history: String
        let active: Bool
    }
    private var archived: [SavedChat] {
        (try? JSONDecoder().decode([SavedChat].self, from: Data(archiveJSON.utf8))) ?? []
    }
    private func writeArchive(_ chats: [SavedChat]) {
        if let data = try? JSONEncoder().encode(chats) { archiveJSON = String(decoding: data, as: UTF8.self) }
    }
    private func archiveCurrent() {
        guard archiveEnabled, let first = messages.first(where: { $0.1 }) else { return }
        persistChatHistory()
        guard !archived.contains(where: { $0.history == savedChatHistory }) else { return }
        let chat = SavedChat(id: UUID(), date: .now, title: String(first.0.prefix(80)), history: savedChatHistory, active: conversationActive)
        writeArchive([chat] + archived)
    }
    private func loadChat(_ chat: SavedChat) {
        guard !isSending else { return }
        archiveCurrent()
        savedChatHistory = chat.history
        messages = []
        restoreChatHistory()
        conversationActive = chat.active
        prompt = ""
        showArchive = false
    }
    private var archiveView: some View {
        NavigationStack {
            List {
                Section {
                    Button("Save current conversation") { archiveCurrent() }
                    Text("Conversations are kept locally. Loading one saves the current conversation first.").font(.caption)
                }
                Section("Saved chats") {
                    if archived.isEmpty { Text("No saved chats yet.").foregroundStyle(.secondary) }
                    ForEach(archived) { chat in
                        Button { loadChat(chat) } label: {
                            VStack(alignment: .leading) {
                                Text(chat.title).lineLimit(2)
                                Text(chat.date, style: .date).font(.caption).foregroundStyle(.secondary)
                            }
                        }.swipeActions {
                            Button("Delete", role: .destructive) { writeArchive(archived.filter { $0.id != chat.id }) }
                        }
                    }
                }
            }.navigationTitle("Conversations")
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showArchive = false } } }
        }
    }
    @State private var prompt = ""
    @State private var showSettings = false
    @FocusState private var promptFocused: Bool
    @State private var isSending = false
    @State private var connectionMessage = "Backend not connected"
    @State private var requestTask: Task<Void, Never>?
    @State private var messages: [(String, Bool)] = [
        ("Hi! I'm Thompsons AI Agent. Ask me anything, or give me a Thompsons OS command.", false)
    ]
    private let suggestions = ["Research today's technology news", "Explain how hand tracking works", "Find legal live TV options", "Help me customise Thompsons OS"]

    private func restoreChatHistory() {
        guard let data = savedChatHistory.data(using: .utf8),
              let entries = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        let restored = entries.compactMap { entry -> (String, Bool)? in
            guard let text = entry["text"] as? String,
                  let isUser = entry["isUser"] as? Bool else { return nil }
            return (text, isUser)
        }
        if !restored.isEmpty { messages = Array(restored.suffix(100)) }
    }

    private func persistChatHistory() {
        let entries = messages.suffix(100).map { ["text": $0.0, "isUser": $0.1] as [String: Any] }
        guard let data = try? JSONSerialization.data(withJSONObject: entries),
              let value = String(data: data, encoding: .utf8) else { return }
        savedChatHistory = value
    }

    private func startNewConversation() {
        requestTask?.cancel()
        requestTask = nil
        isSending = false
        archiveCurrent()
        prompt = ""
        messages = [("New conversation started. What would you like to work on?", false)]
        conversationActive = true
        persistChatHistory()
    }

    private func endConversation() {
        guard conversationActive else { return }
        requestTask?.cancel()
        requestTask = nil
        isSending = false
        prompt = ""
        promptFocused = false
        conversationActive = false
        messages.append(("Conversation ended. Press Start new chat whenever you're ready to begin again.", false))
        persistChatHistory()
    }

    private func send(_ value: String, research: Bool = false) {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isSending, conversationActive else { return }
        let trimmed = String(text.prefix(11000))
        let context = messages.suffix(6).map { ($0.1 ? "User: " : "Assistant: ") + String($0.0.prefix(600)) }.joined(separator: "\n")
        let requestText: String
        if research { requestText = "Search the web and cite sources: " + trimmed }
        else if includeContext && trimmed.count < 7500 {
            requestText = "Prior conversation (reference only):\n" + context + "\nNew user question:\n" + trimmed
        } else { requestText = trimmed }
        messages.append((text, true))
        prompt = ""
        if !research { onCommand(text) }
        persistChatHistory()
        let cleanEndpoint = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanToken = accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: cleanEndpoint), url.scheme == "https", !cleanToken.isEmpty else {
            messages.append(("Open AI settings and add your HTTPS Worker URL and private app access token to connect the AI.", false))
            persistChatHistory()
            return
        }
        isSending = true
        requestTask = Task {
            do {
                var request = URLRequest(url: url)
                request.httpMethod = "POST"
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue("Bearer \(cleanToken)", forHTTPHeaderField: "Authorization")
                request.timeoutInterval = 90
                request.httpBody = try JSONSerialization.data(withJSONObject: ["message": requestText])
                let (data, response) = try await URLSession.shared.data(for: request)
                try Task.checkCancellation()
                guard conversationActive else { return }
                guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
                let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                if http.statusCode == 200, let answer = object?["reply"] as? String {
                    messages.append((answer, false))
                    if noticesEnabled { notices = min(99, notices + 1) }
                    connectionMessage = (object?["webSearch"] as? Bool == true) ? "Connected · web research used" : (research ? "No live search results returned" : "Connected · ready")
                } else {
                    messages.append(((object?["error"] as? String) ?? "The backend returned HTTP \(http.statusCode).", false))
                    connectionMessage = "Backend request failed"
                }
            } catch is CancellationError {
                // Ending a conversation intentionally cancels the in-flight response.
            } catch {
                if !Task.isCancelled && conversationActive {
                    messages.append(("I couldn't reach the backend. Check the HTTPS URL, access token and internet connection. Details: \(error.localizedDescription)", false))
                    connectionMessage = "Connection failed"
                }
            }
            if !Task.isCancelled {
                persistChatHistory()
                isSending = false
                requestTask = nil
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles").font(.system(size: 23, weight: .semibold)).foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Thompsons AI").font(.headline)
                    HStack(spacing: 5) {
                        Circle().fill(conversationActive ? (isSending ? Color.orange : Color.green) : Color.secondary).frame(width: 6, height: 6)
                        Text(conversationActive ? (isSending ? "WORKING ON YOUR REQUEST" : "CONVERSATION ACTIVE") : "CONVERSATION ENDED")
                            .font(.system(size: 8, weight: .bold, design: .rounded)).tracking(0.6).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if archiveEnabled {
                Button { showArchive = true } label: {
                    Image(systemName: "clock.arrow.circlepath").font(.system(size: 17, weight: .semibold)).frame(width: 38, height: 38)
                }.buttonStyle(.plain).accessibilityLabel("Saved conversations").disabled(isSending)
                }
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape").font(.system(size: 17, weight: .semibold)).frame(width: 38, height: 38)
                        .background(.thinMaterial, in: Circle())
                }.buttonStyle(.plain).accessibilityLabel("AI settings")
                if conversationActive {
                    Button(action: endConversation) {
                        Label("End", systemImage: "stop.fill").font(.caption.weight(.bold))
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            .foregroundStyle(.red).background(Color.red.opacity(0.12), in: Capsule())
                    }.buttonStyle(.plain).disabled(false)
                } else {
                    Button(action: startNewConversation) {
                        Label("Start", systemImage: "plus").font(.caption.weight(.bold))
                            .padding(.horizontal, 12).padding(.vertical, 10)
                            .foregroundStyle(.white).background(Color.accentColor, in: Capsule())
                    }.buttonStyle(.plain)
                }
            }.padding(.horizontal, 15).padding(.vertical, 12)

            Divider()

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(messages.indices, id: \.self) { index in
                            HStack(alignment: .bottom) {
                                if messages[index].1 { Spacer(minLength: 38) }
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(messages[index].1 ? "YOU" : "THOMPSONS AI")
                                        .font(.system(size: 8, weight: .bold, design: .rounded)).tracking(0.8)
                                        .foregroundStyle(messages[index].1 ? Color.white.opacity(0.7) : Color.secondary)
                                    Text(messages[index].0).font(.body).textSelection(.enabled)
                                }
                                .padding(13)
                                .foregroundStyle(messages[index].1 ? Color.white : Color.primary)
                                .background(messages[index].1 ? Color.accentColor : Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 17))
                                if !messages[index].1 { Spacer(minLength: 28) }
                            }.id(index)
                        }
                        if isSending {
                            HStack(spacing: 9) {
                                ProgressView()
                                Text("Thinking and researching…").font(.caption).foregroundStyle(.secondary)
                            }.padding(.horizontal, 4).id("typing")
                        }
                        if showSuggestions && conversationActive && messages.count <= 2 {
                            VStack(alignment: .leading, spacing: 9) {
                                Text("GET STARTED").font(.caption.weight(.bold)).tracking(1).foregroundStyle(.secondary)
                                ForEach(suggestions, id: \.self) { item in
                                    Button(item) { send(item) }.font(.subheadline.weight(.medium))
                                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                                        .buttonStyle(.plain)
                                }
                            }.padding(.top, 6)
                        }
                    }.padding(15)
                }
                .onChange(of: messages.count) { _, count in
                    persistChatHistory()
                    withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(count - 1, anchor: .bottom) }
                }
                .onChange(of: isSending) { _, sending in
                    if sending { withAnimation { proxy.scrollTo("typing", anchor: .bottom) } }
                }
            }

            Divider()

            if conversationActive {
                if researchEnabled {
                Toggle("Web research", isOn: $webResearch).font(.caption).padding(.horizontal, 14).padding(.top, 8)
                if webResearch && !isSending { Text(connectionMessage).font(.caption2).foregroundStyle(.secondary).lineLimit(2) }
                }
                HStack(alignment: .bottom, spacing: 10) {
                    TextField("Message Thompsons AI…", text: $prompt, axis: .vertical)
                        .lineLimit(1...5).focused($promptFocused).submitLabel(.send)
                        .textFieldStyle(.plain).padding(12)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 15))
                        .onSubmit { send(prompt, research: researchEnabled && webResearch) }
                    Button { send(prompt, research: researchEnabled && webResearch) } label: {
                        Image(systemName: "arrow.up.circle.fill").font(.system(size: 34)).foregroundStyle(.tint)
                    }.disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSending)
                }.padding(12)
            } else {
                VStack(spacing: 8) {
                    Text("This conversation has ended").font(.subheadline.weight(.semibold))
                    Text("Start a new chat to continue talking with Thompsons AI.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button(action: startNewConversation) {
                        Label("Start new chat", systemImage: "plus.bubble.fill")
                            .font(.headline).frame(maxWidth: .infinity).padding(14)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 14)).foregroundStyle(.white)
                    }.buttonStyle(.plain)
                }.padding(14)
            }
        }
        .background(Color(uiColor: .systemBackground))
        .onChange(of: archiveEnabled) { _, enabled in if !enabled { showArchive = false } }
        .onChange(of: researchEnabled) { _, enabled in if !enabled { webResearch = false } }
        .sheet(isPresented: $showArchive) { archiveView }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                Form {
                    Section("AI connection") {
                        TextField("Cloudflare Worker HTTPS URL", text: $endpoint)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        SecureField("Private app access token", text: $accessToken)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button {
                            let cleanEndpoint = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
                            let cleanToken = accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
                            endpoint = cleanEndpoint
                            guard let url = URL(string: cleanEndpoint), url.scheme == "https", url.host != nil, !cleanToken.isEmpty else {
                                connectionMessage = "Enter a valid HTTPS URL and access token."
                                return
                            }
                            if AIAgentTokenStore.shared.save(cleanToken) {
                                connectionMessage = "Connection saved securely on this iPhone."
                            } else {
                                connectionMessage = "Could not save token to iPhone Keychain."
                            }
                        } label: {
                            Label("Save connection securely", systemImage: "lock.fill")
                        }
                    }
                    Section("Chat preferences") {
                        Toggle("Show suggested prompts", isOn: $showSuggestions)
                        Toggle("Include recent chat context", isOn: $includeContext)
                        Text("When enabled, up to six recent messages are included with the next request to your existing Worker. Web research uses its configured search service.").font(.caption).foregroundStyle(.secondary)
                        LabeledContent("Chat history", value: "Saved on this iPhone")
                        Text("The latest 100 messages are stored locally in the app. Your access token is stored in iPhone Keychain; the Jina search key remains in Cloudflare.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Section("Connection status") {
                        Text(connectionMessage).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .navigationTitle("AI settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showSettings = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { promptFocused = false }
            }
        }
        .onAppear {
            accessToken = AIAgentTokenStore.shared.read()
            restoreChatHistory()
        }
        .onChange(of: voiceRequest) { _, value in
            guard !value.isEmpty else { return }
            voiceRequest = ""
            if !conversationActive { startNewConversation() }
            send(value)
        }
        .onDisappear {
            persistChatHistory()
            requestTask?.cancel()
            requestTask = nil
            isSending = false
        }
    }
}

struct VoiceControlPanel: View {
    let onCommand: (String) -> Void
    @StateObject private var speech = VoiceCommandRecognizer()
    @State private var command = ""
    @FocusState private var editing: Bool
    @Environment(\.scenePhase) private var phase
    private func run(_ text: String) {
        let phrase = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !phrase.isEmpty else { return }
        editing = false
        speech.stop()
        command = ""
        speech.transcript = phrase
        onCommand(phrase)
    }
    private let examples = ["Open AI Agent", "Ask AI Agent to research technology news", "Ask AI Agent to find legal live TV options", "Ask AI Agent to open Files", "Open Clipboard", "Open Widgets", "Open Files", "Open YouTube", "Open Hand Control", "Start hand tracking", "Stop hand tracking", "Open quick settings", "Restore window", "Maximise window", "Go home", "Show notifications", "Close app"]
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 12) {
                    Image(systemName: speech.isListening ? "waveform.circle.fill" : "waveform.circle")
                        .font(.system(size: 72)).foregroundStyle(speech.isListening ? Color.green : Color.accentColor)
                    Text("Voice Control").font(.title2.bold())
                    Text(speech.status).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button {
                        if speech.isListening || speech.requesting { speech.stop() } else { editing = false; speech.start() }
                    } label: {
                        Label(speech.requesting ? "Cancel" : (speech.isListening ? "Stop listening" : "Start listening"), systemImage: speech.isListening ? "stop.fill" : "mic.fill")
                            .font(.headline).frame(maxWidth: .infinity).padding()
                            .background(speech.isListening ? Color.red.opacity(0.18) : Color.accentColor, in: RoundedRectangle(cornerRadius: 15))
                            .foregroundStyle(speech.isListening ? .red : .white)
                    }.buttonStyle(.plain)
                }.padding(20).frame(maxWidth: .infinity).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22))
                VStack(alignment: .leading, spacing: 10) {
                    Text("Type or dictate").font(.headline)
                    TextField("Open Files", text: $command)
                        .focused($editing).textFieldStyle(.roundedBorder).submitLabel(.go)
                        .onSubmit { run(command) }
                    Button("Run command") { run(command) }.buttonStyle(.borderedProminent)
                        .disabled(command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Text("In FlekDeck Parallel Mode, use the keyboard mic if available, type here or tap a command below. Direct listening requires Single Mode.").font(.caption).foregroundStyle(.secondary)
                    Divider()
                    Text("HEARD").font(.caption.weight(.bold)).tracking(1.5).foregroundStyle(.secondary)
                    Text(speech.transcript.isEmpty ? "Your recognised words will appear here." : speech.transcript)
                        .font(.body).frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 10) {
                    Text("TAP TO FILL").font(.caption.weight(.bold)).tracking(1.5).foregroundStyle(.secondary)
                    ForEach(examples, id: \.self) { example in
                        Button { command = example; editing = true } label: { Label(example, systemImage: "quote.bubble").font(.subheadline).padding(.vertical, 6) }
                    }
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
                Text("Speech recognition uses Apple's speech service and requires microphone and speech-recognition permission. Availability can depend on your iPhone, language and network. Keep Thompsons OS open while listening.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding()
        }
        .onAppear { speech.onFinalTranscript = { phrase in onCommand(phrase) } }
        .onDisappear { speech.stop() }
        .onChange(of: phase) { _, state in if state == .background { speech.stop() } }
    }
}


final class HandFrameProcessor: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    var onResult: ((CGPoint, Bool, Bool, Bool) -> Void)?
    private let thresholdLock = NSLock()
    private var storedPinchThreshold: CGFloat = 0.055
    var pinchThreshold: CGFloat {
        get { thresholdLock.lock(); defer { thresholdLock.unlock() }; return storedPinchThreshold }
        set { thresholdLock.lock(); storedPinchThreshold = newValue; thresholdLock.unlock() }
    }
    private var wasPinching = false
    private var wasOpenPalm = false
    private let request: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 1
        return request
    }()

    func reset() {
        wasPinching = false
        wasOpenPalm = false
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        do {
            try VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up).perform([request])
            guard let observation = request.results?.first,
                  let index = try? observation.recognizedPoint(.indexTip),
                  let thumb = try? observation.recognizedPoint(.thumbTip),
                  let wrist = try? observation.recognizedPoint(.wrist),
                  index.confidence > 0.25, thumb.confidence > 0.25 else { return }
            let distance = hypot(index.location.x - thumb.location.x, index.location.y - thumb.location.y)
            let pinched = distance < pinchThreshold
            let pointer = CGPoint(x: 1 - index.location.x, y: 1 - index.location.y)
            let fingerNames: [VNHumanHandPoseObservation.JointName] = [.indexTip, .middleTip, .ringTip, .littleTip]
            let extended = fingerNames.filter { name in
                guard let tip = try? observation.recognizedPoint(name), tip.confidence > 0.25 else { return false }
                return tip.location.y > wrist.location.y + 0.12
            }.count
            let openPalm = extended >= 4
            let pinchBegan = pinched && !wasPinching
            let openPalmBegan = openPalm && !wasOpenPalm
            wasPinching = pinched
            wasOpenPalm = openPalm
            DispatchQueue.main.async { [weak self] in
                self?.onResult?(pointer, pinched, pinchBegan, openPalmBegan)
            }
        } catch { }
    }
}

final class HandTrackingManager: NSObject, ObservableObject {
    enum Gesture { case pinch, openPalm }
    @Published var isRunning = false
    @Published var status = "Hand tracking is off"
    @Published var normalizedPoint = CGPoint(x: 0.5, y: 0.5)
    @Published var isPinching = false
    @Published var gestureSequence = 0
    @Published var lastGesture: Gesture = .pinch
    private(set) lazy var captureSession = AVCaptureSession()
    private var sessionRequested = false
    private let sessionQueue = DispatchQueue(label: "com.thompsons.handtracking.session")
    private let visionQueue = DispatchQueue(label: "com.thompsons.handtracking.vision", qos: .userInitiated)
    private let frameProcessor = HandFrameProcessor()
    private var configured = false
    var pinchThreshold: CGFloat {
        get { frameProcessor.pinchThreshold }
        set { frameProcessor.pinchThreshold = newValue }
    }

    override init() {
        super.init()
        frameProcessor.onResult = { [weak self] point, pinched, pinchBegan, openPalmBegan in
            guard let self else { return }
            self.normalizedPoint = point
            self.isPinching = pinched
            if pinchBegan {
                self.lastGesture = .pinch
                self.gestureSequence += 1
            }
            if openPalmBegan {
                self.lastGesture = .openPalm
                self.gestureSequence += 1
            }
        }
    }

    @MainActor func start() {
        guard !isRunning else { return }
        status = "Requesting camera access…"
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor in
                    guard let self else { return }
                    if granted { self.configureAndStart() }
                    else { self.status = "Camera permission was not granted." }
                }
            }
        case .denied, .restricted:
            status = "Allow camera access in iPhone Settings to use Hand Control."
        @unknown default:
            status = "Camera access is unavailable."
        }
    }

    @MainActor private func configureAndStart() {
        _ = captureSession
        sessionRequested = true
        status = "Starting camera…"
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.configured {
                self.captureSession.beginConfiguration()
                self.captureSession.sessionPreset = .vga640x480
                // The virtual front camera follows the display hosting the app on iPhone Duo.
                let discovery = AVCaptureDevice.DiscoverySession(
                    deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera],
                    mediaType: .video,
                    position: .front
                )
                let camera = discovery.devices.first ?? AVCaptureDevice.default(.builtInTrueDepthCamera, for: .video, position: .front)
                guard let camera,
                      let input = try? AVCaptureDeviceInput(device: camera),
                      self.captureSession.canAddInput(input) else {
                    self.captureSession.commitConfiguration()
                    DispatchQueue.main.async { self.status = "No compatible front-facing camera was found." }
                    return
                }
                self.captureSession.addInput(input)
                let output = AVCaptureVideoDataOutput()
                output.alwaysDiscardsLateVideoFrames = true
                output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
                output.setSampleBufferDelegate(self.frameProcessor, queue: self.visionQueue)
                guard self.captureSession.canAddOutput(output) else {
                    self.captureSession.commitConfiguration()
                    DispatchQueue.main.async { self.status = "Could not configure camera frames." }
                    return
                }
                self.captureSession.addOutput(output)
                self.captureSession.commitConfiguration()
                self.configured = true
            }
            self.captureSession.startRunning()
            DispatchQueue.main.async {
                self.isRunning = true
                self.status = "Tracking your index finger. Pinch to select; show an open palm to return home."
            }
        }
    }

    @MainActor func stop() {
        if sessionRequested {
            sessionQueue.async { [weak self] in self?.captureSession.stopRunning() }
        }
        visionQueue.async { [weak self] in self?.frameProcessor.reset() }
        isRunning = false
        isPinching = false
        status = "Hand tracking is off"
    }
}

final class HandCameraPreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

struct HandCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    func makeUIView(context: Context) -> HandCameraPreviewView {
        let view = HandCameraPreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }
    func updateUIView(_ uiView: HandCameraPreviewView, context: Context) {
        if uiView.previewLayer.session !== session { uiView.previewLayer.session = session }
    }
}

struct HandControlPanel: View {
    @ObservedObject var tracker: HandTrackingManager
    @AppStorage("thompsonsHandPinchSensitivity") private var sensitivity = 0.055
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 10) {
                    ZStack(alignment: .topTrailing) {
                        HandCameraPreview(session: tracker.captureSession)
                            .frame(height: 230).clipShape(RoundedRectangle(cornerRadius: 18))
                        Label(tracker.isRunning ? "CAMERA ACTIVE" : "CAMERA OFF", systemImage: "circle.fill")
                            .font(.system(size: 9, weight: .bold)).padding(9)
                            .background(.black.opacity(0.62), in: Capsule()).padding(10)
                    }
                    Text("Hand Control").font(.title2.bold())
                    Text(tracker.status).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button {
                        if tracker.isRunning { tracker.stop() } else { tracker.start() }
                    } label: {
                        Label(tracker.isRunning ? "Stop hand tracking" : "Start hand tracking", systemImage: tracker.isRunning ? "stop.fill" : "hand.point.up.left.fill")
                            .font(.headline).frame(maxWidth: .infinity).padding()
                            .background(tracker.isRunning ? Color.red.opacity(0.16) : Color.accentColor, in: RoundedRectangle(cornerRadius: 14))
                            .foregroundStyle(tracker.isRunning ? .red : .white)
                    }.buttonStyle(.plain)
                }.padding(16).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22))
                VStack(alignment: .leading, spacing: 10) {
                    HStack { Text("Pinch sensitivity").font(.headline); Spacer(); Text("\(Int(sensitivity * 1000))").monospacedDigit().foregroundStyle(.secondary) }
                    Slider(value: $sensitivity, in: 0.035...0.10, step: 0.005)
                        .onChange(of: sensitivity) { _, value in tracker.pinchThreshold = CGFloat(value) }
                    Text("Move your index finger to move the pointer. Pinch and release to activate buttons and controls. Pinch and hold the app title bar to move a restored window. An open palm returns to the desktop.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
                Label("Camera stays off until you press Start.", systemImage: "hand.raised.fill")
                    .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }.padding()
        }
        .onAppear { tracker.pinchThreshold = CGFloat(sensitivity) }
        .onDisappear { tracker.stop() }
    }
}

struct StorePanel: View {
    @AppStorage("featureMiniApps") private var miniAppsEnabled = true
    @AppStorage("miniCatalogueInstalled") private var installed = ""
    @State private var query = ""
    private func toggle(_ name: String) {
        var list = MiniCatalogue.installed(installed)
        if list.contains(name) { list.removeAll { $0 == name } }
        else { list.append(name) }
        installed = list.joined(separator: "|")
    }
    private let items: [(String, String, String, String)] = [
        ("Files", "Your documents, imports and favourites", "folder.fill", "Built in"),
        ("Browser", "Browse the web with the integrated browser", "globe", "Built in"),
        ("Gallery", "Choose and view photos from your library", "photo.on.rectangle", "Built in"),
        ("Terminal", "A safe command-line style simulator", "terminal.fill", "Built in"),
        ("Hand Control", "Use camera-based hand tracking and pinch gestures", "hand.point.up.left.fill", "Built in"),
        ("YouTube", "Open the mobile YouTube website", "play.rectangle.fill", "Web service"),
        ("Flixed", "Launch the separately installed Flixed app", "tv.fill", "External app")
    ]
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 7) {
                    Text("THOMPSONS STORE").font(.caption.weight(.bold)).tracking(2).foregroundStyle(.tint)
                    Text("Discover your workspace").font(.title2.bold())
                    Text("Explore the apps and services available in Thompsons OS.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }.padding(.vertical, 8)
            }
            Section("Installable mini-apps") {
                if !miniAppsEnabled { Text("Mini-apps are disabled. Enable them in Settings → Features.").foregroundStyle(.secondary) }
                else {
                TextField("Search mini-apps", text: $query)
                ForEach(MiniCatalogue.names.indices, id: \.self) { i in
                    if query.isEmpty || MiniCatalogue.names[i].localizedCaseInsensitiveContains(query) {
                        CatalogueRow(name: MiniCatalogue.names[i], description: MiniCatalogue.descriptions[i], symbol: MiniCatalogue.icons[i], installed: MiniCatalogue.installed(installed).contains(MiniCatalogue.names[i])) { toggle(MiniCatalogue.names[i]) }
                    }
                }
                Text("Free, built-in mini-apps. Removing one hides it from the Home Screen and preserves its saved data.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Catalogue") {
                ForEach(items, id: \.0) { item in
                    HStack(spacing: 13) {
                        Image(systemName: item.2).font(.title2).foregroundStyle(.tint).frame(width: 42, height: 42).background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.0).font(.headline)
                            Text(item.1).font(.caption).foregroundStyle(.secondary)
                            Text(item.3.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(.tint)
                        }
                    }.padding(.vertical, 3)
                }
            }
            Section {
                Text("Mini-apps are part of Thompsons OS. This does not install separate iPhone apps or distribute IPA files; external apps must be installed separately through their official channels.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct ClipboardPanel: View {
    @AppStorage("thompsonsClipboardItems") private var savedItemsJSON = "[]"
    @State private var draft = ""
    @State private var message = "Paste text here or capture the current clipboard."
    private var clips: [String] {
        guard let data = savedItemsJSON.data(using: .utf8),
              let values = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return values
    }
    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("CLIPBOARD").font(.caption.weight(.bold)).tracking(1.5).foregroundStyle(.secondary)
                TextEditor(text: $draft).frame(minHeight: 110).padding(6)
                    .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                HStack {
                    Button { capturePasteboard() } label: { Label("Paste current clipboard", systemImage: "doc.on.clipboard") }.buttonStyle(.bordered)
                    Spacer()
                    Button { saveDraft() } label: { Label("Save clip", systemImage: "plus") }.buttonStyle(.borderedProminent)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Text(message).font(.caption).foregroundStyle(.secondary)
            }.padding(14).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
            List {
                Section("Saved clips · \(clips.count)") {
                    if clips.isEmpty { Text("Your saved clips will appear here.").foregroundStyle(.secondary) }
                    else {
                        ForEach(Array(clips.enumerated()), id: \.offset) { index, clip in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(clip).lineLimit(4).textSelection(.enabled)
                                HStack {
                                    Button { UIPasteboard.general.string = clip; message = "Copied saved clip." } label: { Label("Copy", systemImage: "doc.on.doc") }
                                    Spacer()
                                    Button(role: .destructive) { removeClip(at: index) } label: { Image(systemName: "trash") }
                                }.font(.caption)
                            }.padding(.vertical, 4)
                        }
                    }
                }
            }.listStyle(.insetGrouped)
        }.padding(.top, 8)
    }
    private func capturePasteboard() {
        guard let value = UIPasteboard.general.string, !value.isEmpty else { message = "There is no text in the clipboard."; return }
        draft = value
        message = "Clipboard text loaded. Tap Save clip to keep it."
    }
    private func saveDraft() {
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        var values = clips
        values.insert(value, at: 0)
        save(values)
        draft = ""
        message = "Clip saved on this iPhone."
    }
    private func removeClip(at index: Int) {
        var values = clips
        guard values.indices.contains(index) else { return }
        values.remove(at: index)
        save(values)
    }
    private func save(_ values: [String]) {
        if let data = try? JSONEncoder().encode(Array(values.prefix(100))),
           let text = String(data: data, encoding: .utf8) { savedItemsJSON = text }
    }
}

private struct OpenMeteoForecast: Decodable {
    struct Current: Decodable {
        let temperature_2m: Double
        let apparent_temperature: Double
        let weather_code: Int
        let wind_speed_10m: Double
    }
    struct Daily: Decodable {
        let time: [String]
        let weather_code: [Int]
        let temperature_2m_max: [Double]
        let temperature_2m_min: [Double]
    }
    let current: Current
    let daily: Daily
}

@MainActor
private final class WeatherLocationModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var forecast: OpenMeteoForecast?
    @Published var status = "Tap below to get a local forecast."
    @Published var isLoading = false
    private let manager = CLLocationManager()
    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }
    func requestWeather() {
        guard CLLocationManager.locationServicesEnabled() else {
            status = "Location Services are turned off on this iPhone."
            return
        }
        isLoading = true
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            status = "Finding your location…"
            manager.requestLocation()
        case .denied, .restricted:
            isLoading = false
            status = "Location permission is off. Enable it in iPhone Settings."
        case .notDetermined:
            status = "Requesting location permission…"
            manager.requestWhenInUseAuthorization()
        @unknown default:
            isLoading = false
            status = "Location permission is unavailable."
        }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedAlways || manager.authorizationStatus == .authorizedWhenInUse {
            manager.requestLocation()
        } else if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted {
            isLoading = false
            status = "Location permission is off. Enable it in iPhone Settings."
        }
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        isLoading = false
        status = "Couldn't get your location. Try again."
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else {
            isLoading = false
            status = "Location unavailable."
            return
        }
        fetch(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)
    }
    private func fetch(latitude: Double, longitude: Double) {
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,wind_speed_10m"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "forecast_days", value: "7"),
            URLQueryItem(name: "timezone", value: "auto")
        ]
        guard let url = components.url else {
            isLoading = false
            status = "Couldn't build the weather request."
            return
        }
        Task {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                forecast = try JSONDecoder().decode(OpenMeteoForecast.self, from: data)
                status = "Live forecast · Open-Meteo"
            } catch {
                status = "Weather couldn't load. Check your internet connection."
            }
            isLoading = false
        }
    }
}

private struct WeatherCard: View {
    @StateObject private var model = WeatherLocationModel()
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Live weather", systemImage: "cloud.sun.fill").font(.headline)
                Spacer()
                if model.isLoading { ProgressView() }
            }
            if let forecast = model.forecast {
                HStack(spacing: 14) {
                    Image(systemName: weatherSymbol(forecast.current.weather_code))
                        .font(.system(size: 42)).foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(Int(forecast.current.temperature_2m.rounded()))°")
                            .font(.system(size: 38, weight: .light, design: .rounded))
                        Text(weatherDescription(forecast.current.weather_code)).font(.subheadline.weight(.medium))
                        Text("Feels like \(Int(forecast.current.apparent_temperature.rounded()))° · Wind \(Int(forecast.current.wind_speed_10m.rounded())) km/h")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                ForEach(forecast.daily.time.indices, id: \.self) { index in
                    HStack {
                        Text(dayLabel(forecast.daily.time[index])).frame(width: 48, alignment: .leading)
                        Image(systemName: weatherSymbol(forecast.daily.weather_code[index])).frame(width: 28)
                        Spacer()
                        Text("\(Int(forecast.daily.temperature_2m_min[index].rounded()))°").foregroundStyle(.secondary)
                        Text("\(Int(forecast.daily.temperature_2m_max[index].rounded()))°").fontWeight(.semibold)
                    }.font(.caption)
                }
            } else {
                Text("Get a live local forecast and 7-day outlook. Your location is only used to request weather.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(model.status).font(.caption2).foregroundStyle(.secondary)
            Button { model.requestWeather() } label: {
                Label(model.forecast == nil ? "Use my location" : "Refresh forecast", systemImage: "location.fill")
                    .font(.subheadline.weight(.semibold))
            }.buttonStyle(.borderedProminent).disabled(model.isLoading)
            Text("Weather by Open-Meteo. No API key or subscription required.")
                .font(.caption2).foregroundStyle(.tertiary)
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }
    private func dayLabel(_ value: String) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        guard let date = formatter.date(from: value) else { return value }
        return date.formatted(.dateTime.weekday(.abbreviated))
    }
    private func weatherDescription(_ code: Int) -> String {
        switch code {
        case 0: return "Clear"
        case 1: return "Mostly clear"
        case 2: return "Partly cloudy"
        case 3: return "Overcast"
        case 45, 48: return "Fog"
        case 51, 53, 55, 56, 57: return "Drizzle"
        case 61, 63, 65, 66, 67: return "Rain"
        case 71, 73, 75, 77: return "Snow"
        case 80, 81, 82: return "Rain showers"
        case 85, 86: return "Snow showers"
        case 95, 96, 99: return "Thunderstorm"
        default: return "Conditions unavailable"
        }
    }
    private func weatherSymbol(_ code: Int) -> String {
        switch code {
        case 0: return "sun.max.fill"
        case 1, 2: return "cloud.sun.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51...67, 80...82: return "cloud.rain.fill"
        case 71...77, 85, 86: return "cloud.snow.fill"
        case 95...99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }
}

struct WidgetsPanel: View {
    @State private var now = Date()
    @State private var batteryLevel = UIDevice.current.batteryLevel
    @State private var batteryState = UIDevice.current.batteryState
    private let timer = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    private var month: DateInterval { Calendar.current.dateInterval(of: .month, for: now) ?? DateInterval(start: now, duration: 0) }
    private var days: [Date?] {
        let calendar = Calendar.current
        let firstWeekday = calendar.component(.weekday, from: month.start) - calendar.firstWeekday
        let count = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        return Array(repeating: nil, count: (firstWeekday + 7) % 7) + (1...count).compactMap { day in
            calendar.date(byAdding: .day, value: day - 1, to: month.start)
        }.map(Optional.some)
    }
    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("CLOCK").font(.caption.weight(.bold)).tracking(2).foregroundStyle(.secondary)
                    Text(now.formatted(date: .omitted, time: .shortened)).font(.system(size: 48, weight: .light, design: .rounded)).monospacedDigit()
                    Text(now.formatted(date: .complete, time: .omitted)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(20).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 12) {
                    HStack { Text(now.formatted(.dateTime.month(.wide).year())).font(.headline); Spacer(); Text("CALENDAR").font(.caption2.weight(.bold)).foregroundStyle(.secondary) }
                    let columns = Array(repeating: GridItem(.flexible()), count: 7)
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(["S","M","T","W","T","F","S"].indices, id: \.self) { i in Text(["S","M","T","W","T","F","S"][i]).font(.caption2.bold()).foregroundStyle(.secondary) }
                        ForEach(days.indices, id: \.self) { index in
                            if let date = days[index] {
                                Text(date.formatted(.dateTime.day())).font(.caption.weight(Calendar.current.isDateInToday(date) ? .bold : .regular))
                                    .frame(maxWidth: .infinity).padding(.vertical, 7)
                                    .background(Calendar.current.isDateInToday(date) ? Color.accentColor.opacity(0.25) : .clear, in: Circle())
                            } else { Text(" ").frame(maxWidth: .infinity).padding(.vertical, 7) }
                        }
                    }
                }.padding(18).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 8) {
                    Label("Battery", systemImage: "battery.100").font(.headline)
                    if batteryLevel >= 0 {
                        ProgressView(value: Double(batteryLevel))
                        Text("\(Int(batteryLevel * 100))% · \(batteryState == .charging ? "Charging" : (batteryState == .full ? "Fully charged" : "Battery status"))").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("Battery level is unavailable on this device.").font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
                WeatherCard()
            }.padding()
        }
        .onAppear { UIDevice.current.isBatteryMonitoringEnabled = true; refreshDevice() }
        .onReceive(timer) { date in now = date; refreshDevice() }
    }
    private func refreshDevice() { batteryLevel = UIDevice.current.batteryLevel; batteryState = UIDevice.current.batteryState }
}

struct PersonalisationPanel: View {
    @State private var photoSelection: PhotosPickerItem?
    @State private var photoStatus = ""
    @AppStorage("wallpaperEffects") private var effects = true
    @AppStorage("iconAppearance") private var iconAppearance = "Gradient"
    @AppStorage("thompsonsWallpaper") private var wallpaper = "Aurora Peaks"
    @AppStorage("thompsonsTheme") private var theme = "Aurora Glass"
    @AppStorage("thompsonsShowClock") private var showClock = true
    @AppStorage("thompsonsReduceMotion") private var reduceMotion = false
    private let wallpapers = ["Aurora Peaks", "Deep Space", "Sakura Garden", "Emerald Coast", "Golden Dunes", "Glacier Blue", "Midnight City", "Autumn Forest", "Crimson Nebula", "Moonlit Lake", "Soft Graphite", "Ocean Mist", "My Photo"]
    private let themes = ["Aurora Glass", "Obsidian", "Ocean Luxe", "Sakura Bloom", "Emerald Isle", "Solar Flare", "Arctic Glow", "Cyber Neon", "Royal Amethyst", "Desert Dusk", "Graphite Pro", "Rose Gold", "Copper", "Mint Frost"]
    var body: some View {
        Form {
            Section("Themes") {
                Picker("Colour theme", selection: $theme) { ForEach(themes, id: \.self) { Text($0).tag($0) } }
            }
            Section("Wallpapers") {
                PhotosPicker(selection: $photoSelection, matching: .images) {
                    Label("Choose photo wallpaper", systemImage: "photo")
                }
                if !photoStatus.isEmpty { Text(photoStatus).font(.caption).foregroundStyle(.secondary) }
                ForEach(wallpapers.filter { $0 != "My Photo" || FileManager.default.fileExists(atPath: WallpaperCache.photoURL.path) }, id: \.self) { item in
                    HStack { Text(item); Spacer(); if wallpaper == item { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) } }
                        .contentShape(Rectangle()).onTapGesture { wallpaper = item }
                }
                Text("Your selected photo is stored locally and is not included in settings backups.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Desktop behaviour") {
                Picker("Icon appearance", selection: $iconAppearance) { ForEach(["Gradient","Solid","Outline"], id: \.self) { Text($0) } }
                Toggle("Wallpaper effects", isOn: $effects)
                Toggle("Show clock", isOn: $showClock)
                Toggle("Reduce animations", isOn: $reduceMotion)
            }
            Section { Text("Use Home → Edit to change individual app symbols, folders and widget content.").font(.caption).foregroundStyle(.secondary) }
        }
        .task(id: photoSelection) {
            guard let photoSelection else { return }
            photoStatus = "Importing photo…"
            do {
                guard let data = try await photoSelection.loadTransferable(type: Data.self) else { throw CocoaError(.fileReadCorruptFile) }
                try Task.checkCancellation()
                try WallpaperCache.savePhoto(data)
                wallpaper = "My Photo"
                photoStatus = "Photo wallpaper saved"
            } catch is CancellationError {
            } catch { photoStatus = "Could not use that photo." }
        }
    }
}

extension URL {
    var fileSizeDescription: String {
        let bytes = (try? resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

struct FilesPanel: View {
    @State private var showingImporter = false
    @State private var files: [URL] = []
    @State private var previewURL: URL?
    @State private var message: String?
    @State private var searchText = ""
    @State private var sortByName = true
    @State private var onlyFavourites = false
    @AppStorage("thompsonsFavouriteFiles") private var favouriteNames = ""
    private var favourites: Set<String> { Set(favouriteNames.split(separator: "|").map(String.init)) }
    private var visibleFiles: [URL] {
        let filtered = files.filter { (!onlyFavourites || favourites.contains($0.lastPathComponent)) && (searchText.isEmpty || $0.lastPathComponent.localizedCaseInsensitiveContains(searchText)) }
        return filtered.sorted { a, b in
            if sortByName { return a.lastPathComponent.localizedCaseInsensitiveCompare(b.lastPathComponent) == .orderedAscending }
            let ad = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let bd = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return ad > bd
        }
    }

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
                TextField("Search files", text: $searchText)
                Picker("Sort by", selection: $sortByName) { Text("Name").tag(true); Text("Recently changed").tag(false) }.pickerStyle(.segmented)
                Toggle("Favourites only", isOn: $onlyFavourites)
                if files.isEmpty {
                    ContentUnavailableView("No files yet", systemImage: "folder", description: Text("Import a document or file to get started."))
                } else {
                    ForEach(visibleFiles, id: \.absoluteString) { file in
                        HStack {
                            ShareLink(item: file) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Label(file.lastPathComponent, systemImage: "doc")
                                    Text(file.fileSizeDescription).font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button { previewURL = file } label: { Image(systemName: "eye").foregroundStyle(.tint) }.buttonStyle(.plain)
                                .accessibilityLabel("Preview file")
                            Button { toggleFavourite(file) } label: { Image(systemName: favourites.contains(file.lastPathComponent) ? "star.fill" : "star").foregroundStyle(favourites.contains(file.lastPathComponent) ? .yellow : .secondary) }.buttonStyle(.plain)
                        }
                    }
                    .onDelete(perform: deleteFiles)
                }
            }
            if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
        }
        .onAppear(perform: refresh)
        .quickLookPreview($previewURL)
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

    private func toggleFavourite(_ file: URL) {
        var values = favourites
        if values.contains(file.lastPathComponent) { values.remove(file.lastPathComponent) } else { values.insert(file.lastPathComponent) }
        favouriteNames = values.sorted().joined(separator: "|")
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

private struct BrowserTab: Identifiable {
    let id = UUID()
    var url = "https://www.google.com"
    var request = UUID()
    var ephemeral = false
}

struct BrowserPanel: View {
    @AppStorage("featureBrowser") private var advanced = true
    @AppStorage("thompsonsBrowserRequest") private var browserRequest = ""
    @AppStorage("browserMarks") private var marks = ""
    @AppStorage("browserVisits") private var history = ""
    @State private var tabs = [BrowserTab()]
    @State private var index = 0
    @State private var address = "https://www.google.com"
    @State private var manager = false
    private func select(_ i: Int) {
        index = i
        address = tabs[i].url
        manager = false
    }
    private func navigate(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text.contains("://") ? text : "https://" + text),
              ["https","http"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return }
        address = url.absoluteString
        tabs[index].url = address
        tabs[index].request = UUID()
        manager = false
    }
    private func record(_ id: UUID, url: String) {
        guard let i = tabs.firstIndex(where: { $0.id == id }), url.hasPrefix("https://") || url.hasPrefix("http://") else { return }
        tabs[i].url = url
        if i == index { address = url }
        if advanced && !tabs[i].ephemeral && url.count <= 2048 {
            history = ([url] + history.components(separatedBy: "\n").filter { !$0.isEmpty && $0 != url }).prefix(80).joined(separator: "\n")
        }
    }
    var body: some View {
        VStack(spacing: 6) {
            HStack {
                if advanced {
                Button { manager = true } label: {
                    Image(systemName: tabs[index].ephemeral ? "eye.slash" : "square.on.square")
                }.accessibilityLabel("Tabs, bookmarks and history")
                }
                TextField("Address", text: $address).textInputAutocapitalization(.never).keyboardType(.URL)
                    .autocorrectionDisabled().textFieldStyle(.roundedBorder).submitLabel(.go).onSubmit { navigate(address) }
                Button("Go") { navigate(address) }
            }.padding(.horizontal, 10).padding(.top, 6)
            if tabs[index].ephemeral { Text("Private tab · No saved history").font(.caption) }
            ZStack {
                ForEach(advanced ? tabs : [tabs[index]]) { tab in
                    WebView(address: tab.url, reloadID: tab.request, ephemeral: tab.ephemeral, didVisit: { record(tab.id, url: $0) })
                        .opacity(tab.id == tabs[index].id ? 1 : 0)
                        .allowsHitTesting(tab.id == tabs[index].id)
                        .accessibilityHidden(tab.id != tabs[index].id)
                }
            }
        }
        .onChange(of: browserRequest, initial: true) { _, value in if !value.isEmpty { navigate(value); browserRequest = "" } }
        .onChange(of: advanced) { _, enabled in
            if !enabled {
                manager = false
                let current = tabs[index]
                let remaining = tabs.filter { !$0.ephemeral }
                index = remaining.firstIndex(where: { $0.id == current.id }) ?? 0
                tabs = remaining.isEmpty ? [BrowserTab()] : remaining
                address = tabs[index].url
            }
        }
        .sheet(isPresented: $manager) {
            NavigationStack {
                List {
                    Section("Tabs") {
                        ForEach(tabs) { tab in
                            HStack {
                                Button { if let i = tabs.firstIndex(where: { $0.id == tab.id }) { select(i) } } label: {
                                    Label(tab.url, systemImage: tab.ephemeral ? "eye.slash" : "globe").lineLimit(2)
                                }
                                Spacer()
                                Button("Close") {
                                    let active = tabs[index].id
                                    tabs.removeAll { $0.id == tab.id }
                                    if tabs.isEmpty { tabs = [BrowserTab()] }
                                    index = tabs.firstIndex(where: { $0.id == active }) ?? 0
                                    address = tabs[index].url
                                }
                            }.buttonStyle(.borderless)
                        }
                        ForEach([false,true], id: \.self) { privacy in
                            Button(privacy ? "New private tab" : "New tab") {
                                tabs.append(BrowserTab(ephemeral: privacy))
                                select(tabs.count - 1)
                            }.disabled(tabs.count >= 8)
                        }
                    }
                    Section("Bookmarks") {
                        Button("Bookmark current page") {
                            let url = tabs[index].url
                            marks = ([url] + marks.components(separatedBy: "\n").filter { !$0.isEmpty && $0 != url }).joined(separator: "\n")
                        }.disabled(tabs[index].ephemeral)
                        ForEach(marks.split(separator: "\n").map(String.init), id: \.self) { link in
                            Button(link) { navigate(link) }.swipeActions {
                                Button("Delete", role: .destructive) { marks = marks.components(separatedBy: "\n").filter { $0 != link }.joined(separator: "\n") }
                            }
                        }
                    }
                    Section("History") {
                        Button("Clear history", role: .destructive) { history = "" }
                        ForEach(history.split(separator: "\n").map(String.init), id: \.self) { link in
                            Button(link) { navigate(link) }
                        }
                    }
                }.navigationTitle("Browser")
                .toolbar { Button("Done") { manager = false } }
            }
        }
    }
}

final class AppContentWebView: WKWebView {
    var useFullWidth = false {
        didSet {
            guard useFullWidth != oldValue else { return }
            safeAreaInsetsDidChange()
            setNeedsLayout()
        }
    }

    override var safeAreaInsets: UIEdgeInsets {
        var insets = super.safeAreaInsets
        if useFullWidth {
            insets.left = 0
            insets.right = 0
        }
        return insets
    }
}

struct WebView: UIViewRepresentable {
    @AppStorage("expandAppContent") private var expandAppContent = false

    let address: String
    let reloadID: UUID
    var ephemeral = false
    var didVisit: ((String) -> Void)? = nil
    func makeUIView(context: Context) -> AppContentWebView {
        let configuration = WKWebViewConfiguration()
        if ephemeral { configuration.websiteDataStore = .nonPersistent() }
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let view = AppContentWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        return view
    }
    func updateUIView(_ view: AppContentWebView, context: Context) {
        context.coordinator.visit = didVisit
        view.useFullWidth = expandAppContent
        view.scrollView.contentInsetAdjustmentBehavior = expandAppContent ? .never : .automatic
        guard context.coordinator.lastID != reloadID else { return }
        context.coordinator.lastID = reloadID
        if let url = URL(string: address) { view.load(URLRequest(url: url)) }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastID: UUID?
        var visit: ((String) -> Void)?
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if let url = webView.url { visit?(url.absoluteString) }
        }
    }
}

struct YouTubePanel: View {
    @State private var address = "https://www.youtube.com"
    @State private var loadedAddress = "https://www.youtube.com"
    @State private var reloadID = UUID()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "play.rectangle.fill")
                    .foregroundStyle(.red)
                TextField("Search YouTube or enter a video link", text: $address)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.go)
                    .onSubmit(loadAddress)
                Button(action: loadAddress) {
                    Text("Go").fontWeight(.semibold).foregroundStyle(.black)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            WebView(address: loadedAddress, reloadID: reloadID)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .systemBackground))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
    }

    private func loadAddress() {
        let value = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if value.contains("youtube.com") || value.contains("youtu.be") {
            var urlText = value
            if !urlText.contains("://") { urlText = "https://" + urlText }
            guard let url = URL(string: urlText),
                  let scheme = url.scheme,
                  ["http", "https"].contains(scheme),
                  let host = url.host,
                  (host == "youtube.com" || host.hasSuffix(".youtube.com") || host == "youtu.be") else { return }
            loadedAddress = url.absoluteString
            address = url.absoluteString
        } else {
            let query = value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? value
            loadedAddress = "https://m.youtube.com/results?search_query=" + query
            address = value
        }
        reloadID = UUID()
    }
}

struct FlixedPanel: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "tv.fill")
                .font(.system(size: 54, weight: .medium))
                .foregroundStyle(.tint)

            Text("Flixed")
                .font(.largeTitle.bold())

            Text("Flixed is installed separately on this iPhone. Thompsons OS can’t open it directly yet because its app launch link hasn’t been provided.")
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 420)

            Text("Open Flixed from your iPhone Home Screen.")
                .font(.callout.weight(.semibold))
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
    }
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

private struct DisplayMetrics: UIViewRepresentable {
    @Binding var report: String
    final class Probe: UIView {
        var publish: ((String) -> Void)?
        override func didMoveToWindow() { super.didMoveToWindow(); refresh() }
        override func layoutSubviews() { super.layoutSubviews(); refresh() }
        override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); refresh() }
        func refresh() {
            guard let window, let scene = window.windowScene else { return }
            let display = scene.screen.bounds.size
            let size = window.bounds.size
            let inset = window.safeAreaInsets
            let value = "Screen \(Int(display.width)) × \(Int(display.height)) pt\nWindow \(Int(size.width)) × \(Int(size.height)) pt\nRight inset \(Int(inset.right)) pt · Bottom \(Int(inset.bottom)) pt"
            DispatchQueue.main.async { [weak self] in self?.publish?(value) }
        }
    }
    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        probe.publish = { if report != $0 { report = $0 } }
        return probe
    }
    func updateUIView(_ view: Probe, context: Context) { view.refresh() }
}

struct SettingsPanel: View {
    @State private var showFeatures = false
    @AppStorage("showLaunchCheck") private var showLaunchCheck = false
    @AppStorage("expandAppContent") private var expandAppContent = false
    @AppStorage("extendSide") private var extendSide = false
    @AppStorage("extendBottom") private var extendBottom = false
    @AppStorage("thompsonsFullScreen") private var fullScreen = true
    @AppStorage("workspacePercent") private var resolution = 100
    @AppStorage("interfacePercent") private var zoom = 100
    @Environment(\.workspaceSize) private var workspace
    @State private var metrics = "Measuring display…"
    @AppStorage("thompsonsReduceMotion") private var reduceMotion = false
    @AppStorage("thompsonsShowClock") private var showClock = true
    @AppStorage("thompsonsHaptics") private var haptics = true
    @AppStorage("thompsonsWallpaper") private var wallpaper = "Aurora Peaks"
    @AppStorage("thompsonsTheme") private var theme = "Aurora Glass"

    private let themes = ["Aurora Glass", "Obsidian", "Ocean Luxe", "Sakura Bloom", "Emerald Isle", "Solar Flare", "Arctic Glow", "Cyber Neon", "Royal Amethyst", "Desert Dusk", "Graphite Pro", "Rose Gold", "Copper", "Mint Frost"]

    var body: some View {
        Form {
            Section {
                Button { showFeatures = true } label: {
                    HStack {
                        Label("Features", systemImage: "slider.horizontal.3")
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                }
                .sheet(isPresented: $showFeatures) { FeatureControls() }
                Toggle("Show startup check on launch", isOn: $showLaunchCheck)
            }
            Section("Display") {
                Toggle("Full screen", isOn: $fullScreen)
                Toggle("Extend app content", isOn: $expandAppContent)
                Text("Use the available width inside apps, including Browser and YouTube. Sites can still set their own margins.")
                    .font(.caption).foregroundStyle(.secondary)
                if fullScreen {
                    Toggle("Extend to right edge", isOn: $extendSide)
                    Toggle("Extend to bottom edge", isOn: $extendBottom)
                    Text("Uses space under system controls inside this window. Turn off an edge if it covers buttons.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button("Reset display settings") {
                    expandAppContent = false
                    extendSide = false
                    extendBottom = false
                    zoom = 100
                    resolution = 100
                    fullScreen = true
                }
                Picker("Layout resolution", selection: $resolution) {
                    Text("Lower (90%)").tag(90)
                    Text("Default (100%)").tag(100)
                    Text("More space (115%)").tag(115)
                    Text("Maximum (130%)").tag(130)
                }
                Stepper("Interface size: \(zoom)%", value: $zoom, in: 80...125, step: 5)
                Text("Usable layout: \(Int(workspace.width.rounded())) × \(Int(workspace.height.rounded())) pt")
                    .font(.footnote.monospacedDigit())
                Text("Higher layout resolution fits more on screen. Increase interface size for larger text and controls. These settings apply inside Thompsons OS only.")
                    .font(.caption).foregroundStyle(.secondary)
                Text(metrics).font(.footnote.monospacedDigit())
                    .background { DisplayMetrics(report: $metrics) }
            }
            DeviceTools()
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
                    ForEach(["Aurora Peaks", "Deep Space", "Sakura Garden", "Emerald Coast", "Golden Dunes", "Glacier Blue", "Midnight City", "Autumn Forest", "Crimson Nebula", "Moonlit Lake", "Soft Graphite", "Ocean Mist", "My Photo"], id: \.self) { Text($0).tag($0) }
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
        .contentMargins(.bottom, 20, for: .scrollContent)
    }
}
struct VaultArtwork: View {
    let style: String

    private var accent: Color {
        switch style {
        case "Cyber Vault": return Color(red: 0.20, green: 0.82, blue: 1.0)
        case "Classic Vault": return Color(red: 0.78, green: 0.66, blue: 0.43)
        default: return Color(red: 0.60, green: 0.72, blue: 0.84)
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack {
                LinearGradient(colors: style == "Cyber Vault"
                    ? [Color(red: 0.015, green: 0.06, blue: 0.14), Color(red: 0.02, green: 0.16, blue: 0.25)]
                    : (style == "Classic Vault" ? [Color(red: 0.13, green: 0.12, blue: 0.10), Color(red: 0.30, green: 0.25, blue: 0.17)] : [Color(red: 0.08, green: 0.11, blue: 0.15), Color(red: 0.25, green: 0.31, blue: 0.38)]),
                    startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(LinearGradient(colors: [Color.white.opacity(0.24), Color.black.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: side * 0.88, height: side * 0.88)
                Circle().stroke(accent.opacity(0.9), lineWidth: max(2, side * 0.025))
                    .frame(width: side * 0.76, height: side * 0.76)
                Circle().stroke(Color.white.opacity(0.22), lineWidth: max(1, side * 0.012))
                    .frame(width: side * 0.62, height: side * 0.62)
                Circle().stroke(accent.opacity(0.75), style: StrokeStyle(lineWidth: max(2, side * 0.025), dash: style == "Cyber Vault" ? [5, 4] : []))
                    .frame(width: side * 0.45, height: side * 0.45)
                ForEach(0..<8, id: \.self) { index in
                    Capsule().fill(accent.opacity(0.9))
                        .frame(width: max(3, side * 0.045), height: max(8, side * 0.13))
                        .offset(y: -side * 0.34)
                        .rotationEffect(.degrees(Double(index) * 45))
                }
                Circle().fill(LinearGradient(colors: [Color.white.opacity(0.22), Color.black.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: side * 0.25, height: side * 0.25)
                    .overlay {
                        Image(systemName: style == "Cyber Vault" ? "lock.shield.fill" : "lock.fill")
                            .font(.system(size: side * 0.12, weight: .bold)).foregroundStyle(accent)
                    }
                if style == "Classic Vault" {
                    ForEach(0..<4, id: \.self) { index in
                        Capsule().fill(accent.opacity(0.9)).frame(width: side * 0.06, height: side * 0.19)
                            .offset(y: -side * 0.27).rotationEffect(.degrees(Double(index) * 90))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct VaultLockScreen: View {
    let style: String
    let onUnlock: () -> Void
    @State private var strokes: [[CGPoint]] = []
    @State private var message = "Draw the word Ben below to unlock"
    @State private var isChecking = false

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                LinearGradient(colors: [Color(red: 0.015, green: 0.025, blue: 0.055), Color(red: 0.035, green: 0.07, blue: 0.12), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                VStack(spacing: 16) {
                    Spacer(minLength: 8)
                    Text("THOMPSONS OS").font(.system(size: 12, weight: .bold, design: .rounded)).tracking(4).foregroundStyle(.white.opacity(0.68))
                    VaultArtwork(style: style).frame(width: min(proxy.size.width * 0.68, 270), height: min(proxy.size.width * 0.68, 270))
                        .shadow(color: .black.opacity(0.55), radius: 24, y: 12)
                    Text("THE VAULT").font(.system(size: 27, weight: .black, design: .rounded)).tracking(3).foregroundStyle(.white)
                    Text("SECURE ACCESS REQUIRED").font(.system(size: 10, weight: .semibold, design: .monospaced)).tracking(2).foregroundStyle(.white.opacity(0.55))
                    VStack(spacing: 10) {
                        HStack {
                            Text("SIGNATURE AUTHENTICATION").font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(1.2)
                            Spacer()
                            Button("Clear") { strokes = []; message = "Draw the word Ben below to unlock" }
                                .font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
                        }
                        .foregroundStyle(.white.opacity(0.7))
                        ZStack {
                            RoundedRectangle(cornerRadius: 16).fill(Color.white.opacity(0.07))
                            RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.18), lineWidth: 1)
                            Canvas { context, size in
                                for stroke in strokes {
                                    guard let first = stroke.first else { continue }
                                    var path = Path()
                                    path.move(to: first)
                                    for point in stroke.dropFirst() { path.addLine(to: point) }
                                    context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                                }
                            }
                            .padding(8)
                            .contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                                if strokes.isEmpty || strokes[strokes.count - 1].isEmpty {
                                    strokes.append([value.location])
                                } else {
                                    strokes[strokes.count - 1].append(value.location)
                                }
                            }.onEnded { _ in strokes.append([]) })
                            if strokes.isEmpty {
                                Text("Write Ben here").font(.system(size: 15, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.28)).allowsHitTesting(false)
                            }
                        }
                        .frame(height: min(110, proxy.size.height * 0.16))
                        Text(message).font(.caption).foregroundStyle(message.contains("Access granted") ? .green : .white.opacity(0.65)).frame(maxWidth: .infinity, alignment: .leading)
                        Button(action: checkDrawing) {
                            HStack(spacing: 10) {
                                if isChecking { ProgressView().tint(.black) }
                                Image(systemName: "lock.open.fill")
                                Text(isChecking ? "CHECKING..." : "UNLOCK VAULT").font(.system(size: 13, weight: .bold, design: .rounded)).tracking(1.5)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 15)
                            .background(LinearGradient(colors: [Color(red: 0.25, green: 0.75, blue: 0.98), Color(red: 0.16, green: 0.48, blue: 0.82)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 13))
                            .foregroundStyle(.black)
                        }
                        .disabled(strokes.isEmpty || isChecking)
                    }
                    .padding(16)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.12), lineWidth: 1))
                    .padding(.horizontal, 22)
                    Spacer(minLength: 8)
                    Text("THOMPSONS • PRIVATE ACCESS").font(.system(size: 9, weight: .medium, design: .monospaced)).tracking(2).foregroundStyle(.white.opacity(0.35))
                }
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }

    private func checkDrawing() {
        guard !strokes.isEmpty else { return }
        isChecking = true
        message = "Checking signature…"
        let size = CGSize(width: 640, height: 220)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.setFill()
            context.cgContext.fill(CGRect(origin: .zero, size: size))
            UIColor.black.setStroke()
            let cg = context.cgContext
            cg.setLineWidth(13)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)
            for stroke in strokes {
                guard let first = stroke.first else { continue }
                cg.beginPath()
                cg.move(to: CGPoint(x: first.x * size.width / 300, y: first.y * size.height / 110))
                for point in stroke.dropFirst() {
                    cg.addLine(to: CGPoint(x: point.x * size.width / 300, y: point.y * size.height / 110))
                }
                cg.strokePath()
            }
        }
        var accepted = false
        if let cgImage = image.cgImage {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["en-US"]
            if let handler = try? VNImageRequestHandler(cgImage: cgImage), (try? handler.perform([request])) != nil {
                let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ").lowercased()
                accepted = text.contains("ben")
            }
        }
        isChecking = false
        if accepted {
            message = "Access granted. Welcome."
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            withAnimation(.easeInOut(duration: 0.65)) { onUnlock() }
        } else {
            message = "Signature not recognised. Try writing Ben clearly."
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

private enum DeviceCheck {
    static func verify() async throws -> Bool {
        guard Bundle.main.object(forInfoDictionaryKey: "NSFaceIDUsageDescription") != nil else { return false }
        return try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Access Thompsons OS")
    }
}

private struct ProtectedDesktop: View {
    @AppStorage("featureNotices") private var noticesEnabled = true
    @AppStorage("osNotices") private var notices = 0
    @AppStorage("osLock") var enabled = false
    @Environment(\.scenePhase) var phase
    @State private var unlocked = false
    @State private var message = ""
    var body: some View {
        Group {
            if !enabled || unlocked {
                LaunchCheck()
            } else {
                ZStack {
                    LinearGradient(colors: [.indigo, .black], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
                    VStack(spacing: 22) {
                        Image(systemName: "lock.fill")
                        TimelineView(.periodic(from: .now, by: 1)) { tick in
                            Text(tick.date, style: .time).font(.system(size: 54, weight: .bold))
                        }
                        Text("Thompsons OS")
                        Text(noticesEnabled && notices > 0 ? "AI replies: \(notices) · Unlock to view" : "No new notifications").font(.footnote)
                        Button("Unlock") {
                            Task {
                                do { unlocked = try await DeviceCheck.verify() }
                                catch { message = error.localizedDescription }
                            }
                        }.buttonStyle(.borderedProminent)
                        Text(message).font(.caption)
                    }.padding()
                }
            }
        }
        .onChange(of: enabled) { _, active in unlocked = active }
        .onChange(of: phase) { _, value in
            if value == .background { unlocked = false }
        }
    }
}

private struct PreferencesFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

private struct DeviceTools: View {
    @AppStorage("featureBackup") private var allowBackup = true
    @AppStorage("featureMonitor") private var allowMonitor = true
    @AppStorage("osLock") var locked = false
    @AppStorage("autoDesktop") var desktop = false
    @AppStorage("quickAI") var quickAI = true
    @State private var status = ""
    @State private var monitor = false
    @State private var exporting = false
    @State private var importing = false
    @State private var pending: [String: Any] = [:]
    @State private var confirm = false
    @State private var document = PreferencesFile(data: Data())
    private let flags = ["featureQuickSwitcher","featureMiniApps","featureAIArchive","featureAIResearchMode","wallpaperEffects","featureSplit","featureFolders","featureIcons","featureCache","featureNotices","featureBrowser","featureMonitor","featureBackup","quickAI","autoDesktop","homeWidget","thompsonsFullScreen","expandAppContent","extendSide","extendBottom","thompsonsShowClock","thompsonsReduceMotion","thompsonsHaptics","widgetLarge","widgetBelow"]
    private let strings = ["miniCatalogueInstalled","iconAppearance","splitAxisPreference","thompsonsTheme","thompsonsWallpaper","thompsonsAppOrder","homeDockOrder","folderMap","iconMap","widgetKind"]
    private let numbers = ["homeColumns","interfacePercent","workspacePercent","homeIconScale"]
    private var keys: [String] { flags + strings + numbers }
    private func read(_ url: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try FileHandle(forReadingFrom: url).read(upToCount: 131073) ?? Data()
        guard data.count <= 131072,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              object["ThompsonsLayout"] as? Int == 1,
              let values = object["settings"] as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
        for (key,value) in values {
            if flags.contains(key), value is Bool { continue }
            if strings.contains(key), let text = value as? String, text.count < 12000 {
                if key == "thompsonsAppOrder" {
                    let list = text.split(separator: "|")
                    guard Set(list).count == list.count else { throw CocoaError(.fileReadCorruptFile) }
                }
                if ["folderMap","iconMap"].contains(key), !text.isEmpty {
                    let map = try JSONDecoder().decode([String:String].self, from: Data(text.utf8))
                    guard map.values.allSatisfy({ $0.count <= 64 }) else { throw CocoaError(.fileReadCorruptFile) }
                }
                continue
            }
            if key == "homeIconScale", let n = value as? Double, (0.75...1.35).contains(n) { continue }
            if let n = value as? Int {
                if key == "homeColumns" && [0,3,4,5,6].contains(n) { continue }
                if key == "workspacePercent" && [90,100,115,130].contains(n) { continue }
                if key == "interfacePercent" && (80...125).contains(n) { continue }
            }
            throw CocoaError(.fileReadCorruptFile)
        }
        pending = values
        confirm = true
    }
    var body: some View {
        Section("System") {
            Toggle("Desktop on wide screens", isOn: $desktop)
            Toggle("Floating AI shortcut", isOn: $quickAI)
            Button(locked ? "Disable app lock" : "Enable app lock") {
                Task {
                    do {
                        if try await DeviceCheck.verify() { locked.toggle(); status = locked ? "Locks when backgrounded. Open sessions will close." : "App lock off" }
                        else { status = "Authentication unavailable in this host." }
                    } catch { status = error.localizedDescription }
                }
            }
            Text("App lock closes open sessions when you leave. Save work first.").font(.caption)
            if allowMonitor { Button("System monitor") { monitor = true }.sheet(isPresented: $monitor) { NavigationStack { SystemReadout() } } }
            if allowBackup {
            Button("Export layout and settings") {
                let values = UserDefaults.standard.dictionaryRepresentation().filter { keys.contains($0.key) }
                do {
                    document = PreferencesFile(data: try JSONSerialization.data(withJSONObject: ["ThompsonsLayout": 1, "settings": values] as [String:Any]))
                    exporting = true
                } catch { status = error.localizedDescription }
            }
            .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "Thompsons-Layout") {
                do { _ = try $0.get(); status = "Backup saved" } catch { status = error.localizedDescription }
            }
            Button("Restore layout and settings") { importing = true }
                .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) {
                    do { try read($0.get()) } catch { status = error.localizedDescription }
                }
                .confirmationDialog("Replace display preferences and Home Screen layout?", isPresented: $confirm) {
                    Button("Restore", role: .destructive) {
                        for key in keys { UserDefaults.standard.set(pending[key], forKey: key) }
                        status = "Layout restored"
                    }
                }
            }
            if !status.isEmpty { Text(status).font(.caption) }
        }
    }
}

private struct SystemReadout: View {
    @State private var previous = false
    func bytes(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }
    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { _ in
            let level = UIDevice.current.batteryLevel
            let disk = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
            List {
                LabeledContent("Battery", value: level < 0 ? "Unavailable" : "\(Int((level * 100).rounded()))%")
                LabeledContent("Physical memory", value: bytes(Int64(ProcessInfo.processInfo.physicalMemory)))
                if let free = disk?[.systemFreeSize] as? NSNumber { LabeledContent("Free storage", value: bytes(free.int64Value)) }
                if let total = disk?[.systemSize] as? NSNumber { LabeledContent("Total storage", value: bytes(total.int64Value)) }
            }
        }.navigationTitle("System monitor")
        .onAppear { previous = UIDevice.current.isBatteryMonitoringEnabled; UIDevice.current.isBatteryMonitoringEnabled = true }
        .onDisappear { UIDevice.current.isBatteryMonitoringEnabled = previous }
    }
}

private struct FeatureControls: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("featureSplit") private var split = true
    @AppStorage("autoDesktop") private var desktop = false
    @AppStorage("featureFolders") private var folders = true
    @AppStorage("featureIcons") private var icons = true
    @AppStorage("homeWidget") private var widget = true
    @AppStorage("quickAI") private var quick = true
    @AppStorage("featureNotices") private var alerts = true
    @AppStorage("featureBrowser") private var browser = true
    @AppStorage("featureMonitor") private var monitor = true
    @AppStorage("featureBackup") private var backup = true
    @AppStorage("featureCache") private var cache = true
    @AppStorage("osLock") private var locked = false
    @AppStorage("featureQuickSwitcher") private var quickSwitcher = true
    @AppStorage("featureMiniApps") private var miniApps = true
    @AppStorage("featureAIArchive") private var aiArchive = true
    @AppStorage("featureAIResearchMode") private var research = true
    @AppStorage("aiIncludeContext") private var aiContext = false
    @AppStorage("miniCatalogueInstalled") private var installedMini = ""
    @AppStorage("splitAxisPreference") private var splitDirection = "Automatic"
    @AppStorage("widgetKind") private var widgetKind = "Day"
    @AppStorage("widgetLarge") private var largeWidget = true
    @AppStorage("widgetBelow") private var widgetBelow = false
    @AppStorage("iconAppearance") private var iconAppearance = "Gradient"
    @AppStorage("wallpaperEffects") private var effects = true
    @AppStorage("thompsonsReduceMotion") private var reduceMotion = false
    @AppStorage("thompsonsAIShowSuggestions") private var suggestions = true
    private func miniToggle(_ name: String) -> Binding<Bool> {
        Binding(get: { MiniCatalogue.installed(installedMini).contains(name) }, set: { value in
            var installed = MiniCatalogue.installed(installedMini)
            if value && !installed.contains(name) { installed.append(name) }
            else if !value { installed.removeAll { $0 == name } }
            installedMini = installed.joined(separator: "|")
        })
    }
    @State private var verifying = false
    @State private var failure = ""
    @State private var confirm = false
    @State private var target = false
    private var switches: [Binding<Bool>] {
        [$split,$desktop,$quickSwitcher,$folders,$icons,$widget,$miniApps,$quick,$alerts,$aiArchive,$research,$suggestions,$browser,$monitor,$backup,$cache,$effects]
    }
    private func request(_ value: Bool) {
        target = value
        confirm = true
    }
    private func verify(_ value: Bool) {
        guard !verifying else { return }
        verifying = true
        failure = ""
        Task {
            defer { verifying = false }
            do {
                if try await DeviceCheck.verify() { locked = value }
                else { failure = "Device authentication unavailable." }
            } catch { failure = error.localizedDescription }
        }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Button("Enable all") { request(true) }.disabled(switches.allSatisfy { $0.wrappedValue })
                        Spacer()
                        Button("Disable all", role: .destructive) { request(false) }.disabled(!aiContext && !switches.contains { $0.wrappedValue })
                    }.buttonStyle(.borderless)
                } header: {
                    Text("\(switches.filter { $0.wrappedValue }.count) of \(switches.count) enabled")
                } footer: {
                    Text("Changes save automatically. Bulk controls keep display sizing and App Lock unchanged. Chat context requires a separate opt-in.")
                }
                Section("Workspace") {
                    Toggle("Split view", isOn: $split)
                    Toggle("Desktop on wide screens", isOn: $desktop)
                    Toggle("Quick app switcher", isOn: $quickSwitcher)
                    if split {
                        Picker("Split direction", selection: $splitDirection) {
                            ForEach(["Automatic","Horizontal","Vertical"], id: \.self) { Text($0) }
                        }
                        Text("Horizontal needs at least 480 points of usable width.").font(.caption)
                    }
                }
                Section("Personalisation") {
                    Toggle("App folders", isOn: $folders)
                    Toggle("Custom app symbols", isOn: $icons)
                    Toggle("Home Screen widget", isOn: $widget)
                    if widget {
                        Picker("Widget content", selection: $widgetKind) {
                            ForEach(["Day","Clock","Calendar","Recent apps","Focus timer"], id: \.self) { Text($0) }
                        }
                        Toggle("Large widget", isOn: $largeWidget)
                        Toggle("Widget below apps", isOn: $widgetBelow)
                    }
                    Picker("Icon appearance", selection: $iconAppearance) {
                        ForEach(["Gradient","Solid","Outline"], id: \.self) { Text($0) }
                    }
                    NavigationLink("Themes and photo wallpaper") { PersonalisationPanel().navigationTitle("Personalisation") }
                }
                Section("Mini-apps") {
                    Toggle("Enable mini-apps", isOn: $miniApps)
                    if miniApps {
                        ForEach(MiniCatalogue.names, id: \.self) { name in Toggle(name, isOn: miniToggle(name)) }
                    }
                    Text("Turning these off hides mini-apps without deleting notes or timer settings.").font(.caption)
                }
                Section("AI Assistant") {
                    Toggle("Floating AI shortcut", isOn: $quick)
                    Toggle("AI reply notifications", isOn: $alerts)
                    Toggle("Saved conversation archive", isOn: $aiArchive)
                    Toggle("Web research control", isOn: $research)
                    Toggle("Suggested prompts", isOn: $suggestions)
                    Toggle("Include recent chat context", isOn: $aiContext)
                    Text("Archive off stops automatic archiving but keeps existing saved chats. The active chat is still saved locally. Web research control affects the AI toolbar; the existing backend can still look up current information. Context sends up to six recent messages to your configured Worker.").font(.caption)
                }
                Section("Browser") {
                    Toggle("Advanced browser", isOn: $browser)
                    Text("Off uses a single page without recording new history. Private tabs close. Bookmarks and saved history stay on this device.").font(.caption)
                }
                Section("System") {
                    Toggle("System monitor", isOn: $monitor)
                    Toggle("Backup and restore", isOn: $backup)
                }
                Section("Performance") {
                    Toggle("Keep recent apps in memory", isOn: $cache)
                    Toggle("Wallpaper effects", isOn: $effects)
                    Toggle("Reduce animations", isOn: $reduceMotion)
                    Text("Turning off the cache can close unsaved work in inactive apps.").font(.caption)
                }
                Section("Security") {
                    Toggle("App Lock", isOn: Binding(get: { locked }, set: verify)).disabled(verifying)
                    Text("Requires device authentication to change. Locking closes open sessions when you leave.").font(.caption)
                    if !failure.isEmpty { Text(failure).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Features")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog(target ? "Enable all optional features?" : "Disable all optional features?", isPresented: $confirm, titleVisibility: .visible) {
                Button(target ? "Enable all" : "Disable all", role: target ? nil : .destructive) {
                    for setting in switches { setting.wrappedValue = target }
                    if !target { aiContext = false }
                }
            } message: {
                Text(target ? "App Lock will stay unchanged." : "Split view, mini-apps and private tabs will close. Inactive apps may lose unsaved work. Saved notes, conversations, layouts, bookmarks and App Lock stay intact.")
            }
        }
    }
}


private struct LaunchCheck: View {
    @AppStorage("showLaunchCheck") private var alwaysCheck = false
    @AppStorage("launchCheck118Passed") private var passed = false
    @AppStorage("desktopStarting") private var pending = false
    @State private var opening = false
    @State private var testing = false
    @State private var ready = false

    var body: some View {
        Group {
            if ready {
                ScaledDesktop()
                    .task {
                        do { try await Task.sleep(for: .seconds(4)) } catch { return }
                        pending = false
                        passed = true
                    }
            } else if testing {
                InputCheck { testing = false }
            } else {
                ScrollView {
                    VStack(spacing: 20) {
                        Image(systemName: "desktopcomputer").font(.system(size: 44)).foregroundStyle(.mint)
                        Text("Thompsons OS").font(.largeTitle.bold())
                        Text("Startup check · 118").foregroundStyle(.secondary)
                        if pending && !opening {
                            Text("The last Home Screen launch didn’t finish. You can test speech separately.")
                        }
                        Button("Open Home Screen") { opening = true }
                            .buttonStyle(.borderedProminent)
                        Button("Test microphone and speech") { testing = true }
                            .buttonStyle(.bordered)
                        Text("The test displays your words without running commands. After a successful launch this screen is skipped unless enabled in Settings.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }.multilineTextAlignment(.center).padding(28).padding(.top, 36)
                }
                .disabled(opening)
                .onAppear { if passed && !pending && !alwaysCheck { opening = true } }
                .task(id: opening) {
                    guard opening else { return }
                    pending = true
                    await Task.yield()
                    if !Task.isCancelled { ready = true }
                }
            }
        }
    }
}

private struct InputCheck: View {
    let back: () -> Void
    @StateObject private var speech = VoiceCommandRecognizer()
    @Environment(\.scenePhase) private var phase
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Speech test").font(.title.bold())
                Text("Tap Start, then say “Open Files”. Apple speech recognition may use the network. No command will run.")
                Text(speech.status).foregroundStyle(.mint)
                Text(speech.transcript).font(.headline)
                Button(speech.requesting || speech.isListening ? "Stop" : "Start") {
                    if speech.requesting || speech.isListening { speech.stop() }
                    else { speech.start() }
                }.buttonStyle(.borderedProminent)
                Button("Back to startup check") { speech.stop(); back() }
            }.multilineTextAlignment(.center).padding(28).padding(.top, 36)
        }
        .onDisappear { speech.stop() }
        .onChange(of: phase) { _, value in if value == .background { speech.stop() } }
    }
}

private enum MiniCatalogue {
    static let names = ["Notes", "Calculator", "Timer"]
    static let descriptions = ["Write and save quick notes locally", "Basic arithmetic with a running result", "Countdown timer with an end time"]
    static let icons = ["note.text", "plus.forwardslash.minus", "timer"]
    static func installed(_ raw: String) -> [String] {
        let values = Set(raw.split(separator: "|").map(String.init))
        return names.filter { values.contains($0) }
    }
}

private struct MiniNotes: View {
    @AppStorage("miniNotesText") private var notes = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quick notes").font(.headline)
            TextEditor(text: $notes).frame(minHeight: 100)
                .padding(6).background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            HStack {
                Text("Saved on this device").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Copy") { UIPasteboard.general.string = notes }
            }
        }.padding()
    }
}

private struct MiniCalculator: View {
    @State private var first = ""
    @State private var second = ""
    @State private var operation = "+"
    private var result: String {
        guard let a = Double(first), let b = Double(second), a.isFinite, b.isFinite else { return "Enter two numbers" }
        let n: Double
        switch operation {
        case "-": n = a - b
        case "×": n = a * b
        case "÷":
            guard b != 0 else { return "Cannot divide by zero" }
            n = a / b
        default: n = a + b
        }
        return n.isFinite ? n.formatted(.number.precision(.fractionLength(0...10))) : "Result out of range"
    }
    var body: some View {
        Form {
            TextField("First number", text: $first).keyboardType(.numbersAndPunctuation)
            Picker("Operation", selection: $operation) {
                ForEach(["+", "-", "×", "÷"], id: \.self) { Text($0) }
            }.pickerStyle(.segmented)
            TextField("Second number", text: $second).keyboardType(.numbersAndPunctuation)
            Text(result).font(.title2.monospacedDigit()).textSelection(.enabled)
            Button("Clear") { first = ""; second = ""; operation = "+" }
        }
    }
}

private struct MiniTimer: View {
    @AppStorage("miniTimerEnd") private var end = 0.0
    @AppStorage("miniTimerMinutes") private var minutes = 5
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
            let remaining = Int(max(0, min(86399, ceil(end - tick.date.timeIntervalSince1970))))
            VStack(spacing: 22) {
                Text(String(format: "%02d:%02d", remaining / 60, remaining % 60))
                    .font(.system(size: 48, weight: .semibold, design: .monospaced)).minimumScaleFactor(0.5)
                    .accessibilityLabel("\(remaining / 60) minutes \(remaining % 60) seconds")
                if end > 0 && remaining == 0 { Text("Time is up").foregroundStyle(.tint) }
                Stepper("\(minutes) minutes", value: $minutes, in: 1...120).disabled(remaining > 0)
                Button(remaining > 0 ? "Stop" : "Start") {
                    end = remaining > 0 ? 0 : Date.now.timeIntervalSince1970 + Double(minutes * 60)
                }.buttonStyle(.borderedProminent)
                Text("Timer continues by clock time when the app is closed. It does not play a background alarm.").font(.caption).foregroundStyle(.secondary)
            }.padding()
        }
    }
}

private struct CatalogueRow: View {
    let name: String
    let description: String
    let symbol: String
    let installed: Bool
    let action: () -> Void
    var body: some View {
        HStack {
            Image(systemName: symbol).font(.title2).foregroundStyle(.tint).frame(width: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(name).font(.headline)
                Text(description).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button(installed ? "Remove" : "Get", action: action).buttonStyle(.bordered)
        }.padding(.vertical, 4)
    }
}
