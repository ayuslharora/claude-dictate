// Films the README's pictures: the app's real pill and Hindi converter, over a message drawn here.
// Only the two windows this program opens are in the picture. The voice is made up. See demo.sh.
import AppKit

enum Log { static func write(_ s: String) {} }
/// Stands in for the microphone: loud on each word, quiet between them.
final class Loudness {
    static var speaking = false
    private var t = 0.0
    func start() {}
    func stop() {}
    func next() -> Float? {
        t += 1 / 60
        guard Loudness.speaking else { return 0.02 }
        let word = pow(abs(sin(t * 5.3)), 0.7), voice = 0.62 + 0.38 * sin(t * 23) * sin(t * 7.1)
        return Float(0.12 + 0.85 * word * voice)
    }
}

let navy = NSColor(srgbRed: 0.07, green: 0.11, blue: 0.30, alpha: 1)
let sky = NSColor(srgbRed: 0.80, green: 0.85, blue: 1.00, alpha: 1)
let letter = NSColor(srgbRed: 0.71, green: 0.78, blue: 0.99, alpha: 1)
let close = CommandLine.arguments[2] == "close"      // only the pill, over text for its glass to bend
let quiet = NSColor(srgbRed: 0.27, green: 0.33, blue: 0.58, alpha: 1)

final class Scene: NSView {
    var to = "Team", text = "", said = "", down = false, cursor = true
    override var isFlipped: Bool { true }

    override func draw(_ r: NSRect) {
        sky.setFill(); r.fill()
        if close {
            let lines = ["raha hoon, khana mat banana, main", "ghar aa raha hoon, khana mat ban", "main ghar aa raha hoon, khana ma", "khana mat banana, main ghar aa ra", "aa raha hoon, khana mat banana, m"]
            for (i, line) in lines.enumerated() { put(line, -14, 8 + CGFloat(i) * 21, 15, .medium, navy.withAlphaComponent(0.8)) }
            return
        }
        // Hindi goes in, English letters come out.
        put("क", 70, 78, 290, .bold, letter); put("k", 356, 78, 290, .bold, letter)
        put("To", 40, 30, 17, .regular, quiet); put(to, 66, 30, 17, .semibold, navy)
        let body = NSMutableParagraphStyle(); body.lineSpacing = 5
        let words = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 31, weight: .semibold), .foregroundColor: navy, .paragraphStyle: body])
        let store = NSTextStorage(attributedString: words.length == 0 ? NSAttributedString(string: " ", attributes: [.font: NSFont.systemFont(ofSize: 31, weight: .semibold)]) : words)
        let layout = NSLayoutManager(), box = NSTextContainer(size: NSSize(width: 565, height: 200))
        box.lineFragmentPadding = 0; layout.addTextContainer(box); store.addLayoutManager(layout)
        let glyphs = layout.glyphRange(for: box); layout.drawGlyphs(forGlyphRange: glyphs, at: NSPoint(x: 40, y: 60))
        if cursor {
            let last = layout.boundingRect(forGlyphRange: NSRange(location: max(0, glyphs.length - 1), length: 1), in: box)
            navy.setFill(); NSRect(x: 40 + (text.isEmpty ? 0 : last.maxX + 3), y: 61 + last.minY, width: 2.5, height: 37).fill()
        }
        // The fn key.
        let key = NSRect(x: 40, y: 248 + (down ? 4 : 0), width: 62, height: 58)
        navy.withAlphaComponent(0.35).setFill(); NSBezierPath(roundedRect: NSRect(x: 40, y: 254, width: 62, height: 58), xRadius: 11, yRadius: 11).fill()
        (down ? NSColor(srgbRed: 0.20, green: 0.27, blue: 0.56, alpha: 1) : navy).setFill(); NSBezierPath(roundedRect: key, xRadius: 11, yRadius: 11).fill()
        put("fn", key.minX + 33, key.minY + 6, 17, .medium, .white)
        if let globe = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 15, weight: .medium).applying(.init(paletteColors: [.white]))) {
            globe.draw(in: NSRect(x: key.minX + 9, y: key.maxY - 26, width: 17, height: 17), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        if !said.isEmpty {
            put("You say", 388, 246, 13, .regular, quiet)
            (said as NSString).draw(with: NSRect(x: 388, y: 264, width: 226, height: 44), options: .usesLineFragmentOrigin, attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .medium), .foregroundColor: navy])
        }
    }
    private func put(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ w: NSFont.Weight, _ c: NSColor) {
        (s as NSString).draw(at: NSPoint(x: x, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: w), .foregroundColor: c])
    }
}

