#!/usr/bin/env python3
"""Thompsons Windows edition, based on Madeira v0.3.31.
Reuse the working desktop, with the real Wine/FEX app launcher as the Windows
Apps entry. Keep the original native app lifecycle. No Windows VM.
"""
import pathlib, plistlib, re, sys

repo = pathlib.Path(sys.argv[1]).resolve()
engine = pathlib.Path(sys.argv[2]).resolve()
app = engine / "app/Madeira"

def once(s, old, new):
    if s.count(old) != 1:
        raise RuntimeError(f"Changed or ambiguous integration anchor: {old[:120]!r} ({s.count(old)})")
    return s.replace(old, new, 1)

desktop = (repo / "ThompsonsOS/ThompsonsOSApp.swift").read_text()
desktop = once(desktop, """@main
struct ThompsonsOSApp: App {
    var body: some Scene {
        WindowGroup {
            ProtectedDesktop()
                .preferredColorScheme(.dark)
        }
    }
}
""", "")
desktop = desktop.replace("LinuxRunner", "Madeira").replace("Linux Apps", "Windows Apps").replace("Linux app.", "Windows app.").replace("ThompsonsLinuxApps", "ThompsonsWindowsApps").replace("thompsonsOpenLinuxApps", "thompsonsOpenWindowsApps").replace("openLinuxApps", "openWindowsApps")
desktop = once(desktop, 'if app == "Windows Apps" { return "terminal.fill" }', 'if app == "Windows Apps" { return "square.grid.2x2.fill" }')
desktop = once(desktop, "This is a native iOS app. It does not run Debian or Linux, and the terminal is a safe command simulator.", "Windows Apps uses the open-source Madeira runtime (Wine and FEX). Compatible Windows programs run locally with JIT; no Windows installation is needed. The Thompsons terminal is a command simulator.")
# Prevent top-level symbols in the desktop from shadowing Madeira implementations.
names = re.findall(r"^(?:private |fileprivate |final |public |internal )*(?:struct|class|enum|actor|protocol)\s+(\w+)", desktop, re.M)
rename = {name: "TOSEdition" + name for name in names if not name.startswith("Thompsons")}
rename["fileSizeDescription"] = "thompsonsFileSizeDescription"
desktop = re.sub(r"\b(?:" + "|".join(re.escape(x) for x in sorted(rename, key=len, reverse=True)) + r")\b", lambda m: rename[m.group()], desktop)
(app / "ThompsonsDesktop.swift").write_text("// Thompsons OS Windows edition integration, 2026-12-30.\n" + desktop)

project = engine / "app/Madeira.xcodeproj/project.pbxproj"
p = project.read_text()
build_id = "E6C0DE000000000000000001"
ref_id = "E6C0DE000000000000000002"
assert build_id not in p and ref_id not in p
anchor = '\t\tA1000001 /* MadeiraApp.swift in Sources */ = {isa = PBXBuildFile; fileRef = A2000001 /* MadeiraApp.swift */; };'
p = once(p, anchor, anchor + f"\n\t\t{build_id} /* ThompsonsDesktop.swift in Sources */ = {{isa = PBXBuildFile; fileRef = {ref_id}; }};")
anchor = '\t\tA2000001 /* MadeiraApp.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = MadeiraApp.swift; sourceTree = "<group>"; };'
p = once(p, anchor, anchor + f'\n\t\t{ref_id} /* ThompsonsDesktop.swift */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ThompsonsDesktop.swift; sourceTree = "<group>"; }};')
anchor = '\t\t\t\tA2000001 /* MadeiraApp.swift */,'
p = once(p, anchor, anchor + f"\n\t\t\t\t{ref_id} /* ThompsonsDesktop.swift */,")
anchor = '\t\t\t\tA1000001 /* MadeiraApp.swift in Sources */,'
p = once(p, anchor, anchor + f"\n\t\t\t\t{build_id} /* ThompsonsDesktop.swift in Sources */,")
assert p.count("MADEIRA_BUNDLE_IDENTIFIER = com.willfaust.madeora;") == 2
p = p.replace("MADEIRA_BUNDLE_IDENTIFIER = com.willfaust.madeora;", "MADEIRA_BUNDLE_IDENTIFIER = com.thompsons.os.windows;")
# The optional integrated VPN needs a paid certificate. Use only the external
# debugger/JIT method supported by the user's existing Flek signing workflow.
p = once(p, "\t\t\t\tC1000003 /* MadeiraTunnel.appex in Embed Foundation Extensions */,\n", "")
p = once(p, "\t\t\t\tC3000011 /* PBXTargetDependency */,\n", "")
project.write_text(p)
entitlements = app / "Madeira.entitlements"
e = plistlib.loads(entitlements.read_bytes())
e.pop("com.apple.developer.networking.networkextension", None)
entitlements.write_bytes(plistlib.dumps(e))

