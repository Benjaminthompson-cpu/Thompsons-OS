#!/bin/bash
set -euo pipefail
root=$1
out=$2
source_dir=$3
repo=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
test "$(git rev-parse HEAD)" = 55721c1734569bc62e3b8f7544a225646cc7f4d9
python3 "$repo/MacApps/prepare-tolkara.py" "$root"
export TOLKARA_MODE=external-jit
tools/generate.sh
xcodebuild -project Tolkara.xcodeproj -target TolkaraDiagnostics -configuration Release \
    -sdk iphoneos -arch arm64 SYMROOT="$root/build/embedded" \
    NATIVE_GUEST_SHIMS=GENERIC TOLKARA_MODE=external-jit TOLKARA_SYSTEM_ROOTS=PUBLIC \
    MACH_O_TYPE=mh_dylib LD_DYLIB_INSTALL_NAME='@rpath/TolkaraRuntime.framework/TolkaraRuntime' \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build 2>&1 | tee "$RUNNER_TEMP/tolkara-runtime.log"
app="$root/build/embedded/Release-iphoneos/TolkaraDiagnostics.app"
bin="$app/TolkaraDiagnostics"
test -f "$bin"
xcrun otool -hv "$bin" | grep DYLIB
xcrun nm -gU "$bin" > "$RUNNER_TEMP/tolkara-exports.txt"
grep -q '_thompsons_mac_prepare' "$RUNNER_TEMP/tolkara-exports.txt"
grep -q '_thompsons_mac_open' "$RUNNER_TEMP/tolkara-exports.txt"
mkdir -p "$out/Frameworks/TolkaraRuntime.framework" "$source_dir"
fw="$out/Frameworks/TolkaraRuntime.framework"
cp "$bin" "$fw/TolkaraRuntime"
python3 - "$fw/Info.plist" <<'PY'
import plistlib,sys
with open(sys.argv[1],"wb") as f:
    plistlib.dump({"CFBundleIdentifier":"com.thompsons.os.TolkaraRuntime","CFBundleName":"TolkaraRuntime","CFBundleExecutable":"TolkaraRuntime","CFBundlePackageType":"FMWK","CFBundleVersion":"1","CFBundleShortVersionString":"0.3.2","MinimumOSVersion":"17.0","CFBundleSupportedPlatforms":["iPhoneOS"]},f)
PY
# Only upstream's own adapters and profiles, never third-party guest executables.
for dylib in "$app"/Frameworks/*.dylib; do
    test -f "$dylib"
    cp "$dylib" "$out/Frameworks/"
    codesign --force --sign - --timestamp=none "$out/Frameworks/$(basename "$dylib")"
done
test -f "$out/Frameworks/libAKSupport.dylib"
ditto "$app/Guest" "$out/Guest"
test ! -e "$out/Guest/OriginalExecutable.bin"
test ! -e "$out/Guest/manifest.json"
cp "$app/CompatibilityRootCertificates.plist" "$out/"
cp LICENSE "$out/Tolkara-LICENSE.txt"
codesign --force --sign - --timestamp=none "$fw"
codesign --verify --strict "$fw"
git archive HEAD | gzip > "$source_dir/Tolkara-0.3.2-source.tar.gz"
git diff --binary > "$source_dir/Tolkara-embedded.patch"
cp LICENSE NOTICE.md "$source_dir/"
# Produce a real small Mac test executable built from the upstream MIT sample.
# This is a separate importable artifact, not loaded automatically or embedded.
xcrun --sdk macosx clang -fobjc-arc -arch arm64 -O1 -mmacosx-version-min=14.0 \
   -Wl,-no_fixup_chains -o "$source_dir/TestGuest" testguest/main.m \
   -framework Cocoa -framework Metal -framework QuartzCore
