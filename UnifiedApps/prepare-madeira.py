#!/usr/bin/env python3
"""Convert the already-built Madeira app target to a loadable native runtime.

The original app build supplies exactly the verified runtime assets. The
second build exports a native UIKit controller from the same compiled source,
not an executable launched as a second app.
"""
import pathlib, re, sys
root = pathlib.Path(sys.argv[1])
entry = root / "app/Madeira/MadeiraApp.swift"
s = entry.read_text()
def once(value, old, new):
    if value.count(old) != 1: raise RuntimeError("Changed anchor: " + old[:90])
    return value.replace(old, new, 1)
s = once(s, "@main\nstruct MadeiraApp: App", "struct MadeiraApp: App")
s += r'''

// Public C ABI for the signed, bundled runtime framework. The Linux host owns
// UIApplication. Initialise only when the user selects Windows Apps.
@MainActor private enum ThompsonsRuntimeEntry {
    static var prepared = false
    static func prepare() {
        guard !prepared else { return }
        prepared = true
        TestDefaults.apply()
        TestDefaults.logFixes()
        DockStartProgram.paradoxEnabled = { MadeiraConfig.flag("MADEIRA_DOCK_START_PARADOX") }
        DockStartProgram.helperEnabled = { MadeiraConfig.flag("MADEIRA_DOCK_START_HELPER") }
        StockApple.stage3Start()
        _ = ResolutionChoices.screen
        ResolutionChoices.noteShape()
        DisplayGeometryMonitor.shared.start()
        ProfileUnification.run()
        GamepadInput.shared.start()
        HardwareInput.shared.start()
    }
}
@_cdecl("thompsons_windows_controller")
@MainActor public func thompsons_windows_controller() -> UnsafeMutableRawPointer? {
    ThompsonsRuntimeEntry.prepare()
    let view = ContentView()
        .background(InteractionFrameRateInstaller())
        .modifier(ClaimGamepadEvents())
        .modifier(FoldableFillsWindow())
    let controller = UIHostingController(rootView: view)
    return Unmanaged.passRetained(controller as UIViewController).toOpaque()
}
@_cdecl("thompsons_windows_busy")
public func thompsons_windows_busy() -> Int32 {
    return wine_process_is_running() != 0 || wineserver_is_running() != 0 ? 1 : 0
}
'''
entry.write_text(s)
project = root / "app/Madeira.xcodeproj/project.pbxproj"
p = project.read_text()
start = p.index("\t\tA5000001 /* Madeira */ = {")
end = p.index("\n\t\t};", start) + len("\n\t\t};")
target = p[start:end]
for line in (
    "\t\t\t\tB3000003 /* Embed JIT Helper */,\n",
    "\t\t\t\tB3000007 /* Embed StikJIT */,\n",
    "\t\t\t\t36C67A194E1AE021D3C5121B /* Embed Foundation Extensions */,\n",
):
    target = once(target, line, "")
target, count = re.subn(r"dependencies = \([\s\S]*?\);", "dependencies = ();", target)
assert count == 1, count
p = p[:start]+target+p[end:]
project.write_text(p)
print("Prepared a native dylib entry point, no second application lifecycle.")

# Insert the Windows-first workspace into the pinned ContentView compilation
# unit, preserving its real session body and launcher callbacks.
content_path = root / "app/Madeira/ContentView.swift"
content = content_path.read_text()
old = '''                    LibraryView(play: { playFromLibrary($0) }, enableJIT: enableJIT,
                                startDock: { startDock($0, compactPool: $1) })'''
new = '''                    ThompsonsWindowsHome(play: { playFromLibrary($0) }, enableJIT: enableJIT,
                                        advanced: { AnyView(LibraryView(play: { playFromLibrary($0) }, enableJIT: enableJIT,
                                            startDock: { startDock($0, compactPool: $1) })) })'''
content = once(content, old, new)
content = once(content, '.navigationTitle("Madeira")', '.navigationTitle("Thompsons Windows")')
workspace_source = pathlib.Path(__file__).with_name("ThompsonsWindowsHome.swift").read_text()
content_path.write_text(content + "\n" + workspace_source)
print("Installed real Windows workspace, Wine desktop, app store and EXE import.")
