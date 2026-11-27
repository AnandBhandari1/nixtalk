import Carbon.HIToolbox
import AppKit

final class Hotkeys {
    static let shared = Hotkeys()
    var onPress: ((UInt32) -> Void)?
    var onRelease: ((UInt32) -> Void)?
    private var refs: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    func install() {
        var types = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let kind = GetEventKind(event)
            DispatchQueue.main.async {
                if kind == UInt32(kEventHotKeyPressed) { Hotkeys.shared.onPress?(hk.id) } else { Hotkeys.shared.onRelease?(hk.id) }
            }
            return noErr
        }, 2, &types, nil, &handler)
    }

    @discardableResult
    func register(_ combos: [HotkeyCombo]) -> [HotkeyCombo] {
        unregisterAll()
        var failed: [HotkeyCombo] = []
        for (i, c) in combos.enumerated() {
            if c.isModifierOnly { continue }
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x4E58544B), id: UInt32(i + 1))
            if RegisterEventHotKey(c.keyCode, c.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                refs.append(ref)
            } else {
                failed.append(c)
            }
        }
        return failed
    }

    func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
    }

    static func carbonModifiers(_ f: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if f.contains(.command) { m |= UInt32(cmdKey) }
        if f.contains(.option) { m |= UInt32(optionKey) }
        if f.contains(.control) { m |= UInt32(controlKey) }
        if f.contains(.shift) { m |= UInt32(shiftKey) }
        return m
    }
}
