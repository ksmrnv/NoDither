<img align="right" width="92" src="./NoDither.png" alt="NoDither icon">

# NoDither

Keep temporal dithering off on external displays connected to an Apple silicon Mac. NoDither lives in your menu bar and checks the driver after wake, display changes and once a minute.

**[Download NoDither 1.0.0 for Mac](https://github.com/ksmrnv/NoDither/releases/download/v1.0.0/NoDither-1.0.0-macOS-arm64.zip)** · [Release notes and checksum](https://github.com/ksmrnv/NoDither/releases/tag/v1.0.0) · [Инструкция на русском](NoDither.md)

## Run the app

**Apple silicon · macOS 13 Ventura or later · English and Russian**

1. Unzip the download, move **NoDither.app** to **Applications** and double-click it. No compiler, Terminal or administrator password is needed to run the app.
2. Click the **display icon** in the menu bar to see the last check. By default the app disables dithering on supported external outputs and keeps checking while open.
3. Turn on **Open at login** if you want automatic startup. Turn off **Keep dithering off** to pause changes. Pausing or quitting does not restore the previous driver value.

The build has an ad-hoc signature, without an Apple Developer ID or notarization. macOS may block the first launch. Verify the download against the checksum on the release page and follow [Apple’s guidance](https://support.apple.com/en-us/102445) only if you trust the source. Never ignore a malware or damage warning.

If the older `local.nodither` agent is detected, the app opens in **read-only mode**. Your existing installation continues to manage the display. To remove the app, turn off **Open at login**, quit it and move it to the Trash. This leaves any separate CLI installation in place.

## Why this exists

A **Mac mini M4 and Dell S2722QC** connected via USB-C DisplayPort Alt Mode showed intermittent, interlacing-like flicker at 3840 × 2160, fixed 60 Hz, with the UI scaled to 2560 × 1440. The owner reported that the flicker stopped after disabling dithering on the Mac. This is one confirmed setup. Check your own display before enabling automatic enforcement.

NoDither changes a driver flag for **all supported external framebuffers**. It leaves the built-in panel, display mode, refresh rate and monitor controls alone. Check gradients for visible banding after the change. The driver properties are undocumented and may differ between systems or macOS releases.

## Build the menu bar app from source

With Apple’s Command Line Tools installed, run `bash build-app.sh` from the project directory. It creates the application archive and SHA-256 file in `.build/`. The app and CLI share the same driver code.

## Optional command-line version

The rest of this guide covers the standalone CLI and its LaunchAgent. If you already use NoDither.app, skip this separate installation.

On an Apple silicon Mac with Xcode Command Line Tools installed, open Terminal in this directory. Use `xcode-select --install` if you need the tools.

```sh
mkdir -p .build
xcrun swiftc -O nodither.swift -o .build/nodither
.build/nodither --status
```

The status check reads the driver without writing. Multiple framebuffers can appear for one monitor. If dithering is on, try a single change and compare the same content before and after.

```sh
.build/nodither --once
.build/nodither --status
```

| Command | Behavior |
| --- | --- |
| `--status` | Read flags and exit. |
| `--once` | Disable dithering once, verify the change, then exit. |
| No arguments | Run continuously in the foreground until stopped. |
| `--help` | Show usage. |

For the first two commands, exit code 0 means all detected external flags are off. Code 1 means a flag was on at inspection or a write could not be verified. Code 2 means no matching external framebuffer was found or a property could not be read. Invalid arguments return 64.

### Install the CLI at login

Run as your regular user after the one-shot test helps.

```sh
bash ./install.sh
launchctl print "gui/$(id -u)/local.nodither" | grep 'state ='
"$HOME/Library/Application Support/NoDither/nodither" --status
```

The script compiles locally and loads `~/Library/LaunchAgents/local.nodither.plist`. The binary, install manifest and `nodither.log` live in `~/Library/Application Support/NoDither/`. The agent logs changes and errors. A quiet log is expected when dithering stays off.

Existing installations are left untouched. **The original agent ignores command-line arguments.** Check it using the freshly built `.build/nodither --status`, never by launching the original executable again.

### Uninstall the CLI

```sh
bash ./uninstall.sh
```

The script checks its installation manifest before unloading the agent and removing managed files. It preserves logs, unrelated files and earlier manual installations. Stopping the agent ends enforcement. Neither a one-shot change nor uninstall automatically restores the previous flag. Recheck the driver after reconnecting the display or restarting macOS.

## How it works

The agent enumerates `IOMobileFramebufferShim` services via IOKit. It writes `enableDither = false` only when both `external` and `enableDither` are true, then reads the value back. Missing or unsupported flags are skipped.

It checks at startup, two seconds after display reconfiguration, three seconds after a Mac or screen wake event, and every 60 seconds as a fallback. The original agent restored the off state within a minute of manually re-enabling dithering. Wake and physical hot-plug behavior were not independently tested.

## Verification

The Git tag `original` preserves the deployed Swift source. The current version adds the menu bar app, read-only inspection, one-shot operation, verified writes and CLI installation scripts. Its read-only output was checked against the IORegistry on macOS 27.0.1. The following tests exercise the decision to write and the installer without touching the actual display or loading a real LaunchAgent.

```sh
cat nodither.swift tests/main.swift | xcrun swift -D TESTING -
bash ./tests/install.sh
```
