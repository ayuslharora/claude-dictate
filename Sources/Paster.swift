import AppKit
import ApplicationServices

/// Puts text at the cursor of the app in front: copy, Cmd+V, then give your clipboard back.
enum Paster {
    @discardableResult
    static func requestAccess() -> Bool {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
    }

    static func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    /// False when macOS won't let us press keys; the text is then left on the clipboard.
    static func paste(_ text: String) -> Bool {
        let board = NSPasteboard.general
        let before = (board.pasteboardItems ?? []).map { item -> NSPasteboardItem in
            let copy = NSPasteboardItem()
            for t in item.types { if let d = item.data(forType: t) { copy.setData(d, forType: t) } }
            return copy
        }
        board.clearContents()
        board.setString(text, forType: .string)
        guard AXIsProcessTrusted() else { return false }
        board.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        let ours = board.changeCount
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: 0x09, keyDown: down)
            e?.flags = .maskCommand
            e?.post(tap: .cghidEventTap)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            guard board.changeCount == ours else { return }     // you copied something meanwhile
            board.clearContents()
            if !before.isEmpty { board.writeObjects(before) }
        }
        return true
    }

    /// The last guard against Hindi script, for when Claude couldn't convert it. Clumsier.
    static func inEnglishLetters(_ s: String) -> String {
        guard Romanise.hasHindi(s) else { return s }
        Log.write("used the fallback conversion")
        return Romanise.text(s)
    }
}
