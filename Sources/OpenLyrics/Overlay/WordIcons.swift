import Foundation
import os
#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

/// How a word's icon moves while it's on screen.
enum IconMotion: String, Sendable, CaseIterable {
    /// A springy hop: things that jump, celebrate or arrive.
    case bounce
    /// Swells and fades like a heartbeat: love, light, feelings.
    case pulse
    /// Rocks side to side: playful things, weather, motion in place.
    case wiggle
    /// Slow, calm swelling: night, sleep, sky, water.
    case breathe
    /// Spins: wheels, records, time.
    case spin
    /// Drifts upward: things that fly, rise or float.
    case float
}

/// The picture for a lyric word — an SF Symbol, tinted with the highlight color, or an emoji in its
/// own colors — and how it moves.
struct WordIcon: Hashable, Sendable {
    /// An SF Symbol name, or the emoji itself when `isEmoji`.
    var symbol: String
    var motion: IconMotion
    var isEmoji = false
}

/// Picks a picture for a sung word from OpenLyrics' own vocabulary of everyday lyric words: people
/// and pronouns, feelings, talking, moving, time, weather, nature, animals, food, places, travel,
/// music, things and numbers. Words are matched case-insensitively without surrounding
/// punctuation; plural, "-ing", "-ed" and "-in'" forms fall back to the base word ("dancing" →
/// "dance", "hearts" → "heart"). SF Symbols the running macOS doesn't have are dropped.
enum WordIcons {
    /// Shortest word that can have an icon ("me", "we", "up"). Sane range: 2–4.
    static let minimumLength = 2
    /// Shortest form an ending may be stripped down to, so "uses" never becomes "us".
    static let minimumStemLength = 3

    /// The styles ask for every visible word's icon on every frame, so answers are kept.
    static func icon(for word: String) -> WordIcon? {
        if let known = cache.withLock({ $0[word] }) { return known }
        let found = candidates(for: word).lazy.compactMap { available[$0] }.first
        cache.withLock { cache in
            if cache.count > 5000 { cache.removeAll() }
            cache[word] = .some(found)
        }
        return found
    }

    private static let cache = OSAllocatedUnfairLock<[String: WordIcon?]>(initialState: [:])
    /// Everything that isn't part of a word: letters and the marks attached to them stay.
    private static let notWord = CharacterSet.letters.union(.nonBaseCharacters).inverted
    private static let notWordOrApostrophe = CharacterSet.letters.union(CharacterSet(charactersIn: "'")).inverted

    /// How many words have an icon on this Mac (forms such as plurals not counted).
    static var vocabularySize: Int { available.count }

    /// The word lowercased and trimmed, then with common endings removed, most specific first.
    static func candidates(for word: String) -> [String] {
        let lowered = word.lowercased().replacingOccurrences(of: "’", with: "'")
        // Letters and the marks attached to them (Devanagari vowel signs, accents written as
        // combining characters), so trimming punctuation never cuts a word's last mark off.
        let base = lowered.trimmingCharacters(in: notWord)
        // A single character is a whole word in scripts written without spaces (愛, 夢), and
        // in Korean (비, 꿈).
        let singleCharacterWord = base.count == 1 && base.first.map { WordTiming.isSpaceless($0) || isHangul($0) } == true
        guard base.count >= minimumLength || singleCharacterWord else { return [] }
        var forms = [base]
        func add(_ form: String) {
            if form.count >= minimumStemLength, !forms.contains(form) { forms.append(form) }
        }
        // "dancin'" is "dancing": checked before the apostrophe is trimmed away.
        let withApostrophe = lowered.trimmingCharacters(in: notWordOrApostrophe)
        if withApostrophe.hasSuffix("in'") { add(base + "g") }
        if base.hasSuffix("ies") { add(String(base.dropLast(3)) + "y") }
        if base.hasSuffix("es") { add(String(base.dropLast(2))) }
        if base.hasSuffix("s"), !base.hasSuffix("ss") { add(String(base.dropLast())) }
        for form in forms where form.hasSuffix("ing") {
            let stem = String(form.dropLast(3))
            add(stem)
            add(stem + "e")
            if let last = stem.last, stem.count >= 2, stem.dropLast().last == last { add(String(stem.dropLast())) }
        }
        if base.hasSuffix("ed") {
            let stem = String(base.dropLast(2))
            add(stem)
            add(stem + "e")
            if let last = stem.last, stem.count >= 2, stem.dropLast().last == last { add(String(stem.dropLast())) }
        }
        if base.hasSuffix("d") { add(String(base.dropLast())) }
        return forms
    }

    private static func isHangul(_ character: Character) -> Bool {
        character.unicodeScalars.first.map { (0xAC00...0xD7AF).contains($0.value) } ?? false
    }

    /// Whether this system has the SF Symbol `name`.
    private static func hasSymbol(_ name: String) -> Bool {
        #if canImport(AppKit)
        NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
        #else
        UIImage(systemName: name) != nil
        #endif
    }

    /// The vocabulary, filtered to symbols this system has.
    private static let available: [String: WordIcon] = {
        var result: [String: WordIcon] = [:]
        for (words, glyph, motion) in vocabulary {
            let isEmoji = glyph.unicodeScalars.first.map { !$0.isASCII } ?? false
            guard isEmoji || hasSymbol(glyph) else { continue }
            for word in words.split(separator: " ") {
                result[String(word)] = WordIcon(symbol: glyph, motion: motion, isEmoji: isEmoji)
            }
        }
        return result
    }()

    /// Space-separated words, the picture they share (an SF Symbol name or an emoji), and its motion.
    private static let vocabulary = WordIconVocabulary.entries
}
