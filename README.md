<p align="center"><a href="Resources/demo.mp4"><img src="Resources/banner.jpg" alt="NixTalk. Click to watch the demo video." width="100%"></a></p>

<p align="center"><video src="https://github.com/AnandBhandari1/nixtalk/raw/main/Resources/demo.mp4" controls muted width="100%"></video></p>

<p align="center"><a href="Resources/demo.mp4">▶ Open the demo video directly</a></p>

## Install with your AI agent

Click the copy button on the box below, then paste it into your AI coding agent (Claude Code, Codex, Cursor, Antigravity and so on). The agent installs everything for you.

```text
Install NixTalk on this Mac for me. NixTalk is a free, offline macOS menu bar app for voice typing on Apple Silicon: https://github.com/AnandBhandari1/nixtalk

Do these steps in order, run the commands yourself, and tell me if one fails:
1. Check this is macOS 14 or later (`sw_vers -productVersion`) on Apple Silicon (`uname -m` must be `arm64`). If not, stop and tell me.
2. Check Xcode or the Command Line Tools are installed (`xcode-select -p`). If not, run `xcode-select --install`, wait for it to finish, then continue.
3. Clone the project: `git clone https://github.com/AnandBhandari1/nixtalk.git ~/nixtalk` (skip this if the folder exists). Then pull the latest main or release tag: `cd ~/nixtalk && git fetch --tags && git pull`.
4. Build and install the app: `cd ~/nixtalk && ./build.sh --install`. This builds a ~600 KB native Swift app and copies it to `/Applications/NixTalk.app`.
5. Launch the app: `open /Applications/NixTalk.app`.
6. Tell me to click "Download (~480 MB)" in the NixTalk Settings window to fetch the offline Parakeet TDT v3 speech model once, and to grant Microphone and Accessibility permissions in System Settings (open Accessibility for me with `open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"`).
7. Tell me the default hotkey: hold Right Option to talk, release to transcribe and paste at the cursor. Hotkeys and toggle mode can be changed in the menu bar icon > Settings.
8. Finish by confirming NixTalk is running (`pgrep -x NixTalk`) and that its waveform icon is in the menu bar.
```

To update later, give your agent the same prompt. It will pull the latest code and rebuild.

After each update, macOS may ask for Accessibility permission again because the app is ad-hoc signed.

<p align="center"><img src="Resources/icon/AppIcon-1024.png" width="128" alt="NixTalk"></p>

# NixTalk

NixTalk is a tiny, zero-dependency macOS menu bar app for offline voice typing on Apple Silicon. Hold a hotkey, speak, and your words are transcribed locally on CoreML and pasted right at your cursor.

100% native Swift. No account, no cloud, no third-party code dependencies.

## Features

- **Zero-dependency native Swift:** Links only Apple system frameworks (`CoreML`, `AVFoundation`, `AppKit`, `SwiftUI`). The app bundle is under 1 MB.
- **Separate in-app model download:** No giant 1 GB app download. On first launch, download the open-source [NVIDIA Parakeet TDT 0.6B v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) CoreML model (~480 MB) right inside **Settings → Speech Model** with live progress, cancel, reveal, and delete controls. Once downloaded, transcription runs 100% offline.
- **Fast on-device CoreML:** Runs on Apple Neural Engine / CPU with smart silence-point splitting for recordings longer than 15 seconds.
- **Live waveform overlay:** Subtle floating waveform pill at the top of the screen while recording and transcribing.
- **Customizable hotkeys:** Bind any key combination or single modifier key (Right Option, Right Command, Fn, etc.) in hold-to-talk or press-to-toggle mode.
- **Recent Dictations:** Click any of your last 5 dictations in the menu bar (kept in memory only) to copy it again.
- **Clipboard-friendly:** Restores your previous clipboard after pasting and marks temporary writes as `org.nspasteboard.TransientType`.
- **Optional auto-correct:** Uses macOS's built-in `NSSpellChecker` to clean up spelling before pasting.
- **Permissions dashboard:** Live Microphone and Accessibility status with one-click System Settings links.
- **Launch at login:** Native `SMAppService` support.

## Requirements

- macOS 14 (Sonoma) or later on Apple Silicon (`arm64`)
- To build from source: Swift 5.10 or later (Xcode or Command Line Tools)

## Download

Get `NixTalk-<version>.dmg` (~600 KB) from the [latest release](https://github.com/AnandBhandari1/nixtalk/releases/latest), open it, and drag NixTalk to Applications.

The app is ad-hoc signed (not notarized by Apple yet), so the first time, right-click NixTalk in Applications, choose **Open**, then **Open** again. If macOS still blocks it, run `xattr -cr /Applications/NixTalk.app` (only on a DMG downloaded from this repository's Releases page after verifying its SHA-256 checksum). See [SECURITY.md](SECURITY.md) for privacy details and checksum verification.

## Build from source

```bash
git clone https://github.com/AnandBhandari1/nixtalk.git
cd nixtalk
swift test
./build.sh --install
```

To package a DMG:

```bash
scripts/make-dmg.sh
```

*(Optional: for an offline developer bundle with local weights in `models/parakeet/`, pass `./build.sh --bundle-model`.)*

## Permissions

On first launch, NixTalk asks for:

1. **Microphone** — to record your voice while the hotkey is held.
2. **Accessibility** — to watch single-modifier hotkeys and paste transcribed text at the cursor.

You can check both statuses and jump straight to the right System Settings pane under **Settings → Permissions**. See [SECURITY.md](SECURITY.md) for full privacy details.

## Self-test

```bash
build/NixTalk.app/Contents/MacOS/NixTalk --selftest /path/to/audio.wav
# Or specify a custom model directory:
build/NixTalk.app/Contents/MacOS/NixTalk --selftest /path/to/audio.wav --model /path/to/parakeet
```

Diagnostics (never your spoken text) are logged to `~/Library/Logs/NixTalk.log` with `0600` permissions.

## License & Third-Party Disclaimer

- **NixTalk source code** is licensed under the [MIT License](LICENSE).
- **Third-party models and assets** (including [NVIDIA Parakeet TDT 0.6B v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) and [FluidInference's CoreML weights](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml), which are downloaded separately by the user inside the app) are **not** bundled with NixTalk and are **not** covered by NixTalk's MIT license. They remain the property of their respective owners and are governed by their own respective licenses (e.g., [CC-BY-4.0](https://creativecommons.org/licenses/by/4.0/)).

See [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) for full details.
