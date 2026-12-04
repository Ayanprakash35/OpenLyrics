import AppKit

extension PaletteColor {
    /// Within a rounding error of `other` in every channel.
    func isClose(to other: PaletteColor?) -> Bool {
        guard let other else { return false }
        return abs(red - other.red) < 0.004 && abs(green - other.green) < 0.004 && abs(blue - other.blue) < 0.004
    }

    /// Any color with an sRGB equivalent; nil for pattern colors and the like.
    init?(_ color: NSColor) {
        guard let srgb = color.usingColorSpace(.sRGB) else { return nil }
        self.init(red: Double(srgb.redComponent), green: Double(srgb.greenComponent), blue: Double(srgb.blueComponent))
    }
}

extension NSScreen {
    /// The display's CoreGraphics ID.
    var displayID: UInt32? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
    }
}