let app = NSApplication.shared; app.setActivationPolicy(.accessory)
let out = CommandLine.arguments[1]
let screen = NSScreen.main!, size = close ? NSSize(width: 190, height: 116) : NSSize(width: 640, height: 336)
let frame = NSRect(x: (screen.visibleFrame.midX - size.width / 2).rounded(), y: screen.visibleFrame.minY - (close ? 17 : 18), width: size.width, height: size.height)
let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
window.level = NSWindow.Level(NSWindow.Level.statusBar.rawValue - 1); window.ignoresMouseEvents = true
let scene = Scene(frame: NSRect(origin: .zero, size: size)); window.contentView = scene; window.orderFrontRegardless()
let pill = Indicator()

func at(_ t: Double, _ work: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + t) { work(); scene.needsDisplay = true } }
/// One dictation: words as /voice hears them, then the finished text.
func dictate(from t: Double, to: String, say: String, hear: [String], final: String) -> Double {
    at(t) { scene.to = to; scene.text = ""; scene.said = ""; scene.down = false }
    at(t + 0.6) { scene.down = true }
    at(t + 0.85) { pill.show(.listening); scene.said = say; Loudness.speaking = true }
    for (i, words) in hear.enumerated() { at(t + 1.35 + Double(i) * 0.3) { scene.text = words } }
    let end = t + 1.35 + Double(hear.count) * 0.3 + 0.2
    at(end) { Loudness.speaking = false; scene.down = false; pill.show(.finishing) }
    at(end + 1.35) { scene.text = final; pill.show(nil) }
    return end + 3.1
}
func growing(_ s: String) -> [String] { let w = s.split(separator: " "); return (1...w.count).map { w[0..<$0].joined(separator: " ") } }

let first = ["I'm", "I'm running", "I'm running then", "I'm running ten minutes"] + growing("late so please start without me").map { "I'm running ten minutes " + $0 }
let second = growing("मैं घर आ रहा हूँ खाना मत बनाना").map(Romanise.text)
var end = 6.0
if close {
    at(0) { Loudness.speaking = true; pill.show(.listening) }
    at(3) { pill.show(.finishing) }
} else {
    end = dictate(from: 0, to: "Team", say: "“I'm running ten minutes late, so please start without me.”", hear: first, final: "I'm running ten minutes late, so please start without me.")
    end = dictate(from: end, to: "Maa", say: "“मैं घर आ रहा हूँ, खाना मत बनाना”", hear: second, final: "main ghar aa raha hoon, khana mat banana")
}

typealias Shot = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
let shot = unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), "CGWindowListCreateImageFromArray"), to: Shot.self)
let files = DispatchQueue(label: "files", attributes: .concurrent), waiting = DispatchGroup()
let area = CGRect(x: frame.minX, y: screen.frame.height - frame.maxY, width: size.width, height: size.height)
var n = 0
func film() {
    let panel = app.windows.first { $0 is NSPanel && $0.isVisible }
    var ids = ([panel, window].compactMap { $0 }).map { UnsafeRawPointer(bitPattern: UInt($0.windowNumber)) }
    if let image = shot(area, CFArrayCreate(nil, &ids, ids.count, nil)!, 0)?.takeRetainedValue() {
        let file = URL(fileURLWithPath: out + String(format: "/%04d.png", n))
        files.async(group: waiting) { try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: file) }
    }
    n += 1
}
at(0) {
    let start = Date()
    let timer = Timer(timeInterval: 1 / 20, repeats: true) { _ in
        scene.cursor = scene.down || Date().timeIntervalSince(start).truncatingRemainder(dividingBy: 1) < 0.6
        scene.needsDisplay = true; film()
    }
    RunLoop.main.add(timer, forMode: .common)
}
at(end) { waiting.wait(); print("\(n) frames in \(end) s"); exit(0) }
app.run()
