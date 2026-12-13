import CoreGraphics
import CoreImage
import Foundation
import ImageIO

/// Tuning for the cover behind the Cascade poster.
enum PosterCoverConfig {
    /// Longest edge the cover is decoded at, in pixels: it stands as tall as the screen.
    static let sharpPixels = 1400
    /// Edge of the copy that gets blurred, in pixels. Blurred this far it holds no detail, so it
    /// scales up to a screen without showing it.
    static let softPixels = 200
    /// Blur of the soft copy, as a fraction of its height. Sane range: 0.04–0.1.
    static let blur = 0.06
    /// Average difference per color channel, 0–255, under which two covers are the same picture.
    /// Sane range: 4–15.
    static let sameWithin = 9.0
}

/// The album cover made ready for a screen: sharp, and as a wide blurred strip that carries its
/// colors out past its sides. Both are drawn once per song.
final class PosterCover: @unchecked Sendable, Equatable {
    /// Nil when there's no cover, only its colors.
    let sharp: CGImage?
    /// The cover with its mirror image on either side, blurred: `reach` times as wide as it's tall.
    let soft: CGImage
    static let reach: CGFloat = 3
    /// Average brightness, 0…1: pale covers get a darker veil, so white words read.
    let brightness: Double
    /// The same for the parts the lock screen's clock and your name stand on.
    let behindClock: Double
    let behindName: Double

    /// The veil laid over the cover while words are on it.
    var veil: Double { 0.1 + 0.36 * Motion.clamp((brightness - 0.22) / 0.6) }

    private init(sharp: CGImage?, soft: CGImage, small: CGImage) {
        self.sharp = sharp
        self.soft = soft
        func part(_ x: ClosedRange<Double>, _ y: ClosedRange<Double>) -> Double {
            let width = Double(small.width), height = Double(small.height)
            let rect = CGRect(x: x.lowerBound * width, y: y.lowerBound * height,
                              width: (x.upperBound - x.lowerBound) * width, height: (y.upperBound - y.lowerBound) * height).integral
            return small.cropping(to: rect).map(Self.brightness(of:)) ?? Self.brightness(of: small)
        }
        brightness = Self.brightness(of: small)
        behindClock = part(0.3...0.7, 0.04...0.24)
        behindName = part(0.4...0.6, 0.8...0.97)
    }

    /// Whether the two are the same picture, at whatever size: their tiny copies barely differ.
    func matches(_ other: PosterCover) -> Bool {
        guard let mine = sharp.flatMap(Self.thumbnail), let theirs = other.sharp.flatMap(Self.thumbnail) else { return false }
        let difference = zip(mine, theirs).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        return Double(difference) / Double(mine.count) < PosterCoverConfig.sameWithin
    }

