import AppKit

/// A small pill at the bottom of the screen: a wave that follows your voice while the microphone is on,
/// then three dots while the text is finished. Clicks go through it and it never takes the keyboard.
final class Indicator {
    enum Look { case listening, finishing }

    private let loudness = Loudness()
    private var timer: Timer?
    private lazy var panel: NSPanel = {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.canHide = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return p
    }()

    /// `preview` moves the wave by itself, without the microphone.
    func show(_ look: Look?, preview: Bool = false) {
        if timer != nil { timer?.invalidate(); timer = nil; loudness.stop() }
        guard let look else { panel.orderOut(nil); return }
        let pill = Pill(look)
        panel.setContentSize(pill.frame.size)       // first: the panel stretches its view to its own size
        panel.contentView = pill
        if let area = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: (area.midX - pill.frame.width / 2).rounded(), y: area.minY + 24))
        }
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }   // started out of sight at login, which hides its windows too
        panel.orderFrontRegardless()
        panel.invalidateShadow()
        guard look == .listening else { return }
        if !preview { loudness.start() }
        var beat = 0.0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.timer != nil else { return }
            let p = self.panel
            Log.write("wave \(p.occlusionState.contains(.visible) && p.isOnActiveSpace ? "visible" : "HIDDEN") (app hidden \(NSApp.isHidden), shown \(p.isVisible), this space \(p.isOnActiveSpace), uncovered \(p.occlusionState.contains(.visible)))")
        }
        timer = Timer(timeInterval: 1 / 50, repeats: true) { [weak self, weak pill] _ in
            beat += 1
            pill?.hear(preview ? Float(0.5 + 0.4 * sin(beat * 0.35)) : self?.loudness.next())
        }
        RunLoop.main.add(timer!, forMode: .common)
    }
}

final class Pill: NSView {
    private static let size = NSSize(width: 62, height: 34)
    private static let bars = 7, barWidth: CGFloat = 3, gap: CGFloat = 2.5, tallest: CGFloat = 22
    private static let orange = NSColor(srgbRed: 1, green: 0.55, blue: 0.26, alpha: 1)
    private static let beige = NSColor(srgbRed: 0.91, green: 0.83, blue: 0.71, alpha: 1)
    private var wave: [CALayer] = []
    private var recent = [CGFloat](repeating: 0, count: 64)     // newest first
    private var level: CGFloat = 0

    init(_ look: Indicator.Look) {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0.1, alpha: 0.95).cgColor
        layer?.cornerRadius = Self.size.height / 2
        layer?.borderWidth = 1.5
        layer?.borderColor = (look == .listening ? Self.orange : Self.beige).cgColor    // stands out on a dark window
        if look == .finishing {
            let dot: CGFloat = 5, apart: CGFloat = 11
            for i in 0..<3 {
                let light = CALayer()
                light.frame = CGRect(x: bounds.midX - dot / 2 + CGFloat(i - 1) * apart, y: bounds.midY - dot / 2, width: dot, height: dot)
                light.cornerRadius = dot / 2
                light.backgroundColor = Self.beige.cgColor
                if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    let pulse = CABasicAnimation(keyPath: "opacity")
                    pulse.fromValue = 1; pulse.toValue = 0.3; pulse.duration = 0.45
                    pulse.autoreverses = true; pulse.repeatCount = .infinity
                    pulse.timeOffset = 0.9 - Double(i) * 0.2
                    light.add(pulse, forKey: nil)
                }
                layer?.addSublayer(light)
            }
            return
        }
        for _ in 0..<Self.bars {
            let bar = CALayer()
            bar.backgroundColor = Self.orange.cgColor
            bar.cornerRadius = Self.barWidth / 2
            layer?.addSublayer(bar)
            wave.append(bar)
        }
        draw()
    }
    required init?(coder: NSCoder) { nil }

    /// Rises at once, sinks gently. Nil: nothing new was heard, so it sinks.
    func hear(_ new: Float?) {
        let target = CGFloat(new ?? 0)
        level += (target - level) * (target > level ? 0.6 : 0.16)
        recent.insert(level, at: 0)
        recent.removeLast()
        draw()
    }

    /// Your voice enters in the middle and runs out to both sides.
    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let middle = Self.bars / 2, step = Self.barWidth + Self.gap
        let left = (bounds.width - CGFloat(Self.bars) * step + Self.gap) / 2
        for (i, bar) in wave.enumerated() {
            let away = abs(i - middle), fade = 1 - 0.55 * CGFloat(away) / CGFloat(middle)
            let height = max(Self.barWidth, recent[away * 3] * fade * Self.tallest)
            bar.frame = CGRect(x: left + CGFloat(i) * step, y: (bounds.height - height) / 2, width: Self.barWidth, height: height)
        }
        CATransaction.commit()
    }
}
