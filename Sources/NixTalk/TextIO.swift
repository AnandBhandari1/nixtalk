import AppKit
import ApplicationServices

enum TextIO {
    struct Selection {
        var text: String
        var rect: NSRect?
    }

    static func log(_ s: String) {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/NixTalk.log")
        let line = "\(Date()) \(s)\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(Data(line.utf8))
            try? h.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    static func postKey(_ key: CGKeyCode, flags: CGEventFlags) {
        let src = CGEventSource(stateID: .hidSystemState)
        let down = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: true)
        let up = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: false)
        down?.flags = flags
        up?.flags = flags
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    static func snapshot() -> [NSPasteboardItem] {
        (NSPasteboard.general.pasteboardItems ?? []).map { item in
            let copy = NSPasteboardItem()
            for t in item.types { if let d = item.data(forType: t) { copy.setData(d, forType: t) } }
            return copy
        }
    }

    static func restore(_ items: [NSPasteboardItem]) {
        let pb = NSPasteboard.general
        pb.clearContents()
        if !items.isEmpty { pb.writeObjects(items) }
    }

    static func paste(_ text: String) {
        guard !text.isEmpty else { log("paste skipped: empty text"); return }
        let trusted = AXIsProcessTrusted()
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
        log("paste \(text.count) chars, trusted=\(trusted), front=\(front)")
        let saved = snapshot()
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        guard trusted else {
            NSSound.beep()
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            AXIsProcessTrustedWithOptions(opts)
            return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            postKey(CGKeyCode(9), flags: .maskCommand)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { restore(saved) }
        }
    }

    static func focusedElement() -> AXUIElement? {
        let sys = AXUIElementCreateSystemWide()
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(sys, kAXFocusedUIElementAttribute as CFString, &v) == .success, let v else { return nil }
        return (v as! AXUIElement)
    }

    static func selectionRect(_ el: AXUIElement) -> NSRect? {
        var range: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, kAXSelectedTextRangeAttribute as CFString, &range) == .success, let range else { return nil }
        var bounds: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(el, kAXBoundsForRangeParameterizedAttribute as CFString, range, &bounds) == .success, let bounds else { return nil }
        var r = CGRect.zero
        guard AXValueGetValue(bounds as! AXValue, .cgRect, &r), r.width > 0 || r.height > 0 else { return nil }
        let h = NSScreen.screens.first?.frame.height ?? 0
        return NSRect(x: r.minX, y: h - r.maxY, width: r.width, height: r.height)
    }

    static func readSelection(completion: @escaping (Selection?) -> Void) {
        if let el = focusedElement() {
            var v: CFTypeRef?
            if AXUIElementCopyAttributeValue(el, kAXSelectedTextAttribute as CFString, &v) == .success, let s = v as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                completion(Selection(text: s, rect: selectionRect(el)))
                return
            }
        }
        let saved = snapshot()
        let pb = NSPasteboard.general
        let before = pb.changeCount
        postKey(CGKeyCode(8), flags: .maskCommand)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            let s = pb.changeCount != before ? pb.string(forType: .string) : nil
            restore(saved)
            if let s, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                completion(Selection(text: s, rect: nil))
            } else {
                completion(nil)
            }
        }
    }
}
