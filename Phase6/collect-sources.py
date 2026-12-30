#!/usr/bin/env python3
"""Archive source for the framework dependency closure and static prerequisites."""
import hashlib
import json
import pathlib
import re
import shutil
import sys
import time
import urllib.request

destination = pathlib.Path(sys.argv[1])
manifest = pathlib.Path(sys.argv[2]).read_text()
values = dict(re.findall(r'^([A-Z0-9_]+)="([^"]+)"$', manifest, re.M))
# Also archive prerequisites which may be statically linked into these libraries.
packages = [
    "PKG_CONFIG", "FFI", "ICONV", "GETTEXT", "PNG", "JPEG_TURBO",
    "GLIB", "GPG_ERROR", "GCRYPT", "PIXMAN", "OPENSSL", "OPUS",
    "ZSTD", "SPICE_PROTOCOL", "SPICE_SERVER", "SLIRP",
    "GST", "GST_BASE", "GST_GOOD",
]
repositories = ["LIBUCONTEXT", "EPOXY", "VIRGLRENDERER"]
sources = destination / "dependencies"
sources.mkdir(parents=True, exist_ok=True)
records = []
def retrieve(name, url):
    target = sources / name
    temporary = target.with_suffix(target.suffix + ".partial")
    error = None
    for attempt in range(3):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "ThompsonsOS-Phase6-source-archive"})
            with urllib.request.urlopen(request, timeout=180) as response, temporary.open("wb") as output:
                if response.status != 200:
                    raise RuntimeError(f"HTTP {response.status}: {url}")
                shutil.copyfileobj(response, output)
            if temporary.stat().st_size < 1000:
                raise RuntimeError(f"Source archive too small: {url}")
            temporary.replace(target)
            digest = hashlib.sha256(target.read_bytes()).hexdigest()
            records.append({"file": str(target.relative_to(destination)), "url": url,
                            "sha256": digest, "bytes": target.stat().st_size})
            print(f"Archived {name}: {target.stat().st_size} bytes", flush=True)
            return
        except Exception as exc:
            error = exc
            time.sleep(2)
    raise RuntimeError(f"Could not archive source {url}: {error}")
for name in packages:
    url = values[name + "_SRC"]
    retrieve(name.lower() + "-" + url.rsplit("/", 1)[1], url)
for name in repositories:
    repo = values[name + "_REPO"].removesuffix(".git")
    revision = values[name + "_COMMIT"]
    retrieve(name.lower() + "-" + revision + ".tar.gz", repo + "/archive/" + revision + ".tar.gz")
(destination / "dependency-manifest.json").write_text(json.dumps(records, indent=2) + "\n")
print(f"Archived {len(records)} dependency sources.", flush=True)
