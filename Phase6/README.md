# Phase 6 — experimental ARM64 emulator

This is an actual, in-process QEMU shared-library integration, not the existing demo Terminal. It uses the public UTM SE 4.6.5 release (QEMU 9.1.2-utm), whose iOS ARM64 target is built with the threaded interpreter. No JIT or hypervisor entitlement is requested by Thompsons OS. It is not UTM's UI.

## Test
1. Install the experimental unsigned IPA using your existing signing workflow. Frameworks must all be re-signed with the host app.
2. In Settings → Features enable **Experimental virtual machines**. Open **Virtual Machines** on the desktop.
3. Tap Get Alpine. This downloads the matching official Alpine 3.23.1 ARM64 netboot kernel and initramfs directly from Alpine; guest assets are not redistributed in the IPA.
4. Start Linux. The VM starts paused until the UART and QMP sockets are ready. It then executes a real Linux kernel with `rdinit=/bin/sh`, a temporary initramfs shell. Try `uname -m`, `cat /proc/version` (mount proc first if needed), and `echo hello`. Stop issues a QMP quit and waits for the QEMU loop to return.
5. Restart the host before another VM. Use Stop before backgrounding the app.

The first boot is RAM-only, one vCPU, 384 MiB, no networking, no graphics, no drives or host directory mounts. It is not a full Alpine install. There is no persistent guest state yet. VM socket and guest boot are not proven until tested on actual iOS/FlekDeck; a successful Xcode build alone is not that proof. An exit handler contains ordinary QEMU exit calls on its worker thread; aborts, signals or memory pressure can still terminate the host. The feature is off by default; existing app storage keys and bundle identifier remain unchanged. Windows and Android require separate machine, boot media and display/device work.

## Licensing and source
The repository owner's experimental app source is licensed under GNU GPL version 2 on this branch only; existing third-party materials keep their original terms. QEMU is GPL-2.0 with individual component licences; UTM's upstream UI/source is Apache-2.0. No UTM UI is included. The CI build takes the ARM64 QEMU framework and its actual dynamic dependency closure from the official SE release, verifies its architecture and exported entry points, and records the upstream IPA SHA-256. The upstream release predates GitHub publisher digest metadata; the download is pinned to the SHA-256 independently recorded from build #126, not a published signature.

- UTM SE release: https://github.com/utmapp/UTM/releases/tag/v4.6.5
- Matching QEMU source release: https://github.com/utmapp/qemu/releases/tag/v9.1.2-utm
- UTM build scripts, patches and licence: https://github.com/utmapp/UTM/tree/v4.6.5
- Exact third-party dependency versions, source URLs and Git revisions: https://github.com/utmapp/UTM/blob/v4.6.5/patches/sources
- Alpine boot files: https://dl-cdn.alpinelinux.org/alpine/v3.23/releases/aarch64/netboot-3.23.1/

The CI corresponding-source artifact contains this exact app source, the QEMU release source archive, the UTM release source (including its build scripts and patches), upstream licence notices, and archived source for the embedded dynamic dependency closure and static prerequisites. The dependency manifest records source URLs, versions, SHA-256 values and sizes. Distribute this source artifact alongside the IPA. The libraries remain dynamically linked so recipients can rebuild and replace them using the supplied upstream scripts and re-sign the app. The source-build instructions are in the included UTM archive at Documentation/iOSDevelopment.md; use scripts/build_dependencies.sh -p ios-tci -a arm64. Do not treat this experimental artifact as a production distribution. No Windows or Android image is bundled.

## Rebuild
Use the existing iOS workflow and runner on this branch. The embedding script requires macOS, Xcode CLI, Python 3, and network access. It fails rather than silently falling back if the native framework, dependencies, ABI symbols, or upstream QEMU source are absent. The stock app build on other branches is unchanged.
