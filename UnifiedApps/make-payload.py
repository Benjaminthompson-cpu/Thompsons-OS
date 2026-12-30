#!/usr/bin/env python3
"""Package the verified runtime assets and the native framework for in-app use."""
import pathlib, plistlib, shutil, subprocess, sys
src = pathlib.Path(sys.argv[1]); binary = pathlib.Path(sys.argv[2]); dest = pathlib.Path(sys.argv[3])
dest.mkdir(parents=True, exist_ok=True)
skip = {"Madeira", "Info.plist", "PkgInfo", "Assets.car", "_CodeSignature", "embedded.mobileprovision", "PlugIns", "Wallpapers", "SC_Info", "LaunchScreen.storyboardc"}
for item in src.iterdir():
    if item.name in skip or item.name.startswith("AppIcon"): continue
    target = dest / item.name
    if item.is_dir(): shutil.copytree(item, target, symlinks=True)
    elif item.is_file(): shutil.copy2(item, target)
fw = dest / "Frameworks/MadeiraRuntime.framework"
fw.mkdir(parents=True)
out = fw / "MadeiraRuntime"
shutil.copy2(binary, out)
out.chmod(0o755)
p = {"CFBundleDevelopmentRegion":"en","CFBundleExecutable":"MadeiraRuntime","CFBundleIdentifier":"com.thompsons.os.MadeiraRuntime","CFBundleInfoDictionaryVersion":"6.0","CFBundleName":"MadeiraRuntime","CFBundlePackageType":"FMWK","CFBundleShortVersionString":"0.3.31","CFBundleVersion":"1","CFBundleSupportedPlatforms":["iPhoneOS"],"MinimumOSVersion":"18.0"}
(fw/"Info.plist").write_bytes(plistlib.dumps(p))
subprocess.run(["xcrun","install_name_tool","-id","@rpath/MadeiraRuntime.framework/MadeiraRuntime",str(out)],check=True)
subprocess.run(["codesign","--force","--sign","-","--timestamp=none",str(fw)],check=True)
subprocess.run(["codesign","--verify","--strict",str(fw)],check=True)
for req in ["arm64ec-windows/ntdll.dll","arm64ec-windows/xtajit64.dll","prefix-template.tar.gz"]:
    assert (dest/req).is_file(), req
assert any((dest/"i386-windows").glob("*.dll"))
assert not (dest/"PlugIns").exists()
print("Packaged native runtime dylib and verified Windows resources; no separate app or extension.")
