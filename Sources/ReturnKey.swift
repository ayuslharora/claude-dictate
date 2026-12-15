import AppKit

/// Takes the Return key from the app in front, only while a recording runs or its text is being written,
/// so that it can't send a half-written message. Every other key passes through unread.
final class ReturnKey {
    var onPress: (() -> Void)?
    private var tap: CFMachPort?

    func take(_ on: Bool) {
        if tap == nil, on { make() }
        if let tap { CGEvent.tapEnable(tap: tap, enable: on) }
    }

    private func make() {
        let me = Unmanaged.passUnretained(self).toOpaque()
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: 1 << CGEventType.keyDown.rawValue, callback: { _, type, event, me in
            let key = Unmanaged<ReturnKey>.fromOpaque(me!).takeUnretainedValue()
            if type == .tapDisabledByTimeout { if let t = key.tap { CGEvent.tapEnable(tap: t, enable: true) } }
            return type == .keyDown && key.takes(event) ? nil : Unmanaged.passUnretained(event)
        }, userInfo: me)
        guard let tap else { Log.write("the Return key can't be held back"); return }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(nil, tap, 0), .commonModes)
    }

    func takes(_ e: CGEvent) -> Bool {
        let code = e.getIntegerValueField(.keyboardEventKeycode)
        guard code == 36 || code == 76, e.getIntegerValueField(.eventSourceUserData) != LiveTyper.mark,
              e.flags.intersection([.maskCommand, .maskControl, .maskAlternate, .maskShift]).isEmpty else { return false }
        if e.getIntegerValueField(.keyboardEventAutorepeat) == 0 { DispatchQueue.main.async { self.onPress?() } }
        return true
    }
}
