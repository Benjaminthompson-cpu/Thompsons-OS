#!/usr/bin/env python3
"""Add an in-process Windows Apps launcher to the verified Linux + AI host."""
import pathlib, plistlib, sys
repo = pathlib.Path(sys.argv[1]).resolve()
runner = pathlib.Path(sys.argv[2]).resolve()
def once(s, old, new):
    if s.count(old) != 1: raise RuntimeError("Changed anchor: " + old[:100] + " count=" + str(s.count(old)))
    return s.replace(old, new, 1)
desktop = runner / "app/LinuxRunner/ThompsonsDesktop.swift"
s = desktop.read_text()
s = once(s, "struct DesktopView: View {", """
private struct ThompsonsWindowsAppsActionKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}
extension EnvironmentValues {
    var thompsonsOpenWindowsApps: (() -> Void)? {
        get { self[ThompsonsWindowsAppsActionKey.self] }
        set { self[ThompsonsWindowsAppsActionKey.self] = newValue }
    }
}
struct DesktopView: View {""")
s = once(s, "    @Environment(\\.thompsonsOpenLinuxApps) private var openLinuxApps",
            "    @Environment(\\.thompsonsOpenLinuxApps) private var openLinuxApps\n    @Environment(\\.thompsonsOpenWindowsApps) private var openWindowsApps")
s = once(s, '"Dot", "Linux Apps", "Store"', '"Dot", "Linux Apps", "Windows Apps", "Store"')
s = once(s, 'builtInApps.filter { $0 != "Linux Apps" || openLinuxApps != nil }',
         'builtInApps.filter { ($0 != "Linux Apps" || openLinuxApps != nil) && ($0 != "Windows Apps" || openWindowsApps != nil) }')
s = s.replace('&& $0 != "Linux Apps"', '&& $0 != "Linux Apps" && $0 != "Windows Apps"')
s = once(s, '        if app == "Linux Apps", let openLinuxApps {', '''
        if app == "Windows Apps", let openWindowsApps {
            showingAI = false
            showLauncher = false
            showSwitchSheet = false
            handTracking.stop()
            openWindowsApps()
            return
        }
        if app == "Linux Apps", let openLinuxApps {''')
s = once(s, '        if app == "Linux Apps" { return "terminal.fill" }',
             '        if app == "Linux Apps" { return "terminal.fill" }\n        if app == "Windows Apps" { return "square.grid.2x2.fill" }')
desktop.write_text(s)
manager = runner / "app/LinuxRunner/ManagerView.swift"
s = manager.read_text()
s = once(s, "    @State private var showLinuxApps = false",
         "    @State private var showLinuxApps = false\n    @State private var showWindowsApps = false\n    @State private var windowsProblem: String?")
s = once(s, "                    showLinuxApps = true",
              """                    if ThompsonsWindowsBridge.busy() { windowsProblem = "Close the active Windows program before opening Linux Apps." }
                    else { showLinuxApps = true }""")
s = once(s, "            .fullScreenCover(isPresented: $showLinuxApps)", """
            .environment(\\.thompsonsOpenWindowsApps, {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    showWindowsApps = true
                }
            })
            .fullScreenCover(isPresented: $showWindowsApps) {
                ThompsonsWindowsPanel(close: { showWindowsApps = false })
                    .interactiveDismissDisabled()
            }
            .alert("Runtime in use", isPresented: Binding(get: { windowsProblem != nil }, set: { if !$0 { windowsProblem = nil } })) {
                Button("OK") { windowsProblem = nil }
            } message: { Text(windowsProblem ?? "") }
            .fullScreenCover(isPresented: $showLinuxApps)""")
s = once(s, "if phase == .background && lockEnabled { showLinuxApps = false }",
         "if phase == .background && lockEnabled { showLinuxApps = false; showWindowsApps = false }")
