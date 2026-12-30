#!/usr/bin/env python3
"""Integrate the existing desktop into the pinned LinuxRunner iOS host.

No QEMU system VM or external app URL is used for Linux Apps. LinuxRunner's
unmodified runtime, setup, package manager and app launching UI stay in-process.
"""
import pathlib
import plistlib
import sys

repo = pathlib.Path(sys.argv[1]).resolve()
runner = pathlib.Path(sys.argv[2]).resolve()

def replace_once(s, old, new):
    if s.count(old) != 1:
        raise RuntimeError(f"Upstream integration anchor changed: {old[:100]!r}")
    return s.replace(old, new, 1)

# UIKit's existing application delegate and scene delegate must own startup.
# Only the SwiftUI @main entry point is removed from the copied desktop file.
desktop = (repo / "ThompsonsOS/ThompsonsOSApp.swift").read_text()
main_entry = """@main
struct ThompsonsOSApp: App {
    var body: some Scene {
        WindowGroup {
            ProtectedDesktop()
                .preferredColorScheme(.dark)
        }
    }
}
"""
desktop = replace_once(desktop, main_entry, "")
assert "ThompsonsDesktopEntry" in desktop and "thompsonsOpenLinuxApps" in desktop
dest = runner / "app/LinuxRunner/ThompsonsDesktop.swift"
dest.write_text(desktop)

# Add the separate Swift source to the exact native LinuxRunner target, not
# the unrelated legacy iSH targets.
project = runner / "iSH.xcodeproj/project.pbxproj"
s = project.read_text()
build_id = "E6C0DE000000000000000001"
ref_id = "E6C0DE000000000000000002"
assert build_id not in s and ref_id not in s
anchor = "\t\t1A1100000000000000000002 /* ManagerView.swift in Sources */ = {isa = PBXBuildFile; fileRef = 1A1200000000000000000002; };"
s = replace_once(s, anchor, anchor + f"\n\t\t{build_id} /* ThompsonsDesktop.swift in Sources */ = {{isa = PBXBuildFile; fileRef = {ref_id}; }};")
anchor = "\t\t1A1200000000000000000002 /* ManagerView.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = app/LinuxRunner/ManagerView.swift; sourceTree = SOURCE_ROOT; };"
s = replace_once(s, anchor, anchor + f"\n\t\t{ref_id} /* ThompsonsDesktop.swift */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = app/LinuxRunner/ThompsonsDesktop.swift; sourceTree = SOURCE_ROOT; }};")
anchor = "\t\t\t\t1A1200000000000000000002 /* ManagerView.swift */,"
s = replace_once(s, anchor, anchor + f"\n\t\t\t\t{ref_id} /* ThompsonsDesktop.swift */,")
anchor = "\t\t\t\t1A1100000000000000000002 /* ManagerView.swift in Sources */,"
s = replace_once(s, anchor, anchor + f"\n\t\t\t\t{build_id} /* ThompsonsDesktop.swift in Sources */,")
project.write_text(s)

# Preserve the upstream SceneDelegate, initialization, guest runtime, and
# terminal. The Linux Apps icon presents the actual native ManagerView.
manager = runner / "app/LinuxRunner/ManagerView.swift"
s = manager.read_text()
s = replace_once(s, "UIHostingController(rootView: ManagerView(terminal: terminal))",
                 "UIHostingController(rootView: ThompsonsCombinedRoot(terminal: terminal))")
s += """

// Thompsons OS is the host workspace; LinuxRunner remains the real app runtime.
private struct ThompsonsCombinedRoot: View {
    let terminal: TerminalViewController
    @Environment(\\.scenePhase) private var scenePhase
    @AppStorage("osLock") private var lockEnabled = false
    @State private var showLinuxApps = false

    var body: some View {
        ThompsonsDesktopEntry()
            .environment(\\.thompsonsOpenLinuxApps, {
                // Let the desktop's app-switcher sheet finish dismissing first.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    showLinuxApps = true
                }
            })
            .fullScreenCover(isPresented: $showLinuxApps) {
                VStack(spacing: 0) {
                    HStack {
                        Button {
                            showLinuxApps = false
                        } label: {
                            Label("Thompsons OS", systemImage: "chevron.left")
                        }
                        Spacer()
                        Text("Linux Apps").font(.headline)
                    }
                    .padding()
                    Divider()
                    ManagerView(terminal: terminal)
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background && lockEnabled { showLinuxApps = false }
            }
    }
}
"""
manager.write_text(s)

# The desktop uses iOS 17 SwiftUI APIs. Preserve LinuxRunner's permissions and
# merge the extra permission strings needed by Thompsons OS.
info = runner / "app/Info.plist"
with info.open("rb") as f:
    plist = plistlib.load(f)
with (repo / "ThompsonsOS/Info.plist").open("rb") as f:
    desktop_info = plistlib.load(f)
for key, value in desktop_info.items():
    if not key.startswith("NS") or not key.endswith("UsageDescription"):
        continue
    if key in plist and plist[key] != value:
        plist[key] = str(plist[key]) + " " + value
    else:
        plist[key] = value
with info.open("wb") as f:
    plistlib.dump(plist, f)

# The stock packaging script is kept, including signature/ZIP validation.
# Keep the executable name expected by its verifier; set the display name.
build = runner / "scripts/build-ipa.sh"
s = build.read_text()
s = replace_once(s, "IPHONEOS_DEPLOYMENT_TARGET=15.0", "IPHONEOS_DEPLOYMENT_TARGET=17.0")
s = replace_once(s, '"ROOT_BUNDLE_IDENTIFIER=${BUNDLE_ID:-dev.linuxrunner.app}")',
                 '"ROOT_BUNDLE_IDENTIFIER=${BUNDLE_ID:-dev.linuxrunner.app}" "LINUXRUNNER_DISPLAY_NAME=Thompsons OS")')
anchor = '    test -d "$app" || { echo "Missing archived app: $app" >&2; exit 1; }'
s = replace_once(s, anchor, anchor + '\n    if [[ -n ${THOMPSONS_WALLPAPERS:-} ]]; then mkdir -p "$app/Wallpapers"; cp "$THOMPSONS_WALLPAPERS"/*.jpg "$app/Wallpapers/"; fi')
build.write_text(s)

pairing = runner / "scripts/build-lr-pairing.sh"
s = pairing.read_text()
s = replace_once(s, '"$cargo" build --release --target', '"$cargo" build --locked --release --target')
pairing.write_text(s)
print("Integrated desktop, real ARM64 userspace runtime, and Linux Apps launcher.")
