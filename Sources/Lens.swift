import AppKit

/// The bending of light in macOS's own glass, without its blur, which can't be turned off there.
/// These parts of Core Animation are Apple's private ones. If a macOS update changes them, `layer` is nil
/// and the pill goes without.
enum Lens {
    private static let bend = 17.0      // how strongly the rim bends what is behind it
    private static let depth = 10.0     // how far in from the rim it does, in points; the middle stays clear

    static func layer(size: CGSize) -> CALayer? {
        guard #available(macOS 26, *),
              let backdrop = make("CABackdropLayer"), let shape = make("CASDFLayer"), let element = make("CASDFElementLayer"),
              let effect = (NSClassFromString("CASDFOutputEffect") as? NSObject.Type)?.init(),
              let glass = filter("glassBackground", [
                "inputSourceSublayerName": "@0",
                "inputInnerRefractionAmount": -bend, "inputInnerRefractionHeight": depth,
                "inputFaceOpacity": 1, "inputFaceColorMatrixWhite": 0.93, "inputFaceColorMatrixBlack": 0, "inputFaceColorMatrixSaturation": 1.1,
                // Everything else Apple's glass does is off. Left out, these don't count as zero.
                "inputBlurRadius": 0,
                "inputBlurOpacity0": 0, "inputBlurOpacity1": 0, "inputBlurOpacity2": 0, "inputBlurOpacity3": 0, "inputBlurOpacity4": 0,
                "inputOuterRefractionAmount": 0, "inputOuterRefractionHeight": 0, "inputRefractionOpacity": 0,
                "inputBleedAmount": 0, "inputBleedHeight": 0, "inputBleedOpacity": 0, "inputBleedBlurRadius": 0,
                "inputShadowAmount": 0, "inputShadowHeight": 0, "inputShadowOpacity": 0, "inputShadowRadius": 0,
                "inputShadowBlurRadius": 0, "inputSDRShadowOpacity": 0,
              ]) else { return nil }
        let bounds = CGRect(origin: .zero, size: size)

        // The shape the light bends around: a distance from the rim at every point.
        element.frame = bounds
        element.cornerRadius = size.height / 2
        element.cornerCurve = .continuous
        shape.frame = bounds
        shape.name = "@0"
        guard set(effect, ["minimum": -10000, "maximum": 1]), set(shape, ["effect": effect]) else { return nil }
        shape.addSublayer(element)

        backdrop.frame = bounds
        // Full sharpness (Apple's glass uses half), and a look past the rim for the light that bends in from there.
        guard set(backdrop, ["scale": 1, "marginWidth": 40]) else { return nil }
        backdrop.addSublayer(shape)
        backdrop.filters = [glass]
        return backdrop
    }

    private static func make(_ name: String) -> CALayer? { (NSClassFromString(name) as? CALayer.Type)?.init() }

    /// False when one of the settings doesn't exist (asking for it anyway would crash).
    private static func set(_ object: NSObject, _ values: [String: Any]) -> Bool {
        for (key, value) in values {
            guard object.responds(to: NSSelectorFromString("set" + key.prefix(1).uppercased() + key.dropFirst() + ":")) else { return false }
            object.setValue(value, forKey: key)
        }
        return true
    }

    private static func filter(_ type: String, _ values: [String: Any]) -> NSObject? {
        let named = NSSelectorFromString("filterWithType:"), keys = NSSelectorFromString("inputKeys")
        guard let kind = NSClassFromString("CAFilter") as? NSObject.Type, kind.responds(to: named),
              let filter = kind.perform(named, with: type)?.takeUnretainedValue() as? NSObject, filter.responds(to: keys),
              let known = filter.perform(keys)?.takeUnretainedValue() as? [String], Set(values.keys).isSubset(of: known) else { return nil }
        for (key, value) in values { filter.setValue(value, forKey: key) }
        return filter
    }
}