entry = app / "MadeiraApp.swift"
s = entry.read_text()
s = once(s, "            ContentView()\n", "            ThompsonsWindowsRoot()\n")
# Do not start automatic outbound diagnostics, log delivery, or store sign-in
# from the Thompsons desktop; retain local logging and native runtime setup.
for token in (
    "LogOutbox.shared.start()", "CrashReports.start()", "GetHelpUpload.resendLate()",
    "SharedConfigs.refresh()", "RemoteRecs.refresh()", "RemoteWorked.refresh()",
    "RemoteRunStatus.refresh()", "DiscordLink.shared.renewIfDue()", "KillList.refresh()",
    "if LibraryGridArm.enabled, SteamOwnedLibrary.enabled { SteamOwnedLibrary.shared.start() }",
    "if SigningRefresh.enabled { SigningAccountStore.takeIn() } else if MadeiraConfig.flag(\"MADEIRA_HELP_SIGNING_TIDY\") { SigningAccountStore.discardHandoff() }",
    "DockStartProgram.eacOfflineEnabled = { MadeiraConfig.flag(\"MADEIRA_DOCK_START_EAC_OFFLINE\") }",
    "DockStartProgram.eacEntryEnabled = { MadeiraConfig.flag(\"MADEIRA_DOCK_EAC_ENTRY\") }",
):
    lines = s.splitlines(keepends=True)
    found = [l for l in lines if l.strip().startswith(token)]
    if len(found) != 1:
        raise RuntimeError(f"Upstream startup anchor changed: {token}")
    s = once(s, found[0], "                    // Disabled in Thompsons Windows edition: optional upstream startup action.\n")
s += r'''

// The independent Windows edition shares the desktop design, not the Linux
// installation or process. The runtime is the upstream native library.
private struct ThompsonsWindowsRoot: View {
    @State private var showingWindows = false
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("osLock") private var lockEnabled = false

    var body: some View {
        ThompsonsDesktopEntry()
            .environment(\.thompsonsOpenWindowsApps, {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    showingWindows = true
                }
            })
            .fullScreenCover(isPresented: $showingWindows) {
                VStack(spacing: 0) {
                    HStack {
                        Button {
                            showingWindows = false
                        } label: {
                            Label("Thompsons OS", systemImage: "chevron.left")
                        }
                        Spacer()
                        Text("Windows Apps").font(.headline)
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    Divider()
                    ContentView()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background && lockEnabled { showingWindows = false }
            }
    }
}
'''
entry.write_text(s)

info = app / "Info.plist"
p = plistlib.loads(info.read_bytes())
desktop_info = plistlib.loads((repo / "ThompsonsOS/Info.plist").read_bytes())
p["CFBundleDisplayName"] = "Thompsons Windows"
for k, v in desktop_info.items():
    if k.startswith("NS") and k.endswith("UsageDescription"):
        p[k] = str(p[k]) + " " + str(v) if k in p and p[k] != v else v
info.write_bytes(plistlib.dumps(p))

pack = engine / "tools/build/package-ipa.sh"
p = pack.read_text()
anchor = '[[ -d "$APP" ]] || { echo "ERROR: xcodebuild succeeded but Madeira.app is missing" >&2; exit 1; }'
p = once(p, anchor, anchor + '\nif [[ -n ${THOMPSONS_WALLPAPERS:-} ]]; then mkdir -p "$APP/Wallpapers"; cp "$THOMPSONS_WALLPAPERS"/*.jpg "$APP/Wallpapers/"; fi')
pack.write_text(p)
print("Integrated Windows Apps into the separate Thompsons desktop; Madeira runtime kept.")
