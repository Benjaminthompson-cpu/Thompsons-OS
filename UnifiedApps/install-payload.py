#!/usr/bin/env python3
"""Merge a signed, source-built Windows payload without replacing Linux files."""
import hashlib, pathlib, shutil, subprocess, sys
src, dest = map(pathlib.Path, sys.argv[1:])
def digest(path):
    with path.open("rb") as f: return hashlib.file_digest(f, "sha256").digest()
def merge(a,b):
    if a.is_symlink():
        if b.exists() or b.is_symlink():
            if not b.is_symlink() or a.readlink() != b.readlink(): raise RuntimeError("Resource collision: "+str(b))
        else: b.symlink_to(a.readlink())
    elif a.is_dir():
        if b.exists() and not b.is_dir(): raise RuntimeError("Resource collision: "+str(b))
        b.mkdir(parents=True,exist_ok=True)
        for item in a.iterdir(): merge(item,b/item.name)
    elif a.is_file():
        if b.exists():
            if not b.is_file() or digest(a) != digest(b): raise RuntimeError("Resource collision: "+str(b))
        else: shutil.copy2(a,b)
    else: raise RuntimeError("Unsupported bundled resource: "+str(a))
for item in src.iterdir(): merge(item,dest/item.name)
fw = dest/"Frameworks/MadeiraRuntime.framework"
subprocess.run(["codesign","--verify","--strict",str(fw)],check=True)
print("Merged Windows runtime; no existing Linux file replaced.")
