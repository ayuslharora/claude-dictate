import AppKit

/// A small pill at the bottom of the screen: a wave that follows your voice while the microphone is on,
/// then three bouncing dots while the text is finished. Clicks go through it and it never takes the keyboard.
final class Indicator {
    enum Look { case listening, finishing }

    private let loudness = Loudness()
    private var timer: Timer?
    private lazy var panel: NSPanel = {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false                         // the glass brings its own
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
    private var wave: [CALayer] = []
    private var recent = [CGFloat](repeating: 0, count: 64)     // newest first
    private var level: CGFloat = 0

    init(_ look: Indicator.Look) {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        let canvas = NSView(frame: bounds)
        canvas.wantsLayer = true
        addGlass(around: canvas)
        let layer = canvas.layer
        if look == .finishing {
            let dot: CGFloat = 5, apart: CGFloat = 11
            for i in 0..<3 {
                let light = CALayer()
                light.frame = CGRect(x: bounds.midX - dot / 2 + CGFloat(i - 1) * apart, y: bounds.midY - dot / 2, width: dot, height: dot)
                light.cornerRadius = dot / 2
                light.backgroundColor = Self.orange.cgColor
                if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                    // One after the other: each goes up and down in its own part of the round.
                    let bounce = CAKeyframeAnimation(keyPath: "position.y"), low = light.position.y, start = Double(i) * 0.22
                    bounce.values = [low, low, low + 7, low, low]
                    bounce.keyTimes = [0, start, start + 0.17, start + 0.34, 1].map { NSNumber(value: $0) }
                    bounce.timingFunctions = [.linear, .easeOut, .easeIn, .linear].map { CAMediaTimingFunction(name: $0) }
                    bounce.duration = 0.9
                    bounce.repeatCount = .infinity
                    light.add(bounce, forKey: nil)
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

    /// See-through, with a little dark in it so that the orange shows on a white page too.
    private func addGlass(around canvas: NSView) {
        let radius = Self.size.height / 2
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView(frame: bounds)
            glass.style = .clear
            glass.cornerRadius = radius
            glass.tintColor = NSColor(white: 0, alpha: 0.35)
            glass.contentView = canvas
            addSubview(glass)
        } else {
            let blur = NSVisualEffectView(frame: bounds)
            blur.material = .hudWindow
            blur.blendingMode = .behindWindow
            blur.state = .active
            blur.appearance = NSAppearance(named: .vibrantDark)
            blur.wantsLayer = true
            blur.layer?.cornerRadius = radius
            blur.layer?.masksToBounds = true
            blur.addSubview(canvas)
            addSubview(blur)
        }
    }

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
