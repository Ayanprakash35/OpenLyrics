import AppKit
import SwiftUI

/// How the edge light looks: the settings Open Glow has, with its defaults.
struct PosterGlowLook: Equatable {
    /// Peak opacity at the edge, 0–1.
    var brightness: Double = 0.85
    /// Main falloff length, in points.
    var thickness: Double = 10
    /// Share of the light in the long faint tail, 0–1.
    var softness: Double = 0.3
    var flowSpeed: Double = 1
    var reactivity: Double = 1
    var stereo = false
    var wrapsNotch = true

    /// Open Glow's own settings if it's been used on this Mac, so both glow alike; its defaults
    /// otherwise.
    static func fromOpenGlow() -> PosterGlowLook {
        var look = PosterGlowLook()
        guard let saved = UserDefaults(suiteName: "com.openglow.app") else { return look }
        func number(_ key: String, _ range: ClosedRange<Double>) -> Double? {
            (saved.object(forKey: key) as? NSNumber).map { min(max($0.doubleValue, range.lowerBound), range.upperBound) }
        }
        look.brightness = number("edgeBrightness", 0.2...1) ?? look.brightness
        look.thickness = number("edgeThickness", 3...40) ?? look.thickness
        look.softness = number("edgeSoftness", 0...1) ?? look.softness
        look.flowSpeed = number("flowSpeed", 0.25...3) ?? look.flowSpeed
        // Saved as 0–1, with 0.5 the tuned default.
        look.reactivity = number("reactivity", 0...1).map { $0 * Double(GlowMotionConfig.maxReactivity) } ?? look.reactivity
        look.stereo = saved.bool(forKey: "stereoModeEnabled")
        look.wrapsNotch = (saved.string(forKey: "notchMode") ?? "curveAround") == "curveAround"
        return look
    }
}

/// Open Glow's edge light round a poster: the cover's colors flowing round the screen's edge and
/// the notch, swelling with the music when React to the Music is on.
///
/// `GlowMotion` and `EdgeLightRasterizer` are Open Glow's own. Where Open Glow runs a display link,
/// this steps whenever the poster draws a frame, which also works over the lock screen.
struct PosterGlow: NSViewRepresentable {
    var palette: ArtworkPalette
    var look: PosterGlowLook
    var audio: AudioAnalysisState?
    /// The moment this frame is drawn for. SwiftUI only updates a view given something new, and the
    /// light moves even when nothing else here has changed.
    var tick: TimeInterval
    /// The size of the screen this stands for, over the view's own: less than 1 in a preview.
    var scale: CGFloat = 1

    func makeNSView(context: Context) -> PosterGlowView { PosterGlowView() }

    func updateNSView(_ view: PosterGlowView, context: Context) {
        view.show(palette: palette, look: look, audio: audio, scale: scale)
    }
}

