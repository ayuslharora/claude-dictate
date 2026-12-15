import AppKit

/// Takes Return and Esc from the app in front, only while a recording runs or its text is being written:
/// Return could send a half-written message, and Esc is yours to throw the recording away.
/// Every other key passes through unread.
final class KeyGuard {
    var onReturn: (() -> Void)?
    var onEscape: (() -> Void)?
    private var tap: CFMachPort?

    func take(_ on: Bool) {
        if tap == nil, on { make() }
        if let tap { CGEvent.tapEnable(tap: tap, enable: on) }
    }

    private func make() {
        let me = Unmanaged.passUnretained(self).toOpaque()
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: 1 << CGEventType.keyDown.rawValue, callback: { _, type, event, me in
            let guarding = Unmanaged<KeyGuard>.fromOpaque(me!).takeUnretainedValue()
            if type == .tapDisabledByTimeout { if let t = guarding.tap { CGEvent.tapEnable(tap: t, enable: true) } }
            return type == .keyDown && guarding.takes(event) ? nil : Unmanaged.passUnretained(event)
        }, userInfo: me)
        guard let tap else { Log.write("Return and Esc can't be held back"); return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    }

    func takes(_ e: CGEvent) -> Bool {
        let code = e.getIntegerValueField(.keyboardEventKeycode), isEscape = code == 53
        guard isEscape || code == 36 || code == 76, e.getIntegerValueField(.eventSourceUserData) != LiveTyper.mark,
              e.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]).isEmpty else { return false }
        if e.getIntegerValueField(.keyboardEventAutorepeat) == 0 {
            DispatchQueue.main.async { isEscape ? self.onEscape?() : self.onReturn?() }
        }
        return true
    }
}
