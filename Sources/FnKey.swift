import AppKit

/// Hold fn to talk, or tap it twice to keep listening until the next press. A single quick tap, or fn
/// with another key (fn+Delete, F-keys), does nothing. Other keys are noticed only while fn is down,
/// and never read.
final class FnKey {
    /// At once when fn goes down, before it is clear whether it will be held.
    var onDown: (() -> Void)?
    /// It was only a tap, or fn with another key.
    var onNothing: (() -> Void)?
    var onHold: (() -> Void)?
    var onRelease: (() -> Void)?
    var onDoubleTap: (() -> Void)?
    var onOtherKey: (() -> Void)?
    /// Asked first at every press: true when the press ended a recording, so it starts nothing.
    var onPress: (() -> Bool)?

    static let holdTime = 0.25, betweenTaps = 0.4
    private static let keyCode: UInt16 = 63
    private var fnMonitor: Any?, keyMonitor: Any?
    private var pending: DispatchWorkItem?
    private var isDown = false, holding = false
    private var lastTap: Date?

    /// macOS passes on key presses only once Accessibility is allowed, so wait for that.
    func start() {
        guard AXIsProcessTrusted() else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.start() }
            return
        }
        fnMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] e in
            let others = e.modifierFlags.intersection([.command, .option, .control, .shift])
            if e.keyCode == Self.keyCode, others.isEmpty { self?.fn(down: e.modifierFlags.contains(.function)) }
            else if e.keyCode == Self.keyCode, !e.modifierFlags.contains(.function) { self?.fn(down: false) }
            else { self?.otherKey() }
        }
        Log.write(fnMonitor == nil ? "problem: the fn key can't be watched" : "fn key ready")
    }

    func fn(down: Bool) {
        guard down != isDown else { return }
        isDown = down
        guard down else {
            let wasHolding = holding, wasTap = pending != nil
            reset()
            if wasHolding { onRelease?() } else if wasTap { lastTap = Date(); onNothing?() }
            return
        }
        let second = lastTap.map { Date().timeIntervalSince($0) < Self.betweenTaps } ?? false
        lastTap = nil
        if onPress?() == true { return }
        if second { onDoubleTap?(); return }
        onDown?()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pending = nil; self.holding = true; self.onHold?()
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.holdTime, execute: work)
        keyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in if !LiveTyper.isOurs(e) { self?.otherKey() } }
    }

    func otherKey() {
        lastTap = nil
        let was = holding
        guard was || pending != nil else { return }
        reset()
        if was { onOtherKey?() } else { onNothing?() }
    }

    private func reset() {
        pending?.cancel(); pending = nil; holding = false
        if let k = keyMonitor { NSEvent.removeMonitor(k); keyMonitor = nil }
    }
}
