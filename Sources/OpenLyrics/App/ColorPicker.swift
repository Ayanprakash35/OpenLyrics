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
    /// The display's lasting identity. Its number can change each time it's connected (a Sidecar
    /// iPad's does); this doesn't.
    var displayUUID: String? {
        displayID.flatMap { CGDisplayCreateUUIDFromDisplayID($0)?.takeRetainedValue() }
            .flatMap { CFUUIDCreateString(nil, $0) as String? }
    }

    /// Whether this is an extra display rather than the one with the menu bar.
    var isSecondDisplay: Bool { self != NSScreen.screens.first }

    var displayID: UInt32? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
    }
}
