import AppKit

enum ModifierKeys {
    static let names: [UInt16: String] = [54: "Right ⌘", 55: "Left ⌘", 58: "Left ⌥", 61: "Right ⌥", 59: "Left ⌃", 62: "Right ⌃", 56: "Left ⇧", 60: "Right ⇧", 63: "Fn"]
    static let deviceBits: [UInt16: UInt] = [54: 0x10, 55: 0x08, 58: 0x20, 61: 0x40, 59: 0x01, 62: 0x2000, 56: 0x02, 60: 0x04, 63: 0x800000]
    static let flag: [UInt16: NSEvent.ModifierFlags] = [54: .command, 55: .command, 58: .option, 61: .option, 59: .control, 62: .control, 56: .shift, 60: .shift, 63: .function]

    static func isDown(_ code: UInt16, _ e: NSEvent) -> Bool {
        guard let bit = deviceBits[code] else { return false }
        return e.modifierFlags.rawValue & bit != 0
    }

    static func othersHeld(_ code: UInt16, _ e: NSEvent) -> Bool {
        var f = e.modifierFlags.intersection([.command, .option, .control, .shift, .function])
        if let own = flag[code] { f.remove(own) }
        if let own = flag[code] {
            let sameFamily = deviceBits.filter { flag[$0.key] == own && $0.key != code }.map { $0.value }
            if sameFamily.contains(where: { e.modifierFlags.rawValue & $0 != 0 }) { return true }
        }
        return !f.isEmpty
    }
}

final class ModifierTaps {
    var targets: [UInt32: UInt16] = [:]
    var onPress: ((UInt32) -> Void)?
    var onRelease: ((UInt32) -> Void)?
    var onCancel: ((UInt32) -> Void)?
    var paused = false
    private var active: UInt32?
    private var cancelled = false
    private var monitors: [Any] = []

    func install() {
        let flags: (NSEvent) -> Void = { [weak self] e in self?.flagsChanged(e) }
        let key: (NSEvent) -> Void = { [weak self] _ in self?.interfere() }
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: flags) as Any)
        monitors.append(NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown], handler: key) as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { flags($0); return $0 } as Any)
        monitors.append(NSEvent.addLocalMonitorForEvents(matching: .keyDown) { key($0); return $0 } as Any)
    }

    private func interfere() {
        guard let id = active, !cancelled else { return }
        cancelled = true
        onCancel?(id)
    }

    private func flagsChanged(_ e: NSEvent) {
        if paused { return }
        if let id = active, let code = targets[id] {
            if e.keyCode == code, !ModifierKeys.isDown(code, e) {
                active = nil
                if !cancelled { onRelease?(id) }
                return
            }
            if e.keyCode != code { interfere() }
            return
        }
        for (id, code) in targets where e.keyCode == code && ModifierKeys.isDown(code, e) && !ModifierKeys.othersHeld(code, e) {
            active = id
            cancelled = false
            onPress?(id)
            return
        }
    }
}
