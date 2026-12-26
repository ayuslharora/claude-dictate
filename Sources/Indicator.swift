import AppKit

/// A small glass pill at the bottom of the screen: a wave that follows your voice while the microphone is on,
/// then three dots rolling while the text is finished. Clicks go through it and it never takes the keyboard.
final class Indicator {
    enum Look { case listening, finishing }

    private let loudness = Loudness()
    var heardSound: Bool? { loudness.heardSound }
    private var timer: Timer?
    private var round = 0               // tells a late fade-out that the pill is wanted again
    private let pill = Pill()
    private lazy var panel = makePanel()

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: pill.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false             // the glass brings its own
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.canHide = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isReleasedWhenClosed = false
        p.alphaValue = 0
        p.contentView = pill
        return p
    }

    /// macOS can lose track of a window's Space. The window then counts as shown but is on no screen, for as
    /// long as it lives. So every dictation gets a new one, and so does a pill that went missing midway.
    private func renewPanel() {
        guard !panel.isVisible || !panel.isOnActiveSpace else { return }
        let old = panel
        old.contentView = nil
        old.close()
        panel = makePanel()
    }

    /// Listens for the wave already, without showing anything. show() goes on from here.
    func prepare() { loudness.start() }

    /// `preview` moves the wave by itself, without the microphone.
    func show(_ look: Look?, preview: Bool = false) {
        if let t = timer { t.invalidate(); timer = nil }
        if look != .listening { loudness.stop() }
        round += 1
        guard let look else { hide(); return }
        renewPanel()
        pill.look = look
        if let area = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: (area.midX - pill.frame.width / 2).rounded(), y: area.minY + 24 - Pill.margin))
        }
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }   // started out of sight at login, which hides its windows too
        panel.orderFrontRegardless()
        fade(to: 1)
        guard look == .listening else { return }
        if !preview { loudness.start() }
        var beat = 0.0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, self.timer != nil else { return }
            let p = self.panel
            Log.write("wave \(p.occlusionState.contains(.visible) && p.isOnActiveSpace ? "visible" : "HIDDEN") (app hidden \(NSApp.isHidden), shown \(p.isVisible), this space \(p.isOnActiveSpace), uncovered \(p.occlusionState.contains(.visible)))")
        }
        timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
            beat += 1
            self?.pill.hear(preview ? Float(0.5 + 0.4 * sin(beat * 0.3)) : self?.loudness.next())
        }
        RunLoop.main.add(timer!, forMode: .common)
    }

    private func hide() {
        guard panel.isVisible else { return }
        let mine = round
        fade(to: 0) { [weak self] in if let self, self.round == mine { self.panel.orderOut(nil) } }
    }

    private func fade(to alpha: CGFloat, then: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.18; panel.animator().alphaValue = alpha }, completionHandler: then)
    }
}

final class Pill: NSView {
    static let margin: CGFloat = 24     // room for the glass's own light and shadow
    private static let size = NSSize(width: 62, height: 34)
    private static let bars = 7, barWidth: CGFloat = 3, gap: CGFloat = 2.5, tallest: CGFloat = 20
    private static let dot: CGFloat = 5.5, apart: CGFloat = 11, rise: CGFloat = 8
    private static let orange = NSColor(srgbRed: 1, green: 0.48, blue: 0.16, alpha: 1)
    private let wave = CALayer(), dots = CALayer()
    private var recent = [CGFloat](repeating: 0, count: 64)     // newest first
    private var level: CGFloat = 0

