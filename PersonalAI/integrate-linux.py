#!/usr/bin/env python3
"""Add the local AI orb inside the already-protected Linux edition desktop."""
import pathlib, sys, shutil
repo = pathlib.Path(sys.argv[1])
runner = pathlib.Path(sys.argv[2])
app = runner / "app/LinuxRunner"
project = runner / "iSH.xcodeproj/project.pbxproj"
def once(s, a, b):
    if s.count(a) != 1: raise RuntimeError(f"Integration anchor changed: {a!r}")
    return s.replace(a, b, 1)
desktop = app / "ThompsonsDesktop.swift"
s = desktop.read_text()
s = once(s, "if !enabled || unlocked {\n                LaunchCheck()", "if !enabled || unlocked {\n                PersonalAIOrbHost { LaunchCheck() }")
desktop.write_text(s)
shutil.copyfile(repo / "PersonalAI/PersonalAICore.swift", app / "PersonalAICore.swift")
s = project.read_text()
bid = "E6C0DE000000000000000003"
rid = "E6C0DE000000000000000004"
assert bid not in s and rid not in s
a = "\t\tE6C0DE000000000000000001 /* ThompsonsDesktop.swift in Sources */ = {isa = PBXBuildFile; fileRef = E6C0DE000000000000000002; };"
s = once(s,a,a+f"\n\t\t{bid} /* PersonalAICore.swift in Sources */ = {{isa = PBXBuildFile; fileRef = {rid}; }};")
a = "\t\tE6C0DE000000000000000002 /* ThompsonsDesktop.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = app/LinuxRunner/ThompsonsDesktop.swift; sourceTree = SOURCE_ROOT; };"
s = once(s,a,a+f"\n\t\t{rid} /* PersonalAICore.swift */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = app/LinuxRunner/PersonalAICore.swift; sourceTree = SOURCE_ROOT; }};")
a = "\t\t\t\tE6C0DE000000000000000002 /* ThompsonsDesktop.swift */,"
s = once(s,a,a+f"\n\t\t\t\t{rid} /* PersonalAICore.swift */,")
a = "\t\t\t\tE6C0DE000000000000000001 /* ThompsonsDesktop.swift in Sources */,"
s = once(s,a,a+f"\n\t\t\t\t{bid} /* PersonalAICore.swift in Sources */,")
project.write_text(s)
print("Added the local AI orb inside the unlocked Thompsons desktop.")
