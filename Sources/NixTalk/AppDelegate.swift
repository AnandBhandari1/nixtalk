import AppKit
import SwiftUI
import AVFoundation
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?
    private let recorder = Recorder()
    private let transcriber = Transcriber()
    private let rewriter = Rewriter()
    private let bar = WaveBar()
    private let tones = TonePanel()
    private let toast = Toast()
    private var recording = false
    private var busy = false
    private let taps = ModifierTaps()

    func applicationDidFinishLaunching(_ n: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "NixTalk")
        let menu = NSMenu()
        menu.addItem(withTitle: "NixTalk \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Quit NixTalk", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu

        recorder.onLevel = { [weak self] v in DispatchQueue.main.async { self?.bar.model.push(v) } }
        Hotkeys.shared.onPress = { [weak self] id in self?.pressed(id) }
        Hotkeys.shared.onRelease = { [weak self] id in self?.released(id) }
        Hotkeys.shared.install()
        taps.onPress = { [weak self] id in if !HotkeyGate.paused { self?.modPressed(id) } }
        taps.onRelease = { [weak self] id in if !HotkeyGate.paused { self?.modReleased(id) } }
        taps.onCancel = { [weak self] id in self?.modCancelled(id) }
        taps.install()
        registerHotkeys()
        NotificationCenter.default.addObserver(forName: .hotkeysChanged, object: nil, queue: .main) { [weak self] _ in self?.registerHotkeys() }

        AVCaptureDevice.requestAccess(for: .audio) { _ in }
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(opts)

        Task.detached { [transcriber, rewriter] in
            try? await transcriber.load()
            await rewriter.load()
        }
    }

    private func registerHotkeys() {
        let keys = [Settings.shared.dictationKey, Settings.shared.rewriteKey]
        let failed = Hotkeys.shared.register(keys)
        if !failed.isEmpty {
            let names = failed.map(\.display).joined(separator: ", ")
            TextIO.log("hotkey register failed: \(names)")
            toast.show("Could not set hotkey \(names). Another app may use it. Pick a different one in Settings.")
        }
        var t: [UInt32: UInt16] = [:]
        for (i, k) in keys.enumerated() where k.isModifierOnly { t[UInt32(i + 1)] = UInt16(k.keyCode) }
        taps.targets = t
    }

    private func modPressed(_ id: UInt32) {
        if id == 1, !Settings.shared.toggleMode, !recording { startDictation() }
    }

    private func modReleased(_ id: UInt32) {
        if id == 1 {
            if Settings.shared.toggleMode { recording ? stopDictation() : startDictation() } else if recording { stopDictation() }
        } else if id == 2 {
            startRewrite()
        }
    }

    private func modCancelled(_ id: UInt32) {
        if id == 1, !Settings.shared.toggleMode, recording {
            recording = false
            _ = recorder.stop()
            bar.hide()
        }
    }

    @objc private func openSettings() {
        if settingsWindow == nil {
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "NixTalk Settings"
            w.contentView = NSHostingView(rootView: SettingsView())
            w.isReleasedWhenClosed = false
            w.center()
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in self?.settingsClosed() }
            settingsWindow = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func settingsClosed() {
        NotificationCenter.default.post(name: .settingsClosing, object: nil)
        HotkeyGate.paused = false
        registerHotkeys()
    }

    private func pressed(_ id: UInt32) {
        if id == 1 {
            if Settings.shared.toggleMode {
                recording ? stopDictation() : startDictation()
            } else if !recording {
                startDictation()
            }
        } else if id == 2 {
            startRewrite()
        }
    }

    private func released(_ id: UInt32) {
        if id == 1, !Settings.shared.toggleMode, recording { stopDictation() }
    }

    private func startDictation() {
        guard !busy else { return }
        do {
            try recorder.start()
            recording = true
            bar.show(processing: false)
        } catch {
            NSLog("NixTalk mic: \(error)")
            bar.hide()
        }
    }

    private func stopDictation() {
        recording = false
        let samples = recorder.stop()
        busy = true
        bar.show(processing: true)
        let auto = Settings.shared.autoCorrect
        let tone = Settings.shared.defaultTone
        Task { [transcriber, rewriter] in
            var text = ""
            do { text = try await transcriber.transcribe(samples) } catch { TextIO.log("asr error: \(error)") }
            TextIO.log("asr \(samples.count) samples -> \(text.count) chars")
            var note: String?
            if auto, !text.isEmpty {
                let r = await rewriter.rewrite(text, tone: tone)
                text = r.text
                note = r.note
            }
            let final = text, finalNote = note
            await MainActor.run {
                self.bar.hide()
                self.busy = false
                TextIO.paste(final)
                if let finalNote { self.toast.show(finalNote) }
            }
        }
    }

    private func startRewrite() {
        guard !busy, !recording else { return }
        TextIO.readSelection { [weak self] sel in
            guard let self, let sel else { NSSound.beep(); return }
            self.tones.show(near: sel.rect) { tone in
                self.tones.model.busy = true
                self.busy = true
                Task { [rewriter = self.rewriter] in
                    let out = await rewriter.rewrite(sel.text, tone: tone)
                    await MainActor.run {
                        self.tones.close()
                        self.busy = false
                        TextIO.paste(out.text)
                        if let note = out.note { self.toast.show(note) }
                    }
                }
            }
        }
    }
}