s += r'''

// The file is a bundled and signed iOS framework, not downloaded code. Keep
// its handle for the lifetime of the app. Do not unload a running runtime.
@MainActor private enum ThompsonsWindowsBridge {
    typealias Create = @convention(c) () -> UnsafeMutableRawPointer?
    typealias Busy = @convention(c) () -> Int32
    static var library: UnsafeMutableRawPointer?
    static var busyFunction: Busy?
    static var createFunction: Create?
    static func busy() -> Bool { busyFunction?() != 0 && busyFunction != nil }
    static func loadController() throws -> UIViewController {
        if library == nil {
            guard let file = Bundle.main.privateFrameworksURL?.appendingPathComponent("MadeiraRuntime.framework/MadeiraRuntime"),
                  FileManager.default.fileExists(atPath: file.path) else {
                throw NSError(domain: "ThompsonsWindows", code: 1, userInfo: [NSLocalizedDescriptionKey: "The bundled Windows runtime is missing."])
            }
            guard let handle = dlopen(file.path, RTLD_NOW | RTLD_LOCAL) else {
                let reason = dlerror().map { String(cString: $0) } ?? "Unknown dynamic loader error"
                throw NSError(domain: "ThompsonsWindows", code: 2, userInfo: [NSLocalizedDescriptionKey: reason])
            }
            library = handle
            guard let create = dlsym(handle, "thompsons_windows_controller"),
                  let busy = dlsym(handle, "thompsons_windows_busy") else {
                throw NSError(domain: "ThompsonsWindows", code: 3, userInfo: [NSLocalizedDescriptionKey: "Runtime entry points are not available."])
            }
            createFunction = unsafeBitCast(create, to: Create.self)
            busyFunction = unsafeBitCast(busy, to: Busy.self)
        }
        guard let pointer = createFunction?() else {
            throw NSError(domain: "ThompsonsWindows", code: 4, userInfo: [NSLocalizedDescriptionKey: "Windows Apps could not initialise."])
        }
        return Unmanaged<UIViewController>.fromOpaque(pointer).takeRetainedValue()
    }
}
private struct ThompsonsWindowsControllerView: UIViewControllerRepresentable {
    let controller: UIViewController
    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}
private struct ThompsonsWindowsPanel: View {
    let close: () -> Void
    @State private var controller: UIViewController?
    @State private var problem: String?
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    if ThompsonsWindowsBridge.busy() { problem = "Quit the active Windows program before returning to the desktop." }
                    else { close() }
                } label: { Label("Thompsons OS", systemImage: "chevron.left") }
                Spacer()
                Text("Windows Apps").font(.headline)
            }.padding()
            Divider()
            if let problem {
                Text(problem).font(.caption).foregroundStyle(.red).padding()
            }
            if let controller {
                ThompsonsWindowsControllerView(controller: controller)
            } else if problem == nil {
                ProgressView("Preparing Windows runtime…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer()
            }
        }.task {
            guard controller == nil else { return }
            do { controller = try ThompsonsWindowsBridge.loadController() }
            catch { problem = error.localizedDescription }
        }
    }
}
'''
manager.write_text(s)
info = runner / "app/Info.plist"
p = plistlib.loads(info.read_bytes())
p.setdefault("NSBluetoothAlwaysUsageDescription", "Windows Apps reads compatible optional Bluetooth input devices.")
p.setdefault("NSLocalNetworkUsageDescription", "Windows Apps uses local network when you explicitly choose network-related features.")
p["LSApplicationQueriesSchemes"] = sorted(set(p.get("LSApplicationQueriesSchemes", [])) | {"stikjit", "stikdebug"})
info.write_bytes(plistlib.dumps(p))
build = runner / "scripts/build-ipa.sh"
s = build.read_text()
a = '    test -d "$app" || { echo "Missing archived app: $app" >&2; exit 1; }'
s = once(s, a, a + '\n    test -d "$THOMPSONS_WINDOWS_PAYLOAD"\n    python3 "$THOMPSONS_UNIFIED_PROJECT/UnifiedApps/install-payload.py" "$THOMPSONS_WINDOWS_PAYLOAD" "$app"\n')
a = "    plistlib.dump({} if sys.argv[3] == 'YES' else {'com.apple.security.application-groups': ['group.' + sys.argv[2]]}, out)"
assert s.count(a) == 2, "Expected both ad-hoc signature and entitlement sidecar anchors"
s = s.replace(a, """    ent = {} if sys.argv[3] == 'YES' else {'com.apple.security.application-groups': ['group.' + sys.argv[2]]}
    # Same requested debug/JIT entitlements as the upstream Windows app.
    # The user's existing signer and provisioning still determine availability.
    ent.update({'com.apple.security.cs.allow-jit': True, 'get-task-allow': True,
                'com.apple.developer.kernel.extended-virtual-addressing': True,
                'com.apple.developer.kernel.increased-memory-limit': True})
    plistlib.dump(ent, out)""")
build.write_text(s)
print("Added Windows Apps to the unchanged Linux+AI app identity.")
