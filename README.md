# Thompsons OS for iPhone — Linux Apps experiment

The existing native SwiftUI desktop inspired by GleamOS, combined with the
LinuxRunner ARM64 userspace interpreter. The Linux Apps icon opens the real
LinuxRunner app manager and runtime inside the app, not a web demo. No full
Linux kernel or system virtual machine is booted in this branch.

See [Linux Apps setup, limitations, source and build instructions](LinuxApps/README.md).

## Build

Use the GitHub Actions workflow `.github/workflows/ios-build.yml` on this branch.
It checks out the pinned upstream LinuxRunner release, integrates the desktop and
builds the unsigned interpreter/software IPA. A physical iPhone test is required
after signing with a compatible tool. The standalone ThompsonsOS.xcodeproj does
not contain the Linux runtime and does not display the Linux Apps icon.

The previous experimental Phase 6 QEMU VM branch remains unchanged.

## Bundle identifier

`com.thompsons.os`

## Licence

This experimental combined branch is GPL-3.0-covered. See [LICENSE](LICENSE) and
the retained upstream licences and notices described in LinuxApps/README.md.
Other branches and third-party components retain their own licensing.