    var look = Indicator.Look.listening { didSet {
        if look == .listening { level = 0; recent = recent.map { _ in 0 }; draw() } else { roll() }
        // One melts into the other.
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.22)
        wave.opacity = look == .listening ? 1 : 0
        dots.opacity = look == .listening ? 0 : 1
        CATransaction.commit()
    } }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: Self.size.width + 2 * Self.margin, height: Self.size.height + 2 * Self.margin))
        let canvas = NSView(frame: NSRect(origin: .zero, size: Self.size))
        canvas.wantsLayer = true
        addGlass(around: canvas)
        for group in [wave, dots] { group.frame = canvas.bounds; canvas.layer?.addSublayer(group) }
        for _ in 0..<Self.bars { wave.addSublayer(Self.light(width: Self.barWidth)) }
        for i in 0..<3 {
            let light = Self.light(width: Self.dot)
            light.frame = CGRect(x: canvas.bounds.midX - Self.dot / 2 + CGFloat(i - 1) * Self.apart, y: canvas.bounds.midY - Self.dot / 2 - Self.rise / 2 + 1,
                                 width: Self.dot, height: Self.dot)
            dots.addSublayer(light)
        }
        dots.opacity = 0
        draw()
    }
    required init?(coder: NSCoder) { nil }

    private static func light(width: CGFloat) -> CALayer {
        let l = CALayer()
        l.backgroundColor = orange.cgColor
        l.cornerRadius = width / 2
        return l
    }

    /// Clear glass: a lens that bends what is behind it towards the rim, with a shine from above,
    /// a faint edge and a soft shadow around it. Where there is no lens, a breath of dark instead.
    private func addGlass(around canvas: NSView) {
        let place = NSRect(x: Self.margin, y: Self.margin, width: Self.size.width, height: Self.size.height)
        let shape = CGPath(roundedRect: canvas.bounds, cornerWidth: place.height / 2, cornerHeight: place.height / 2, transform: nil)
        canvas.frame = place
        func white(_ alpha: CGFloat) -> CGColor { NSColor(white: 1, alpha: alpha).cgColor }

        let shadow = CALayer()
        shadow.frame = canvas.bounds
        shadow.shadowPath = shape
        shadow.shadowOpacity = 0.28
        shadow.shadowRadius = 7
        shadow.shadowOffset = CGSize(width: 0, height: -2)
        let outside = CAShapeLayer(), all = CGMutablePath()     // or it would darken the glass from behind
        all.addRect(canvas.bounds.insetBy(dx: -Self.margin, dy: -Self.margin))
        all.addPath(shape)
        outside.path = all
        outside.fillRule = .evenOdd
        shadow.mask = outside

        let body = Lens.layer(size: place.size) ?? {
            let plain = CAShapeLayer()
            plain.path = shape
            plain.fillColor = NSColor(white: 0, alpha: 0.1).cgColor
            return plain
        }()

        let shine = CAGradientLayer()
        shine.frame = canvas.bounds
        shine.colors = [white(0.14), white(0.02), white(0), white(0.05)]
        shine.locations = [0, 0.42, 0.7, 1]
        shine.startPoint = CGPoint(x: 0.5, y: 1)
        shine.endPoint = CGPoint(x: 0.5, y: 0)
        let inside = CAShapeLayer()
        inside.path = shape
        shine.mask = inside

        let edge = CAGradientLayer()
        edge.frame = canvas.bounds
        edge.colors = [white(0.20), white(0.02), white(0.10)]
        edge.startPoint = CGPoint(x: 0.2, y: 1)
        edge.endPoint = CGPoint(x: 0.8, y: 0)
        let line = CAShapeLayer()
        line.path = CGPath(roundedRect: canvas.bounds.insetBy(dx: 0.5, dy: 0.5), cornerWidth: place.height / 2 - 0.5, cornerHeight: place.height / 2 - 0.5, transform: nil)
        line.fillColor = nil
        line.strokeColor = white(1)
        line.lineWidth = 1
        edge.mask = line

        for layer in [shadow, body, shine, edge] { canvas.layer?.addSublayer(layer) }
        addSubview(canvas)
    }

    // MARK: The wave

    /// Rises at once, sinks gently. Nil: nothing new was heard, so it sinks.
    func hear(_ new: Float?) {
        let target = CGFloat(new ?? 0)
        level += (target - level) * (target > level ? 0.45 : 0.12)
        recent.insert(level, at: 0)
        recent.removeLast()
        draw()
    }

    /// Your voice enters in the middle and runs out to both sides.
    private func draw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let middle = Self.bars / 2, step = Self.barWidth + Self.gap
        let left = (Self.size.width - CGFloat(Self.bars) * step + Self.gap) / 2
        for (i, bar) in (wave.sublayers ?? []).enumerated() {
            let away = abs(i - middle), fade = 1 - 0.55 * CGFloat(away) / CGFloat(middle)
            let height = max(Self.barWidth, recent[away * 4] * fade * Self.tallest)
            bar.frame = CGRect(x: left + CGFloat(i) * step, y: (Self.size.height - height) / 2, width: Self.barWidth, height: height)
        }
        CATransaction.commit()
    }

    // MARK: The dots

    /// A swell rolls through them, first to third. Each glides off and lands without a jolt, and
    /// stretches a little with its speed, like a drop.
    private func roll() {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let length = 0.95, swell = 0.56, delay = 0.17, steps = 60
        for (i, light) in (dots.sublayers ?? []).enumerated() {
            let moves = (0...steps).map { n -> NSValue in
                let t = (Double(n) / Double(steps) - Double(i) * delay) / swell
                guard t > 0, t < 1 else { return NSValue(caTransform3D: CATransform3DIdentity) }
                let height = pow(sin(.pi * t), 2), speed = abs(sin(2 * .pi * t)), stretch = 1 + 0.22 * speed
                let lifted = CATransform3DMakeTranslation(0, Self.rise * height, 0)
                return NSValue(caTransform3D: CATransform3DScale(lifted, 1 / stretch, stretch, 1))
            }
            let roll = CAKeyframeAnimation(keyPath: "transform")
            roll.values = moves
            roll.duration = length
            roll.repeatCount = .infinity
            light.add(roll, forKey: "roll")
        }
    }
}
