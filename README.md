# Thompsons OS for iPhone

A native SwiftUI concept app inspired by the desktop look and feel of GleamOS.

## What it is

Thompsons OS is an iPhone-native recreation, not a port of Debian/GleamOS. It does not boot Linux, run desktop binaries, or provide a real command-line shell. Files, Browser, Gallery, Settings and Terminal are currently visual starter screens.

## Build

Open `ThompsonsOS.xcodeproj` in Xcode on a Mac, select an iPhone simulator or connected iPhone, then build.

## GitHub Actions

The workflow in `.github/workflows/ios-build.yml` builds an unsigned app and packages it as an IPA artifact. An unsigned IPA is not installable on an iPhone by itself. Installing on a physical iPhone requires Apple code signing and a valid provisioning profile for that device.

## Bundle identifier

`com.thompsons.os`

## Experimental Phase 6

See [the emulator prototype notes](Phase6/README.md). The existing Terminal remains a demo; the opt-in Virtual Machines app is separate. The experimental app source is GPL-2.0-only; third-party components retain their own licences.
