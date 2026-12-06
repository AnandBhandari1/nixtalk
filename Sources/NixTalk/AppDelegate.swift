import AppKit
import SwiftUI
import AVFoundation
import ApplicationServices
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var modelMenuItem: NSMenuItem!
    private var recentMenu: NSMenu!
    private var recentDictations: [String] = []
    private var settingsWindow: NSWindow?
    private let recorder = Recorder()
    private let transcriber = Transcriber()
    private let bar = WaveBar()
    private let toast = Toast()
    private var recording = false
    private var busy = false
    private let taps = ModifierTaps()
    private var cancellables: Set<AnyCancellable> = []

    func applicationDidFinishLaunching(_ n: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "NixTalk")
        let menu = NSMenu()
        menu.addItem(withTitle: "NixTalk \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")", action: nil, keyEquivalent: "")
        modelMenuItem = NSMenuItem(title: "Model: Checking…", action: #selector(openSettings), keyEquivalent: "")
        modelMenuItem.target = self
        menu.addItem(modelMenuItem)
        let recentItem = NSMenuItem(title: "Recent Dictations", action: nil, keyEquivalent: "")
        recentMenu = NSMenu()
        recentItem.submenu = recentMenu
        menu.addItem(recentItem)
        rebuildRecentMenu()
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
        NotificationCenter.default.addObserver(forName: .hotkeysChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.registerHotkeys() }
        }

        AVCaptureDevice.requestAccess(for: .audio) { _ in }
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(opts)

        let store = ModelStore.shared
        store.$status
            .receive(on: DispatchQueue.main)
            .sink { [weak self] status in
                self?.modelMenuItem.title = status.menuTitle
            }
            .store(in: &cancellables)
        store.attach(transcriber)

        if case .notDownloaded = store.status {
            openSettings()
        }
    }

    private func registerHotkeys() {
        let keys = [Settings.shared.dictationKey]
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
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.settingsClosed() }
            }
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
        }
    }

    private func released(_ id: UInt32) {
        if id == 1, !Settings.shared.toggleMode, recording { stopDictation() }
    }

    private func startDictation() {
        guard !busy else { return }
        switch ModelStore.shared.status {
        case .ready:
            break
        case .notDownloaded:
            toast.show("Speech model not downloaded yet. Open Settings to download (~480 MB).")
            openSettings()
            return
        case .downloading(let p, _):
            toast.show("Speech model is downloading (\(Int(p * 100))%)…")
            return
        case .loading:
            toast.show("Speech model is loading…")
            return
        case .failed:
            toast.show("Speech model failed to load. Open Settings to retry.")
            openSettings()
            return
        }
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
        Task { [transcriber] in
            var text = ""
            do { text = try await transcriber.transcribe(samples) } catch { TextIO.log("asr error: \(error)") }
            TextIO.log("asr \(samples.count) samples -> \(text.count) chars")
            let final = text
            await MainActor.run {
                self.bar.hide()
                self.busy = false
                let output = auto ? TextIO.autoCorrect(final) : final
                if !output.isEmpty {
                    self.recordRecent(output)
                }
                TextIO.paste(output)
            }
        }
    }

    private func recordRecent(_ text: String) {
        recentDictations.removeAll { $0 == text }
        recentDictations.insert(text, at: 0)
        if recentDictations.count > 5 { recentDictations.removeLast(recentDictations.count - 5) }
        rebuildRecentMenu()
    }

    private func rebuildRecentMenu() {
        recentMenu.removeAllItems()
        if recentDictations.isEmpty {
            let empty = NSMenuItem(title: "No recent dictations", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            recentMenu.addItem(empty)
            return
        }
        for (idx, text) in recentDictations.enumerated() {
            let trimmed = text.count > 48 ? String(text.prefix(48)) + "…" : text
            let item = NSMenuItem(title: trimmed, action: #selector(copyRecent(_:)), keyEquivalent: "")
            item.tag = idx
            item.target = self
            recentMenu.addItem(item)
        }
    }

    @objc private func copyRecent(_ sender: NSMenuItem) {
        guard sender.tag >= 0, sender.tag < recentDictations.count else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(recentDictations[sender.tag], forType: .string)
        toast.show("Copied dictation to clipboard.")
    }
}
