import SwiftUI
import AppKit
import AVFoundation
import ApplicationServices

struct HotkeyField: View {
    @Binding var combo: HotkeyCombo
    @State private var recording = false
    @State private var monitor: Any?
    @State private var pending: UInt16?

    var body: some View {
        Button(recording ? "Press keys…" : combo.display) {
            recording ? stop() : start()
        }
        .frame(minWidth: 110)
        .onReceive(NotificationCenter.default.publisher(for: .settingsClosing)) { _ in
            if recording { cancel() }
        }
        .onDisappear {
            if recording { cancel() }
        }
    }

    private func cancel() {
        recording = false
        pending = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        HotkeyGate.paused = false
    }

    private func start() {
        recording = true
        Hotkeys.shared.unregisterAll()
        pending = nil
        HotkeyGate.paused = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { e in
            if e.type == .flagsChanged {
                if ModifierKeys.names[e.keyCode] != nil, ModifierKeys.isDown(e.keyCode, e) {
                    pending = ModifierKeys.othersHeld(e.keyCode, e) ? nil : e.keyCode
                } else if let p = pending, e.keyCode == p {
                    combo = HotkeyCombo(keyCode: UInt32(p), modifiers: 0, label: ModifierKeys.names[p] ?? "?")
                    stop()
                }
                return nil
            }
            pending = nil
            if e.keyCode == 53 { stop(); return nil }
            let mods = Hotkeys.carbonModifiers(e.modifierFlags)
            guard mods != 0 else { return nil }
            let label = e.keyCode == 49 ? "Space" : (e.charactersIgnoringModifiers ?? "?").uppercased()
            combo = HotkeyCombo(keyCode: UInt32(e.keyCode), modifiers: mods, label: label)
            stop()
            return nil
        }
    }

    private func stop() {
        recording = false
        HotkeyGate.paused = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        NotificationCenter.default.post(name: .hotkeysChanged, object: nil)
    }
}

enum HotkeyGate {
    static var paused = false
}

extension Notification.Name {
    static let hotkeysChanged = Notification.Name("hotkeysChanged")
    static let settingsClosing = Notification.Name("settingsClosing")
}

struct SettingsView: View {
    @ObservedObject var s = Settings.shared
    @ObservedObject var model = ModelStore.shared
    @State private var micGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    @State private var axGranted = AXIsProcessTrusted()

    var body: some View {
        Form {
            Section("Speech Model") {
                LabeledContent("Parakeet TDT v3") {
                    modelTrailingView
                }
                if case .downloading(let progress, let detail) = model.status {
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: progress)
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if case .failed(let message) = model.status {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            Section("Permissions") {
                LabeledContent("Microphone") {
                    if micGranted {
                        Label("Granted", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Open Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
                LabeledContent("Accessibility") {
                    if axGranted {
                        Label("Granted", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    } else {
                        Button("Open Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
            }
            Section("Dictation") {
                LabeledContent("Voice typing") { HotkeyField(combo: $s.dictationKey) }
                Picker("Hotkey mode", selection: $s.toggleMode) {
                    Text("Hold to talk").tag(false)
                    Text("Press to start / stop").tag(true)
                }
                Toggle("Auto-correct", isOn: $s.autoCorrect)
                Toggle("Launch at login", isOn: $s.launchAtLogin)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize()
        .onAppear { refreshPermissions() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissions()
        }
    }

    private func refreshPermissions() {
        micGranted = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        axGranted = AXIsProcessTrusted()
    }

    @ViewBuilder
    private var modelTrailingView: some View {
        switch model.status {
        case .notDownloaded:
            Button("Download (~480 MB)") { model.startDownload() }
                .buttonStyle(.borderedProminent)
        case .downloading:
            Button("Cancel") { model.cancelDownload() }
        case .loading:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Loading…").foregroundStyle(.secondary)
            }
        case .ready(let bytes):
            HStack(spacing: 8) {
                Label(
                    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file),
                    systemImage: "checkmark.circle.fill"
                )
                .foregroundStyle(.green)
                Button("Show") { model.revealInFinder() }
                if !model.isBundled {
                    Button("Delete", role: .destructive) { model.deleteModel() }
                }
            }
        case .failed:
            Button("Retry") { model.startDownload() }
                .buttonStyle(.borderedProminent)
        }
    }
}