    private static func thumbnail(_ image: CGImage) -> [UInt8]? {
        let edge = 16
        var pixels = [UInt8](repeating: 0, count: edge * edge * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: &pixels, width: edge, height: edge, bitsPerComponent: 8, bytesPerRow: edge * 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: edge, height: edge))
        return pixels
    }

    static func == (left: PosterCover, right: PosterCover) -> Bool { left === right }

    /// Decodes and blurs a cover. Takes tens of milliseconds: call it off the main thread.
    convenience init?(data: Data) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceShouldCacheImmediately: true,
                  kCGImageSourceThumbnailMaxPixelSize: PosterCoverConfig.sharpPixels,
              ] as CFDictionary) else { return nil }
        self.init(image: image)
    }

    convenience init?(image: CGImage, keepsSharp: Bool = true) {
        guard let small = Self.scaled(image, to: PosterCoverConfig.softPixels), let soft = Self.blurred(strip: small) else { return nil }
        self.init(sharp: keepsSharp ? image : nil, soft: soft, small: small)
    }

    /// For songs without a cover: its colors (or the standard ones) as bands of light on the dark.
    static func colors(_ first: PaletteColor, _ second: PaletteColor) -> PosterCover? {
        let key = "\(first)\(second)"
        return cache.lock.withLock {
            if let known = cache.covers[key] { return known }
            let edge = PosterCoverConfig.softPixels
            guard let context = bitmap(edge, edge) else { return nil }
            let size = CGFloat(edge)
            context.setFillColor(CGColor(srgbRed: 0.07, green: 0.08, blue: 0.11, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: size, height: size))
            for (color, x) in [(first, 0.26), (second, 0.5)] {
                context.setFillColor(CGColor(srgbRed: color.red * 0.75, green: color.green * 0.75, blue: color.blue * 0.75, alpha: 1))
                context.fill(CGRect(x: size * x, y: 0, width: size * 0.24, height: size))
            }
            guard let image = context.makeImage(), let cover = PosterCover(image: image, keepsSharp: false) else { return nil }
            if cache.covers.count > 8 { cache.covers.removeAll() }
            cache.covers[key] = cover
            return cover
        }
    }

    private final class Cache: @unchecked Sendable {
        let lock = NSLock()
        var covers: [String: PosterCover] = [:]
    }
    private static let cache = Cache()

    /// A made-up cover for the demo song: a sun going down behind hills.
    static let demo: PosterCover? = {
        guard let context = bitmap(1200, 1200), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
            CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
        }
        func gradient(_ colors: [CGColor]) -> CGGradient? { CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil) }
        // The sky, from the horizon up.
        if let sky = gradient([color(0xE2552F), color(0x9C2A4C), color(0x2B1E4E), color(0x0E1230)]) {
            context.drawLinearGradient(sky, start: CGPoint(x: 0, y: 380), end: CGPoint(x: 0, y: 1200), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        for star in 0..<90 {
            let r = { (salt: UInt64) in CGFloat(PosterTiming.random(star, salt)) }
            let edge = 1.5 + 3 * r(3)
            context.setFillColor(color(0xFFFFFF, 0.25 + 0.6 * r(4)))
            context.fillEllipse(in: CGRect(x: 1200 * r(1), y: 820 + 380 * r(2), width: edge, height: edge))
        }
        // The sun, with a glow.
        let sun = CGPoint(x: 640, y: 600)
        if let glow = gradient([color(0xFFC46B, 0.75), color(0xFF8A4C, 0)]) {
            context.drawRadialGradient(glow, startCenter: sun, startRadius: 180, endCenter: sun, endRadius: 480, options: [])
        }
        context.setFillColor(color(0xFFD98A))
        context.fillEllipse(in: CGRect(x: sun.x - 200, y: sun.y - 200, width: 400, height: 400))
        // Hills, each nearer and darker.
        for (row, hill) in [(0xA8324A, 470.0, 80.0, 0.0062), (0x5C2148, 370.0, 95.0, 0.0078), (0x2A1636, 250.0, 70.0, 0.0105), (0x120B1F, 120.0, 55.0, 0.014)].enumerated() {
            let path = CGMutablePath()
            path.move(to: .zero)
            for x in stride(from: 0.0, through: 1200, by: 8) {
                let y = hill.1 + hill.2 * sin(x * hill.3 + Double(row) * 1.9) + hill.2 * 0.35 * sin(x * hill.3 * 2.7 + Double(row))
                path.addLine(to: CGPoint(x: x, y: y))
            }
            path.addLine(to: CGPoint(x: 1200, y: 0))
            path.closeSubpath()
            context.addPath(path)
            context.setFillColor(color(UInt32(hill.0)))
            context.fillPath()
        }
        return context.makeImage().flatMap { PosterCover(image: $0) }
    }()

    // MARK: - Drawing

    private static func bitmap(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }

    private static func scaled(_ image: CGImage, to edge: Int) -> CGImage? {
        guard image.width > 0, image.height > 0 else { return nil }
        let scale = Double(edge) / Double(max(image.width, image.height))
        let width = max(1, Int(Double(image.width) * scale)), height = max(1, Int(Double(image.height) * scale))
        guard let context = bitmap(width, height) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    /// The image between two mirrored copies, so nothing jumps at its edges, all blurred.
    private static func blurred(strip middle: CGImage) -> CGImage? {
        let edge = middle.height
        guard let context = bitmap(Int(reach) * edge, edge) else { return nil }
        let square = CGRect(x: 0, y: 0, width: edge, height: edge)
        context.interpolationQuality = .high
        context.draw(middle, in: square.offsetBy(dx: CGFloat(edge), dy: 0))
        for x in [CGFloat(edge), 3 * CGFloat(edge)] {
            context.saveGState()
            context.translateBy(x: x, y: 0)
            context.scaleBy(x: -1, y: 1)
            context.draw(middle, in: square)
            context.restoreGState()
        }
        guard let strip = context.makeImage() else { return nil }
        let input = CIImage(cgImage: strip)
        let output = input.clampedToExtent()
            .applyingGaussianBlur(sigma: Double(edge) * PosterCoverConfig.blur)
            .cropped(to: input.extent)
        return CIContext(options: [.useSoftwareRenderer: false]).createCGImage(output, from: input.extent)
    }

    private static func brightness(of image: CGImage) -> Double {
        var pixel: [UInt8] = [0, 0, 0, 0]
        guard let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return 0.5 }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        return (0.2126 * Double(pixel[0]) + 0.7152 * Double(pixel[1]) + 0.0722 * Double(pixel[2])) / 255
    }
}
