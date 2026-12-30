#!/bin/bash
# Assemble only the native shared-library dependency closure, not the UTM app.
set -euo pipefail
APP="${1:?app bundle required}"
WORK="${2:?working directory required}"
mkdir -p "$WORK" "$APP/Frameworks" "$APP/qemu" "$APP/Phase6Notices"
UTM_URL=https://github.com/utmapp/UTM/releases/download/v4.6.5/UTM-SE.ipa
QEMU_SOURCE=https://github.com/utmapp/qemu/releases/download/v9.1.2-utm/qemu-9.1.2-utm.tar.xz
UTM_SOURCE=https://github.com/utmapp/UTM/archive/refs/tags/v4.6.5.tar.gz
curl --fail --location --retry 3 --max-time 600 "$UTM_URL" -o "$WORK/upstream.ipa"
printf '%s  %s\n' '3c2161d9ba15d716aa98d6ef87e5d5c4c4378f22d84766f05c1f74d01d850cb0' "$WORK/upstream.ipa" | shasum -a 256 -c -
test "$(wc -c < "$WORK/upstream.ipa" | tr -d ' ')" = 216524247
unzip -tq "$WORK/upstream.ipa"
shasum -a 256 "$WORK/upstream.ipa" | tee "$APP/Phase6Notices/upstream-sha256.txt"
unzip -q "$WORK/upstream.ipa" 'Payload/UTM SE.app/Frameworks/*' -d "$WORK"
SOURCE="$WORK/Payload/UTM SE.app/Frameworks"
export SOURCE APP
python3 - <<'PY'
import os, pathlib, re, shutil, subprocess
source = pathlib.Path(os.environ["SOURCE"])
target = pathlib.Path(os.environ["APP"]) / "Frameworks"
pending = ["qemu-aarch64-softmmu"]
seen = set()
while pending:
    name = pending.pop()
    if name in seen:
        continue
    seen.add(name)
    framework = source / (name + ".framework")
    binary = framework / name
    if not binary.is_file():
        raise SystemExit(f"Missing dependency {binary}")
    subprocess.run(["xcrun","lipo","-verify_arch","arm64",str(binary)],check=True)
    linkage = subprocess.check_output(["otool","-L",str(binary)],text=True)
    for line in linkage.splitlines()[1:]:
        dependency = line.strip().split(" (",1)[0]
        if dependency.startswith(("/usr/lib/","/System/Library/Frameworks/")):
            continue
        match = re.fullmatch(r"@(?:rpath|loader_path|executable_path)/(?:\.\./|Frameworks/)*([^/]+)\.framework/\1",dependency)
        if not match:
            raise SystemExit(f"Unsupported dependency {dependency} in {name}")
        pending.append(match.group(1))
    shutil.copytree(framework,target/framework.name,symlinks=True,dirs_exist_ok=True)
    # Do not preserve upstream app signatures; the user signs the resulting IPA.
    shutil.rmtree(target/framework.name/"_CodeSignature",ignore_errors=True)
print("Embedded framework dependency closure:", ", ".join(sorted(seen)))
(pathlib.Path(os.environ["APP"])/"Phase6Notices"/"frameworks.txt").write_text("\n".join(sorted(seen))+"\n")
PY
ENGINE="$APP/Frameworks/qemu-aarch64-softmmu.framework/qemu-aarch64-softmmu"
xcrun nm -gU "$ENGINE" > "$WORK/engine-symbols.txt"
for symbol in qemu_init qemu_main_loop qemu_cleanup; do
  grep -Eq "[[:space:]]_$symbol$" "$WORK/engine-symbols.txt"
done
# The pinned upstream SE target uses --enable-tcg-threaded-interpreter.
# Source is included with the CI artifact, not just an unversioned homepage.
mkdir -p "$WORK/corresponding-source"
curl --fail --location --retry 3 --max-time 600 "$QEMU_SOURCE" -o "$WORK/corresponding-source/qemu-9.1.2-utm.tar.xz"
curl --fail --location --retry 3 --max-time 600 "$UTM_SOURCE" -o "$WORK/corresponding-source/UTM-4.6.5.tar.gz"
tar -tf "$WORK/corresponding-source/qemu-9.1.2-utm.tar.xz" > "$WORK/qemu-source-list.txt"
grep -E '/COPYING$' "$WORK/qemu-source-list.txt"
tar -xOf "$WORK/corresponding-source/UTM-4.6.5.tar.gz" UTM-4.6.5/scripts/build_dependencies.sh > "$WORK/upstream-build.sh"
grep -F -- '--enable-tcg-threaded-interpreter' "$WORK/upstream-build.sh"
tar -xOf "$WORK/corresponding-source/UTM-4.6.5.tar.gz" UTM-4.6.5/patches/sources > "$APP/Phase6Notices/upstream-sources.txt"
tar -xOf "$WORK/corresponding-source/UTM-4.6.5.tar.gz" UTM-4.6.5/LICENSE > "$APP/Phase6Notices/UTM-Apache-2.0.txt"
tar -xOf "$WORK/corresponding-source/UTM-4.6.5.tar.gz" UTM-4.6.5/Platform/iOS/Settings.bundle/License.plist > "$APP/Phase6Notices/upstream-licences.plist"
cp LICENSE "$APP/Phase6Notices/GPL-2.0.txt"
cp Phase6/README.md "$APP/Phase6Notices/README.md"
git archive --format=tar.gz -o "$WORK/corresponding-source/ThompsonsOS-source.tar.gz" HEAD
cp "$APP/Phase6Notices/"* "$WORK/corresponding-source/"
cp "$WORK/engine-symbols.txt" "$WORK/corresponding-source/"
python3 Phase6/collect-sources.py "$WORK/corresponding-source" "$APP/Phase6Notices/upstream-sources.txt"
cp "$WORK/corresponding-source/dependency-manifest.json" "$APP/Phase6Notices/"
# Check the exact C ABI from the source accompanying this binary release.
python3 - "$WORK/corresponding-source/qemu-9.1.2-utm.tar.xz" <<'PY'
import sys, tarfile
with tarfile.open(sys.argv[1]) as archive:
    header = archive.extractfile("qemu-9.1.2-utm/include/sysemu/sysemu.h").read().decode()
    for declaration in ["void qemu_init(int argc, char **argv);", "int qemu_main_loop(void);", "void qemu_cleanup(int);"]:
        assert declaration in header, declaration
print("Verified QEMU 9.1.2 shared-library ABI.")
PY
(cd "$WORK/corresponding-source" && shasum -a 256 *.tar.* > SHA256SUMS)