@MainActor
final class PosterGlowView: NSView {
    private let motion = GlowMotion()
    private let rasterizer = EdgeLightRasterizer()
    private var stripLayers: [CALayer] = []
    private var look = PosterGlowLook()
    private var scale: CGFloat = 1
    private var palette: ArtworkPalette?
    private var lastStep: TimeInterval?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("PosterGlowView does not support NSCoder") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        reshape()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        reshape()
    }

    /// Called for every frame the poster draws.
    func show(palette: ArtworkPalette, look: PosterGlowLook, audio: AudioAnalysisState?, scale: CGFloat) {
        let palette = palette.asLight
        if palette != self.palette {
            motion.setPalette(palette.converted(to: colorSpace), animated: self.palette != nil)
            self.palette = palette
        }
        if look != self.look || scale != self.scale {
            self.look = look
            self.scale = scale
            reshape()
        }
        let now = ProcessInfo.processInfo.systemUptime
        let settings = GlowMotionSettings(animation: audio == nil ? .flow : .musicSync, flowSpeed: look.flowSpeed,
                                          reactivity: Float(look.reactivity), stereo: look.stereo,
                                          reduceMotion: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        // Half the poster's frames will do: the light moves in wide, soft waves.
        let elapsed = lastStep.map { now - $0 } ?? 0
        if lastStep != nil, elapsed < 1 / 35 { return }
        lastStep = now
        motion.step(dt: elapsed, audio: audio, settings: settings)
        present()
    }

    private var colorSpace: CGColorSpace {
        EdgeLightRasterizer.Shape.drawingSpace(forDisplay: window?.screen?.colorSpace?.cgColorSpace)
    }

    private func reshape() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        // The notch only counts when this really is the whole screen.
        var notch: NotchGeometry?
        if look.wrapsNotch, let screen = window?.screen ?? NSScreen.main, abs(bounds.width - screen.frame.width) < 1 {
            notch = NotchGeometry(screen: screen)
        }
        let space = colorSpace
        let config = GlowMotionConfig.self
        let widest = 1 + max(config.musicWidthGain * Float(look.reactivity), config.idleWidthDepth)
        let shape = EdgeLightRasterizer.Shape(size: bounds.size, notch: notch, falloff: max(1.5, look.thickness * scale),
                                              softness: Float(look.softness), maximumWidth: widest, colorSpace: space)
        guard rasterizer.configure(shape, cells: motion.count) else { return }
        if let palette { motion.setPalette(palette.converted(to: space), animated: false) }
        let geometry = EdgeGeometry(size: bounds.size, notch: notch)
        motion.perimeterPoints = Double(geometry.perimeter / max(scale, 0.01))
        motion.horizontalFraction = (0..<motion.count).map {
            Float(geometry.horizontalFraction(atPosition: CGFloat($0) / CGFloat(motion.count)))
        }
        withoutAnimation {
            stripLayers.forEach { $0.removeFromSuperlayer() }
            stripLayers = rasterizer.strips.map { strip in
                let layer = CALayer()
                layer.frame = strip.frame
                layer.contentsGravity = .resize
                // Linear filtering is what turns the coarse cells into a smooth gradient.
                layer.magnificationFilter = .linear
                layer.minificationFilter = .linear
                self.layer?.addSublayer(layer)
                return layer
            }
        }
        present()
    }

    private func present() {
        guard let surfaces = rasterizer.render(motion, brightness: Float(look.brightness)) else { return }
        withoutAnimation { for (layer, surface) in zip(stripLayers, surfaces) { layer.contents = surface } }
    }

    private func withoutAnimation(_ body: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        body()
        CATransaction.commit()
    }
}

extension PaletteColor {
    /// The same color's components in `space` (an RGB space), for drawing straight into it.
    func converted(to space: CGColorSpace) -> PaletteColor {
        guard let color = cgColor.converted(to: space, intent: .defaultIntent, options: nil),
              let components = color.components, components.count >= 3 else { return self }
        return PaletteColor(red: Double(components[0]), green: Double(components[1]), blue: Double(components[2]))
    }

    func mixed(with other: PaletteColor, fraction: Double) -> PaletteColor {
        let t = min(max(fraction, 0), 1)
        return PaletteColor(red: red + (other.red - red) * t, green: green + (other.green - green) * t, blue: blue + (other.blue - blue) * t)
    }
}

extension ArtworkPalette {
    /// The two colors as light: a dark cover's browns and navies raised to full brightness, their
    /// hue kept.
    var asLight: ArtworkPalette {
        func lit(_ color: PaletteColor) -> PaletteColor {
            let top = max(color.red, color.green, color.blue)
            guard top > 0.05 else { return .white }
            return PaletteColor(red: color.red / top, green: color.green / top, blue: color.blue / top)
        }
        return ArtworkPalette(primary: lit(primary), secondary: lit(secondary), balance: balance)
    }
}

/// Open Glow's name for the same two colors and their shares.
typealias GlowPalette = ArtworkPalette

extension ArtworkPalette {
    func converted(to space: CGColorSpace) -> ArtworkPalette {
        ArtworkPalette(primary: primary.converted(to: space), secondary: secondary.converted(to: space), balance: balance)
    }
}
