import AppKit
import ApplicationServices

/// Types words at your cursor while you are still talking, and corrects them as /voice changes its mind.
/// It never touches your clipboard, and deletes only what it typed itself: once you click, type or switch apps, it stops for that recording.
final class LiveTyper {
    /// Marks our own key presses, so they aren't taken for yours.
    static let mark: Int64 = 0x44494354
    static func isOurs(_ e: NSEvent) -> Bool { e.cgEvent?.getIntegerValueField(.eventSourceUserData) == mark }

    @discardableResult
    static func requestAccess() -> Bool {
        AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary)
    }

    private(set) var typed = ""         // what stands at the cursor, once the queue is done
    private(set) var interrupted = false
    private(set) var nowhere = false    // no text box to type in; macOS would beep at every letter
    private var app: pid_t = 0
    private var watch: Any?
    private let queue = DispatchQueue(label: "typing")
    private let source: CGEventSource? = {
        let s = CGEventSource(stateID: .privateState)   // not mixed with the fn key you're holding
        s?.userData = mark
        return s
    }()

    func begin() {
        end()
        typed = ""; interrupted = false; nowhere = false; lead = nil
        app = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
        watch = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown]) { [weak self] e in
            if !Self.isOurs(e) { self?.interrupted = true }
        }
    }

    func end() {
        if let w = watch { NSEvent.removeMonitor(w); watch = nil }
    }

    /// Makes the typed words read `words`. False when it had to stop; nothing is typed then.
    @discardableResult
    func show(_ words: String) -> Bool {
        if NSWorkspace.shared.frontmostApplication?.processIdentifier != app { interrupted = true }
        guard !interrupted, AXIsProcessTrusted() else { return false }
        if typed.isEmpty, !words.isEmpty {
            nowhere = Self.noTextBox(in: app)
            if nowhere { return false }
        }
        if lead == nil { lead = space() }
        let text = words.isEmpty ? "" : lead! + words
        guard text != typed else { return true }
        let same = zip(typed, text).prefix { $0 == $1 }.count
        let before = typed, remove = typed.count - same, add = String(text.dropFirst(same))
        typed = text
        queue.async { [self] in
            if remove > 0, Self.textBeforeCursor(before.utf16.count).map({ Self.plain($0) != Self.plain(before) }) ?? false {
                DispatchQueue.main.async { self.interrupted = true }    // the app changed our words
                return
            }
            for _ in 0..<remove { press(0x33) }
            // One letter per key, like a keyboard. Several at once come out repeated in VS Code's terminal,
            // which needs a pause around the few (emoji) that can't be sent as one.
            for c in add {
                let single = c.utf16.count == 1
                if !single { usleep(60_000) }
                press(0, String(c))
                if !single { usleep(60_000) }
            }
        }
        return true
    }

    // MARK: Is there a text box?

    /// True only when the app clearly says that something other than text is selected. Many apps don't say,
    /// or say it wrongly (browsers, VS Code, some terminals): those get the words anyway.
    static func noTextBox(in app: pid_t) -> Bool {
        let running = NSRunningApplication(processIdentifier: app)
        if isChromium(running?.bundleURL) { return false }
        let front = AXUIElementCreateApplication(app)
        AXUIElementSetMessagingTimeout(front, 0.3)
        var el: CFTypeRef?, role: CFTypeRef?, names: CFArray?
        guard AXUIElementCopyAttributeValue(front, kAXFocusedUIElementAttribute as CFString, &el) == .success, let el else { return false }
        let field = el as! AXUIElement
        guard AXUIElementCopyAttributeNames(field, &names) == .success, let names = names as? [String],
              AXUIElementCopyAttributeValue(field, kAXRoleAttribute as CFString, &role) == .success, let role = role as? String
        else { return false }
        if names.contains(kAXSelectedTextRangeAttribute) || ["AXTextField", "AXTextArea", "AXComboBox", "AXWebArea"].contains(role) { return false }
        // Other makers' terminals may offer nothing but their window.
        if ["AXWindow", "AXUnknown"].contains(role) { return running?.bundleIdentifier?.hasPrefix("com.apple.") ?? false }
        return true
    }

    /// Chrome, Brave, Edge, and apps made with Electron.
    private static func isChromium(_ app: URL?) -> Bool {
        guard let dir = app?.appendingPathComponent("Contents/Frameworks").path,
              let all = try? FileManager.default.contentsOfDirectory(atPath: dir) else { return false }
        return all.contains { $0.hasSuffix(" Framework.framework") }
    }

    // MARK: A space after what's already there

    private var lead: String?           // decided once, before the first word
    private var last: (end: Date, app: pid_t)?

    /// Call when a dictation is complete, so the next one can tell that it follows on.
    func remember(sent: Bool) {
        last = sent ? nil : (Date(), NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0)
    }

    /// " " when the new words would stick to the text before them.
    func space() -> String {
        switch Self.beforeCursor() {
        case .letter(let c): return c.isLetter || c.isNumber || ".,!?;:)]}%…।".contains(c) ? " " : ""
        // Terminals don't say what is there, and may wrongly call it empty. Then go by whether you
        // pressed a key or clicked since the last dictation (when that was, not what it was).
        case .unknown: return followsOn ? " " : ""
        }
    }

    private var followsOn: Bool {
        guard let last, NSWorkspace.shared.frontmostApplication?.processIdentifier == last.app else { return false }
        let since = Date().timeIntervalSince(last.end)
        return [CGEventType.keyDown, .leftMouseDown, .rightMouseDown].allSatisfy {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) > since
        }
    }

    private enum Before { case letter(Character), unknown }
    private static func beforeCursor() -> Before { (text(before: 1)?.last).map { .letter($0) } ?? .unknown }

    /// Runs on the main thread once every key has been pressed.
    func whenDone(_ work: @escaping () -> Void) {
        queue.async { usleep(60_000); DispatchQueue.main.async(execute: work) }
    }

    /// For the Return you pressed while the text was still being written.
    func pressReturn() { queue.async { usleep(120_000); self.press(0x24, "\r") } }

    /// Apps may capitalise or curl quotes as we type; the number of letters stays the same.
    private static func plain(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: "[\u{2018}\u{2019}]", with: "'", options: .regularExpression)
            .replacingOccurrences(of: "[\u{201C}\u{201D}]", with: "\"", options: .regularExpression)
    }

    private func press(_ key: CGKeyCode, _ text: String? = nil) {
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { return }
            if let text { let u = Array(text.utf16); e.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u) }
            e.flags = []
            e.post(tap: .cghidEventTap)
        }
        usleep(1500)
    }

    /// Nil when the app doesn't say (many don't): then we rely on having counted our own letters.
    private static func textBeforeCursor(_ length: Int) -> String? {
        usleep(40_000)                  // let the app take the last letters in
        return text(before: length)
    }

    private static func text(before length: Int) -> String? {
        var el: CFTypeRef?, sel: CFTypeRef?, out: CFTypeRef?
        let all = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(all, 0.3)
        guard AXUIElementCopyAttributeValue(all, kAXFocusedUIElementAttribute as CFString, &el) == .success, let el else { return nil }
        let field = el as! AXUIElement
        var at = CFRange()
        guard AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &sel) == .success, let sel,
              AXValueGetValue(sel as! AXValue, .cfRange, &at), at.location >= length else { return nil }
        var want = CFRange(location: at.location - length, length: length)
        guard let range = AXValueCreate(.cfRange, &want),
              AXUIElementCopyParameterizedAttributeValue(field, kAXStringForRangeParameterizedAttribute as CFString, range, &out) == .success
        else { return nil }
        return out as? String
    }
}
