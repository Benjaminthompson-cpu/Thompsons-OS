# Thompsons OS — experimental Linux Apps

This branch replaces the earlier full-system Virtual Machines prototype with an
in-process ARM64 Linux userspace runtime. The Phase 6 QEMU build remains
available on its original branch. It is not linked into this app.

## What is included

The existing Thompsons OS SwiftUI desktop, app settings, browser, AI Agent, Dot
launcher and home layout remain intact. The Linux Apps icon exists only in the
combined build, where it opens LinuxRunner's real manager, distro installer,
package manager and individual graphical-app launcher. LinuxRunner is the
native iOS application host; its scene lifecycle and runtime are preserved.

The first build uses the interpreter with software display support (no JIT or
Metal guest-GPU build). It is for compatible ARM64 Linux userspace programs,
not x86 Linux binaries, not a Linux kernel, and not a full VM. Package
availability does not prove an app works. First device test: install the IPA
with your own compatible signer, tap Linux Apps, set up Debian ARM64, open its
terminal and run uname -m, then use its application manager to install and
launch a small supported graphical program. Return to Thompsons OS using the
back button. No physical iPhone test is claimed by CI.

Windows and Android app runtimes are future independent integration milestones;
this build does not claim to launch EXEs or APKs.

## Free build, provenance and licensing

This experimental branch is GPL-3.0-covered with the owner's approval; no
change to the original branches or licences is implied. LinuxRunner derives
from iSH and ios-linuxkit; preserve upstream copyright notices and licences,
including LICENSE.IOS. The app retains LinuxRunner's credits. All Linux
packages and other third-party components retain their own terms.

- LinuxRunner source: https://github.com/mxhm11cr/LinuxRunner/tree/daf214f8cc3c97ac2277626e04820e72d0f4ef3b
- Release: https://github.com/mxhm11cr/LinuxRunner/releases/tag/v1.1.3
- Corresponding upstream dependency-inclusive source:
  https://github.com/mxhm11cr/LinuxRunner/releases/download/v1.1.3/LinuxRunner-1.1.3-source.tar.gz
  SHA-256 c800493db68e692dced4a07b7be2df91ef58245ce7f08bd0f421d1c2e89b0798

The GitHub Actions workflow uses the existing xcode-27 runner, checks out the
exact upstream release commit, initializes pinned submodules and applies
LinuxApps/integrate.py to the original Thompsons workspace. It uses LinuxRunner's
own unsigned IPA packaging/validation. The CI corresponding-source artifact
contains this exact branch, the integration patch, upstream dependency-inclusive
source archive and notices. Keep it available alongside any distributed IPA.
No paid signing service, account upgrade, API key or cloud inference is needed
to run Linux programs. Normal FlekDeck signing requirements still apply.

## Reproduction

See .github/workflows/ios-build.yml and upstream docs/BUILDING.md. Use the pinned
upstream revision and its documented interpreter/software build, not a
random prebuilt executable. The integration script fails if expected upstream
anchors change. The destination bundle ID stays com.thompsons.os. LinuxRunner's
private Application Support fallback remains available if the signer cannot
preserve the app group.
