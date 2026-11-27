import SwiftUI
import AppKit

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

    var body: some View {
        Form {
            LabeledContent("Voice typing") { HotkeyField(combo: $s.dictationKey) }
            Picker("Hotkey mode", selection: $s.toggleMode) {
                Text("Hold to talk").tag(false)
                Text("Press to start / stop").tag(true)
            }
            LabeledContent("Fix selected text") { HotkeyField(combo: $s.rewriteKey) }
            Picker("Default tone", selection: $s.defaultTone) {
                ForEach(Tone.allCases) { Text($0.rawValue).tag($0) }
            }
            Toggle("Auto-correct dictation", isOn: $s.autoCorrect)
            Toggle("Launch at login", isOn: $s.launchAtLogin)
        }
        .formStyle(.grouped)
        .frame(width: 380)
        .fixedSize()
    }
}
