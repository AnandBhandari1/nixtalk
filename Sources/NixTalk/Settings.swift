import Foundation
import Carbon.HIToolbox
import ServiceManagement

struct HotkeyCombo: Equatable {
    var keyCode: UInt32
    var modifiers: UInt32
    var label: String

    var isModifierOnly: Bool { modifiers == 0 }

    var display: String {
        if isModifierOnly { return ModifierKeys.names[UInt16(keyCode)] ?? label }
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + label
    }
}

final class Settings: ObservableObject {
    static let shared = Settings()
    private let d = UserDefaults.standard

    @Published var dictationKey: HotkeyCombo { didSet { save(dictationKey, "dictation") } }
    @Published var toggleMode: Bool { didSet { d.set(toggleMode, forKey: "toggleMode") } }
    @Published var autoCorrect: Bool { didSet { d.set(autoCorrect, forKey: "spellAutoCorrect") } }
    @Published var launchAtLogin: Bool {
        didSet {
            do {
                if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("NixTalk launch at login: \(error)")
            }
        }
    }

    private init() {
        let ud = UserDefaults.standard
        if ud.integer(forKey: "defaultsVersion") < 2 {
            for name in ["dictation", "rewrite"] { ud.removeObject(forKey: name + ".label") }
            ud.set(2, forKey: "defaultsVersion")
        }
        ud.removeObject(forKey: "engine")
        dictationKey = Settings.load(d, "dictation") ?? HotkeyCombo(keyCode: UInt32(kVK_RightOption), modifiers: 0, label: "Right ⌥")
        toggleMode = d.bool(forKey: "toggleMode")
        autoCorrect = d.object(forKey: "spellAutoCorrect") as? Bool ?? true
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func save(_ c: HotkeyCombo, _ name: String) {
        d.set(Int(c.keyCode), forKey: name + ".key")
        d.set(Int(c.modifiers), forKey: name + ".mods")
        d.set(c.label, forKey: name + ".label")
    }

    private static func load(_ d: UserDefaults, _ name: String) -> HotkeyCombo? {
        guard let label = d.string(forKey: name + ".label") else { return nil }
        return HotkeyCombo(keyCode: UInt32(d.integer(forKey: name + ".key")), modifiers: UInt32(d.integer(forKey: name + ".mods")), label: label)
    }
}
