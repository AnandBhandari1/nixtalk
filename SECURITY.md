# Security & Privacy

## Privacy guarantees

- **Zero third-party code dependencies:** NixTalk is pure Swift linking only Apple system frameworks (`CoreML`, `AVFoundation`, `AppKit`, `SwiftUI`, `Carbon`, `ApplicationServices`, `ServiceManagement`). There is no analytics, telemetry, crash reporting, or account system.
- **On-device speech recognition:** All audio capture and speech-to-text inference runs locally on your Mac using CoreML (Apple Neural Engine / CPU). Your voice audio and transcripts are never sent to any server.
- **Explicit, user-triggered model download:** No AI model is bundled in the app. When you click **Download** in Settings, NixTalk downloads the open-source NVIDIA Parakeet TDT 0.6B v3 CoreML weights (~480 MB) once from Hugging Face into `~/Library/Application Support/NixTalk/models/parakeet-v3`. After that, NixTalk works 100% offline. You can delete the model at any time from Settings.
- **Permissions:**
  - **Microphone:** Required to capture your voice while the dictation hotkey is active.
  - **Accessibility:** Required to monitor global modifier-only hotkeys (e.g., Right Option) and paste transcribed text at the active cursor via `Cmd+V`.
- **Clipboard handling:** NixTalk snapshots your current clipboard before pasting, marks the temporary pasteboard write as `org.nspasteboard.TransientType` so clipboard managers can ignore it, and restores your previous clipboard contents shortly after pasting.
- **Local logs:** Diagnostics are written to `~/Library/Logs/NixTalk.log` with owner-only (`0600`) permissions and a 512 KB size cap. Dictated text and active app names are never written to the log.

## Verifying downloads

If downloading a prebuilt release, verify its SHA-256 checksum against the release notes before opening:

```bash
shasum -a 256 NixTalk-<version>.dmg
```

NixTalk is currently ad-hoc signed (not notarized by Apple). If you prefer not to bypass Gatekeeper on a downloaded build, you can audit the source and build locally with `./build.sh --install`.

## Reporting a vulnerability

If you find a security issue, please open a private security advisory on GitHub (<https://github.com/AnandBhandari1/nixtalk/security/advisories/new>) or contact the repository owner before disclosing it publicly.
