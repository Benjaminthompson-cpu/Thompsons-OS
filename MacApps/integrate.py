#!/usr/bin/env python3
"""Add optional Mac Apps to the existing native Linux/Windows/AI host."""
import pathlib, sys
repo, runner = map(pathlib.Path, sys.argv[1:])
def once(s,a,b):
    if s.count(a)!=1: raise RuntimeError("Changed anchor: "+a[:120])
    return s.replace(a,b,1)
desktop=runner/"app/LinuxRunner/ThompsonsDesktop.swift"
s=desktop.read_text()
s=once(s,"struct DesktopView: View {",r"""
private struct ThompsonsMacAppsActionKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}
extension EnvironmentValues {
    var thompsonsOpenMacApps: (() -> Void)? {
        get { self[ThompsonsMacAppsActionKey.self] }
        set { self[ThompsonsMacAppsActionKey.self] = newValue }
    }
}
struct DesktopView: View {""")
s=once(s,r"    @Environment(\.thompsonsOpenWindowsApps) private var openWindowsApps",r"""    @Environment(\.thompsonsOpenWindowsApps) private var openWindowsApps
    @Environment(\.thompsonsOpenMacApps) private var openMacApps""")
s=once(s,'"Linux Apps", "Windows Apps", "Store"','"Linux Apps", "Windows Apps", "Mac Apps", "Store"')
s=once(s,'&& ($0 != "Windows Apps" || openWindowsApps != nil) }','&& ($0 != "Windows Apps" || openWindowsApps != nil) && ($0 != "Mac Apps" || openMacApps != nil) }')
s=s.replace('&& $0 != "Windows Apps"', '&& $0 != "Windows Apps" && $0 != "Mac Apps"')
s=once(s,'        if app == "Windows Apps", let openWindowsApps {',r'''
        if app == "Mac Apps", let openMacApps {
            showingAI = false
            showLauncher = false
            showSwitchSheet = false
            handTracking.stop()
            openMacApps()
            return
        }
        if app == "Windows Apps", let openWindowsApps {''')
s=once(s,'        if app == "Windows Apps" { return "square.grid.2x2.fill" }',
        '        if app == "Windows Apps" { return "square.grid.2x2.fill" }\n        if app == "Mac Apps" { return "apple.logo" }')
desktop.write_text(s)
manager=runner/"app/LinuxRunner/ManagerView.swift"
s=manager.read_text()
s=once(s,'        UIHostingController(rootView: ThompsonsCombinedRoot(terminal: terminal))',
        '        ThompsonsMacBridge.prepareRequestedSession()\n        return UIHostingController(rootView: ThompsonsCombinedRoot(terminal: terminal))')
s=once(s,'    @State private var windowsProblem: String?',
        '    @State private var windowsProblem: String?\n    @State private var macPrompt = false')
s=once(s,'                    if ThompsonsWindowsBridge.busy() { windowsProblem = "Close the active Windows program before opening Linux Apps." }',
        '                    if ThompsonsMacBridge.exclusive { windowsProblem = "Restart Thompson OS with your normal JIT script before using Linux Apps." }\n                    else if ThompsonsWindowsBridge.busy() { windowsProblem = "Close the active Windows program before opening Linux Apps." }')
s=once(s,'                    showWindowsApps = true',
        '                    if ThompsonsMacBridge.exclusive { windowsProblem = "Restart Thompson OS with the Madeira JIT script before opening Windows Apps." }\n                    else { showWindowsApps = true }')
s=once(s,r'            .fullScreenCover(isPresented: $showWindowsApps) {',r'''
            .environment(\.thompsonsOpenMacApps, {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    if ThompsonsMacBridge.exclusive && ThompsonsMacBridge.ready {
                        if let problem = ThompsonsMacBridge.open() { windowsProblem = problem }
                    } else { macPrompt = true }
                }
            })
            .confirmationDialog("Mac Apps (experimental)", isPresented: $macPrompt, titleVisibility: .visible) {
                Button("Prepare Mac Apps on next launch") { ThompsonsMacBridge.requestNextSession() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Save your work and close Thompson OS after choosing Prepare. In FlekDeck set Launch with JIT to Universal and reopen Thompson OS, then tap Mac Apps. This reserves memory for Mac Apps only; restart with the normal script for Linux or Windows. Run only Mac apps you trust and legally own. A Mac program can end this app session.")
            }
            .fullScreenCover(isPresented: $showWindowsApps) {''')
s+=r'''
// Tolkara's guest is a one-shot process-wide runtime. A cold, explicitly
// requested Mac session avoids sharing its JIT arena with Wine/Linux.
@MainActor private enum ThompsonsMacBridge {
    private static let key = "thompsons.mac.prepareNextSession"
    private static var checked = false
    private static var library: UnsafeMutableRawPointer?
    typealias Prepare = @convention(c) () -> Int32
    typealias Open = @convention(c) (UnsafeMutableRawPointer?) -> Int32
    private static var openFunction: Open?
    private(set) static var exclusive = false
    private(set) static var ready = false
    static func requestNextSession() { UserDefaults.standard.set(true, forKey: key) }
    static func prepareRequestedSession() {
        guard !checked else { return }
        checked = true
        guard UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.removeObject(forKey: key)
        exclusive = true
        guard let path = Bundle.main.privateFrameworksURL?.appendingPathComponent("TolkaraRuntime.framework/TolkaraRuntime"),
              let handle = dlopen(path.path, RTLD_NOW | RTLD_GLOBAL) else { return }
        library = handle
        guard let prepare = dlsym(handle, "thompsons_mac_prepare"),
              let open = dlsym(handle, "thompsons_mac_open") else { return }
        openFunction = unsafeBitCast(open, to: Open.self)
        ready = unsafeBitCast(prepare, to: Prepare.self)() == 1
    }
    static func open() -> String? {
        guard ready, let openFunction else { return "Mac Apps needs a prepared Universal JIT session." }
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
              let window = scene.windows.first(where: { $0.isKeyWindow }) else { return "No active app window." }
        let result = openFunction(Unmanaged.passUnretained(window).toOpaque())
        return result == 1 ? nil : "Mac Apps could not open (\(result)). Restart Thompsons OS before trying again."
    }
}
'''
manager.write_text(s)
build=runner/"scripts/build-ipa.sh"
s=build.read_text()
s=once(s,'    python3 "$THOMPSONS_UNIFIED_PROJECT/UnifiedApps/install-payload.py" "$THOMPSONS_WINDOWS_PAYLOAD" "$app"',
        '    python3 "$THOMPSONS_UNIFIED_PROJECT/UnifiedApps/install-payload.py" "$THOMPSONS_WINDOWS_PAYLOAD" "$app"\n    python3 "$THOMPSONS_UNIFIED_PROJECT/UnifiedApps/install-payload.py" "$THOMPSONS_MAC_PAYLOAD" "$app"\n    codesign --verify --strict "$app/Frameworks/TolkaraRuntime.framework"')
build.write_text(s)
print("Added Mac Apps entry and isolated cold-start session to Thompson OS.")
