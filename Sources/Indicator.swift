import AppKit

/// A small pill at the bottom of the screen: a wave that follows your voice while the microphone is on,
/// then "Finishing". Clicks go through it and it never takes the keyboard.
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
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return p
    }()

    func show(_ look: Look?) {
        if timer != nil { timer?.invalidate(); timer = nil; loudness.stop() }
        guard let look else { panel.orderOut(nil); return }
        let pill = Pill(look)
        panel.setContentSize(pill.frame.size)       // first: the panel stretches its view to its own size
        panel.contentView = pill
        if let area = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: (area.midX - pill.frame.width / 2).rounded(), y: area.minY + 24))
        }
        panel.orderFrontRegardless()
        panel.invalidateShadow()
        guard look == .listening else { return }
        loudness.start()
        timer = Timer(timeInterval: 1 / 50, repeats: true) { [weak self, weak pill] _ in pill?.hear(self?.loudness.next()) }
        RunLoop.main.add(timer!, forMode: .common)
    }
}

final class Pill: NSView {
    private static let size = NSSize(width: 124, height: 34)
    private static let bars = 17, barWidth: CGFloat = 3, gap: CGFloat = 2.5, tallest: CGFloat = 22
    private var wave: [CALayer] = []
    private var recent = [CGFloat](repeating: 0, count: 64)     // newest first
    private var level: CGFloat = 0

    init(_ look: Indicator.Look) {
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        layer?.backgroundColor = NSColor(white: 0.1, alpha: 0.95).cgColor
        layer?.cornerRadius = Self.size.height / 2
        layer?.borderWidth = 1
        layer?.borderColor = NSColor(white: 1, alpha: 0.18).cgColor     // keeps its edge on a black window
        if look == .finishing {
            let font = NSFont.systemFont(ofSize: 13, weight: .medium)
            let text = NSAttributedString(string: "Finishing", attributes: [.font: font, .foregroundColor: NSColor.white])
            let label = CATextLayer(), size = text.size()
            label.string = text
            label.contentsScale = 2
            label.frame = CGRect(x: (bounds.width - ceil(size.width)) / 2, y: (bounds.height - ceil(size.height)) / 2,
                                 width: ceil(size.width), height: ceil(size.height))
            layer?.addSublayer(label)
            return
        }
        for _ in 0..<Self.bars {
            let bar = CALayer()
            bar.backgroundColor = NSColor.white.cgColor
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
