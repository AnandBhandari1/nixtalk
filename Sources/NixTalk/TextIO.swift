import AppKit
import ApplicationServices

enum TextIO {
    static func log(_ s: String) {
        let fm = FileManager.default
        let url = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/NixTalk.log")
        let line = "\(Date()) \(s)\n"
        if let attrs = try? fm.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? UInt64, size > 512 * 1024 {
            try? fm.removeItem(at: url)
        }
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(Data(line.utf8))
            try? h.close()
        } else {
            fm.createFile(atPath: url.path, contents: Data(line.utf8), attributes: [.posixPermissions: 0o600])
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
        log("paste \(text.count) chars, trusted=\(trusted)")
        let saved = snapshot()
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        pb.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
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

    static func autoCorrect(_ text: String) -> String {
        let sc = NSSpellChecker.shared
        let types = NSTextCheckingResult.CheckingType.correction.rawValue | NSTextCheckingResult.CheckingType.spelling.rawValue
        let results = sc.check(text, range: NSRange(location: 0, length: (text as NSString).length), types: types, options: [:], inSpellDocumentWithTag: 0, orthography: nil, wordCount: nil)
        var out = text as NSString
        for r in results.reversed() {
            var rep = r.replacementString
            if rep == nil, r.resultType == .spelling { rep = sc.correction(forWordRange: r.range, in: text, language: sc.language(), inSpellDocumentWithTag: 0) }
            if let rep { out = out.replacingCharacters(in: r.range, with: rep) as NSString }
        }
        return out as String
    }
}
