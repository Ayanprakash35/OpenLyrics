import CoreText
import SwiftUI
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

/// The typefaces the word styles can use.
enum LyricFont: String, CaseIterable, Identifiable, Sendable {
    case sfPro, sfRounded, newYork, helveticaNeue, avenirNext, futura, didot

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sfPro: "SF Pro"
        case .sfRounded: "SF Rounded"
        case .newYork: "New York"
        case .helveticaNeue: "Helvetica Neue"
        case .avenirNext: "Avenir Next"
        case .futura: "Futura"
        case .didot: "Didot"
        }
    }

    /// The font the styles draw with. Set from the settings; read while drawing.
    nonisolated(unsafe) static var current = LyricFont.sfPro

    private var postScriptName: String? {
        switch self {
        case .helveticaNeue: "HelveticaNeue-Bold"
        case .avenirNext: "AvenirNext-Bold"
        case .futura: "Futura-Bold"
        case .didot: "Didot-Bold"
        default: nil
        }
    }

    func font(size: CGFloat) -> Font {
        switch self {
        case .sfPro: .system(size: size, weight: .bold)
        case .sfRounded: .system(size: size, weight: .bold, design: .rounded)
        case .newYork: .system(size: size, weight: .bold, design: .serif)
        default: .custom(postScriptName!, fixedSize: size)
        }
    }

    /// The same face for CoreText, for styles that draw letter outlines.
    func ctFont(size: CGFloat) -> CTFont {
        if let name = postScriptName { return CTFontCreateWithName(name as CFString, size, nil) }
        #if canImport(AppKit)
        let base = NSFont.systemFont(ofSize: size, weight: .bold)
        let design: NSFontDescriptor.SystemDesign = self == .sfRounded ? .rounded : self == .newYork ? .serif : .default
        let descriptor = base.fontDescriptor.withDesign(design) ?? base.fontDescriptor
        return (NSFont(descriptor: descriptor, size: size) ?? base) as CTFont
        #else
        let base = UIFont.systemFont(ofSize: size, weight: .bold)
        let design: UIFontDescriptor.SystemDesign = self == .sfRounded ? .rounded : self == .newYork ? .serif : .default
        let descriptor = base.fontDescriptor.withDesign(design) ?? base.fontDescriptor
        return UIFont(descriptor: descriptor, size: size) as CTFont
        #endif
    }
}
