import SwiftUI

/// Tuning for Cascade over the album cover. Every word is a fixed distance into the picture, and
/// a camera moves one word forward each time one is sung; all sizes and places follow from that.
/// Lengths are fractions of the page's width or height as noted.
enum CoverCascadeConfig {
    /// The sung word's size, of the width. Sane range: 0.09–0.15.
    static let wordSize: CGFloat = 0.12
    /// Widest the sung word may be, of the width.
    static let maxWidth: CGFloat = 0.56
    /// Where everything recedes to, down the page: just under the lock screen's clock.
    static let horizon: CGFloat = 0.24
    /// How far below the horizon the sung word's middle sits, of the height.
    static let drop: CGFloat = 0.31
    /// Words waiting behind the sung one.
    static let queued = 4

    /// The camera sets off this long before a word is sung, so the word is arriving as you hear it.
    static let lead: TimeInterval = 0.07
    /// How long it takes to move on one word.
    static let travel: TimeInterval = 0.3
    /// Seconds after a word starts that the camera is still moving fast enough to need every frame.
    static let settled: TimeInterval = travel - lead + 0.03
    /// It keeps creeping forward while a word is held, by up to this much of a word.
    static let creep = 0.07
    /// How long the shutter stays open, for motion blur, and how many copies draw it.
    static let shutter: TimeInterval = 0.045
    static let samples = 28
    /// Nearest a word is drawn, as a distance: past this it's gone by.
    static let nearest = 0.16
    /// A word held into a break fades this long after it ends.
    static let linger: TimeInterval = 2.5

    static let sparks = 46
    /// Frames a second the page behind the words is drawn at: its light drifts slowly. Sane range:
    /// 12–30.
    static let pageRate: Double = 20
    /// The same when it's only the cover, which hardly moves at all.
    static let plainPageRate: Double = 2
    /// Seconds one song's cover takes to melt into the next, and the old words to go. Sane ranges:
    /// 0.5–2 and 0.2–0.8.
    static let coverFade: TimeInterval = 1.1
    static let wordsFade: TimeInterval = 0.35
    /// How much of the cover's width, on each side, melts into the blurred page. Sane range: 0.05–0.3.
    static let sideFade: CGFloat = 0.16
}

/// The camera's way through the words.
enum CoverCascadePath {
    /// How far along the words the camera is: 3 with the fourth word in place, 3.5 halfway to the
    /// next. -1 before the first word.
    static func position(at time: TimeInterval, starts: [TimeInterval]) -> Double {
        position(at: time, starts: starts, current: PosterTiming.current(starts, at: time + CoverCascadeConfig.lead), depth: 4)
    }

    private static func position(at time: TimeInterval, starts: [TimeInterval], current: Int, depth: Int) -> Double {
        guard current >= 0 else { return -1 }
        let since = time + CoverCascadeConfig.lead - starts[current]
        let creep = CoverCascadeConfig.creep * (1 - exp(-max(0, since - CoverCascadeConfig.travel * 0.5)))
        let there = Double(current) + creep
        guard since < CoverCascadeConfig.travel else { return there }
        // Set off from wherever the last word had brought it, even if that one was cut short.
        let from = depth > 0
            ? position(at: starts[current] - CoverCascadeConfig.lead, starts: starts, current: current - 1, depth: depth - 1)
            : Double(current - 1)
        return from + (there - from) * ease(since / CoverCascadeConfig.travel)
    }

    /// A short push off, then a long easing into place.
    static func ease(_ x: Double) -> Double {
        let x = Motion.clamp(x)
        let out = 1 - pow(1 - x, 3)
        return out * (0.35 + 0.65 * Motion.clamp(x / 0.35))
    }
}

/// The "Cascade" poster: the album cover fills the page, its colors soft and parts of it coming
/// into focus, and the words come out of the distance one behind another. The sung one is big and
/// white; when it's done it flies past you in a streak of blur and the next takes its place.
struct CoverCascadeView: View {
    /// Which song the words are from.
    var song: UUID
    var entries: [LensLayout.Entry]
    var starts: [TimeInterval]
    var time: TimeInterval
    /// The cover; nil paints the page in `colors` instead.
    var cover: PosterCover?
    /// Its moving version, played in its place.
    var film: URL? = nil
    /// Seconds the page has been moving; nil goes by the song's time.
    var pageTime: TimeInterval? = nil
    /// No words are coming: the cover is left as it is, all of it in focus and nothing over it.
    var isCoverOnly = false
    var colors: LyricColors
    var icons: Bool
    var beat: Beat
    var width: CGFloat
    /// The screen's height when it fills the screen; nil for a card.
    var height: CGFloat? = nil
    /// Scales the words, leaving the page filling the screen.
    var zoom: CGFloat = 1

    @Environment(\.displayScale) private var displayScale
    @State private var wordPictures = CascadeWordPictures()

    var body: some View {
        let cover = cover ?? PosterCover.colors(colors.highlight, colors.lyric)
        PosterCard(width: width, height: height) { size in
            ZStack {
                if let cover {
                    // In steps, so the page is drawn again only when it's time for it to be.
                    let rate = isCoverOnly && film == nil ? CoverCascadeConfig.plainPageRate : CoverCascadeConfig.pageRate
                    CoverLayers(cover: cover, film: film, size: size, time: ((pageTime ?? time) * rate).rounded(.down) / rate, isPlain: isCoverOnly)
                        .equatable()
                } else {
                    Color(hex: 0x12141C)
                }
            }
            .frame(width: size.width, height: size.height)
        } content: { size in
            ZStack {
                // The last song's words fade where they were.
                if !entries.isEmpty { words(in: size).id(song).transition(.opacity) }
            }
            .animation(.easeOut(duration: CoverCascadeConfig.wordsFade), value: song)
        }
    }

    // MARK: - Words

    private func words(in size: CGSize) -> some View {
        let position = CoverCascadePath.position(at: time, starts: starts)
        let before = CoverCascadePath.position(at: time - CoverCascadeConfig.shutter, starts: starts)
        let first = max(0, Int(position.rounded(.down)) - 1)
        let last = min(entries.count - 1, Int(position.rounded(.down)) + CoverCascadeConfig.queued + 1)
        let pictures = first <= last ? self.pictures(first...last, in: size) : [:]
        return Canvas { context, _ in
            drawSparks(in: &context, size: size, position: position, before: before)
            guard first <= last else { return }
            // Furthest first.
            for index in stride(from: last, through: first, by: -1) {
                draw(index, pictures: pictures, in: context, size: size, position: position, before: before)
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }

    /// The words in sight as pictures.
    private func pictures(_ range: ClosedRange<Int>, in size: CGSize) -> [Int: CascadeWordPicture] {
        let font = size.width * CoverCascadeConfig.wordSize * zoom
        var pictures: [Int: CascadeWordPicture] = [:]
        for index in range {
            let word = entries[index].word.text
            pictures[index] = wordPictures.picture(of: word, icon: icons ? CoverCascadeIcons.icon(for: word)?.symbol : nil, font: font, scale: displayScale)
        }
        return pictures
    }

    private func draw(_ index: Int, pictures: [Int: CascadeWordPicture], in context: GraphicsContext, size: CGSize, position: Double, before: Double) {
        // Distance 1 is the sung word's place, 2 the next one's, and so on.
        let distance = Double(index) - position + 1
        // Words on their way in smear half as much as the one flying past.
        let moved = max(0, position - before)
        let earlier = distance + moved * (distance < 1 ? 1 : 0.5)
        guard earlier > CoverCascadeConfig.nearest, distance < Double(CoverCascadeConfig.queued) + 1.5 else { return }
        var strength = Self.strength(distance)
        let end = entries[index].word.end
        if distance < 1.05 { strength *= 1 - Motion.clamp((time - end - CoverCascadeConfig.linger) / 0.8) }
        guard strength > 0.004 else { return }

        let font = size.width * CoverCascadeConfig.wordSize * zoom
        guard let picture = pictures[index] else { return }
        let resolved = context.resolve(picture.word), shadow = context.resolve(picture.shadow)
        let natural = picture.size
        // A long word is set smaller so it fits.
        let fit = min(1, size.width * CoverCascadeConfig.maxWidth * max(1, zoom) / max(1, natural.width))
        let side: CGFloat = index % 2 == 0 ? -1 : 1

        /// Draws the word as it is at `distance`.
        func stamp(_ distance: Double, into layer: GraphicsContext, opacity: Double, shaded: Bool = false) {
            let scale = 1 / CGFloat(distance)
            let center = Self.center(distance: distance, side: side, width: width, size: size, zoom: zoom)
            var copy = layer
            copy.opacity = opacity
            copy.translateBy(x: center.x, y: center.y)
            copy.scaleBy(x: scale * fit, y: scale * fit)
            if shaded { copy.draw(shadow, at: .zero, anchor: .center) }
            copy.draw(resolved, at: .zero, anchor: .center)
        }

        // How far the word's outer edge moved while the shutter was open decides whether it blurs.
        let near = max(distance, CoverCascadeConfig.nearest)
        let width = natural.width * fit
        let from = Self.center(distance: earlier, side: side, width: width, size: size, zoom: zoom)
        let to = Self.center(distance: near, side: side, width: width, size: size, zoom: zoom)
        let smear = hypot(abs(to.x - from.x) + width / 2 * CGFloat(1 / near - 1 / earlier), to.y - from.y)
        if smear < 1.5 {
            stamp(distance, into: context, opacity: strength, shaded: distance < 2.5)
        } else {
            let samples = min(CoverCascadeConfig.samples, max(8, Int(smear / 2)))
            // Copies that all overlap add up to nearly solid.
            let alpha = 1 - pow(0.08, 1 / Double(samples))
            context.drawLayer { layer in
                layer.addFilter(.blur(radius: min(font * 0.05, max(0.6, smear / CGFloat(samples) * 0.8))))
                layer.drawLayer { inner in
                    for sample in 0..<samples {
                        // Spread evenly along the streak, rather than in distance.
                        let part = Double(sample) / Double(samples - 1)
                        let d = 1 / (1 / near + (1 / earlier - 1 / near) * part)
                        stamp(d, into: inner, opacity: alpha * strength)
                    }
                }
            }
        }
    }

    /// Where a word's middle is. Waiting words take turns on either side of the middle, inner
    /// edges meeting there; as a word comes up it slides in toward the middle, and past it, out
    /// and away to its own side.
    static func center(distance: Double, side: CGFloat, width: CGFloat, size: CGSize, zoom: CGFloat = 1) -> CGPoint {
        let scale = 1 / CGFloat(distance)
        let aside = 0.16 + 0.84 * CGFloat(Motion.smooth(distance - 1, duration: 1))
        return CGPoint(
            x: size.width * 0.5 + side * scale * (aside * width / 2 + size.width * 0.012 * zoom),
            y: size.height * (CoverCascadeConfig.horizon + CoverCascadeConfig.drop * zoom * scale)
        )
    }

    /// How solid a word is at a distance: white when sung, fainter further off, gone past the queue.
    static func strength(_ distance: Double) -> Double {
        guard distance > 1 else {
            // Thins out as it flies past.
            return Motion.clamp((distance - CoverCascadeConfig.nearest) / 0.3)
        }
        return Motion.curve(distance, [(1, 1), (2, 0.86), (3, 0.6), (4, 0.36), (5, 0.12), (5.5, 0)])
    }

    // MARK: - Sparks

    /// Little streaks of light rushing outward from where the words come from. They drift while a
    /// word is held and surge as the camera moves.
    private func drawSparks(in context: inout GraphicsContext, size: CGSize, position: Double, before: Double) {
        let origin = CGPoint(x: size.width * 0.5, y: size.height * (CoverCascadeConfig.horizon + 0.14))
        let now = time * 0.14 + position * 0.16
        let then = (time - 0.05) * 0.14 + before * 0.16
        for spark in 0..<CoverCascadeConfig.sparks {
            let phase = now + PosterTiming.random(spark, 11)
            let round = phase.rounded(.down)
            let along = phase - round
            let r = { (salt: UInt64) in PosterTiming.random(spark &* 131 &+ Int(round) &* 977, salt) }
            let angle = r(1) * 2 * .pi
            let reach = size.width * CGFloat(0.06 + 0.12 * r(2))
            // Distances from 1 down toward 0.12.
            let head = 1 - 0.88 * along
            let tail = min(1, head + 0.88 * (now - then) + 0.018)
            let direction = CGPoint(x: cos(angle), y: sin(angle) * 0.8)
            let a = reach / CGFloat(head), b = reach / CGFloat(tail)
            var path = Path()
            path.move(to: CGPoint(x: origin.x + direction.x * a, y: origin.y + direction.y * a))
            path.addLine(to: CGPoint(x: origin.x + direction.x * b, y: origin.y + direction.y * b))
            let glow = Motion.clamp(along / 0.25) * (0.25 + 0.5 * r(3))
            context.stroke(path, with: .color(.white.opacity(glow)),
                           style: StrokeStyle(lineWidth: max(0.8, size.width * 0.0011 * CGFloat(0.6 + 0.7 * along)), lineCap: .round))
        }
    }
}

/// A word drawn once, to be moved and scaled like a photo. Setting its letters again at a slightly
/// different size 60 times a second was most of this style's work.
struct CascadeWordPicture {
    var word: Image
    /// The word's soft shadow on its own, since words rushing past have none.
    var shadow: Image
    /// The word's size, without the margin the pictures have round it.
    var size: CGSize
}

/// The last few words' pictures.
@MainActor
final class CascadeWordPictures {
    private struct Key: Hashable {
        var word: String
        var icon: String?
        var font: CGFloat
        var scale: CGFloat
    }

    /// Most kept: those in sight and a few to come back to. Sane range: 8–30.
    static let limit = 14

    private var known: [Key: CascadeWordPicture] = [:]
    private var order: [Key] = []

    var count: Int { known.count }

    func picture(of word: String, icon: String?, font: CGFloat, scale: CGFloat) -> CascadeWordPicture? {
        let key = Key(word: word, icon: icon, font: font, scale: scale)
        if let found = known[key] { return found }
        guard let made = Self.make(key) else { return nil }
        known[key] = made
        order.append(key)
        if order.count > Self.limit { known[order.removeFirst()] = nil }
        return made
    }

    private static func make(_ key: Key) -> CascadeWordPicture? {
        let font = key.font
        var text = Text(key.word)
        if let icon = key.icon {
            text = text + Text(" ") + Text(Image(systemName: icon)).font(.system(size: font * 0.72, weight: .bold))
        }
        let word = text.font(.system(size: font, weight: .heavy)).tracking(-font * 0.028)
        // Room for what sticks out of the letters' box, and for the shadow.
        let margin = (font * 0.2).rounded(.up)
        func draw(_ view: some View, scale: CGFloat) -> (Image, CGSize)? {
            let renderer = ImageRenderer(content: view.fixedSize().padding(margin))
            renderer.scale = scale
            guard let image = renderer.cgImage else { return nil }
            return (Image(decorative: image, scale: scale).interpolation(.high),
                    CGSize(width: CGFloat(image.width) / scale - margin * 2, height: CGFloat(image.height) / scale - margin * 2))
        }
        // The shadow is all blur: a quarter of the pixels do.
        guard let (picture, size) = draw(word.foregroundColor(.white), scale: key.scale),
              let (shadow, _) = draw(word.foregroundColor(.black).opacity(0.3).blur(radius: font * 0.06), scale: key.scale / 2) else { return nil }
        return CascadeWordPicture(word: picture, shadow: shadow, size: size)
    }
}

/// Which words get a picture here: the telling ones. "You", "me", "all" and the like stay plain,
/// or there'd be a picture on nearly every word. Symbols only: they're white like the words.
enum CoverCascadeIcons {
    private static let plain: Set<String> = [
        "i", "me", "my", "mine", "you", "your", "yours", "we", "us", "our", "he", "him", "his", "she", "her", "they", "them",
        "it", "this", "that", "all", "now", "no", "yes", "know", "with", "and", "in", "on", "at", "oh", "go", "get", "got", "is", "be",
        "what", "who", "when", "where", "why", "how", "here", "there", "one", "two",
    ]

    static func icon(for word: String) -> WordIcon? {
        let bare = word.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted)
        guard !plain.contains(bare), let icon = WordIcons.icon(for: word), !icon.isEmoji else { return nil }
        return icon
    }
}

// MARK: - The page

/// The cover, and for a moment after it changes the last one underneath, so the page is never
/// empty: the new cover comes up over the old.
private struct CoverLayers: View, Equatable {
    nonisolated static func == (left: CoverLayers, right: CoverLayers) -> Bool {
        left.cover == right.cover && left.film == right.film && left.size == right.size && left.time == right.time && left.isPlain == right.isPlain
    }

    private struct Layer: Identifiable, Equatable {
        var cover: PosterCover
        var film: URL?
        var opacity: Double = 1
        var id: ObjectIdentifier { ObjectIdentifier(cover) }
    }

    private struct Shown: Equatable {
        var cover: PosterCover
        var film: URL?
    }

    var cover: PosterCover
    var film: URL?
    var size: CGSize
    var time: TimeInterval
    var isPlain: Bool

    @State private var layers: [Layer] = []

    var body: some View {
        ZStack {
            ForEach(current) { layer in
                CoverBackdrop(cover: layer.cover, film: layer.film, size: size, time: time, isPlain: isPlain).opacity(layer.opacity)
            }
        }
        .onChange(of: Shown(cover: cover, film: film), initial: true) { was, now in change(from: was, to: now) }
    }

    /// The layers to draw now: a cover that's only just been given starts out unseen.
    private var current: [Layer] {
        guard let last = layers.last else { return [Layer(cover: cover, film: film)] }
        var layers = layers
        if last.cover === cover {
            layers[layers.count - 1].film = film
        } else if !layers.contains(where: { $0.cover === cover }) {
            layers.append(Layer(cover: cover, film: film, opacity: 0))
        }
        return layers
    }

    private func change(from was: Shown, to now: Shown) {
        if layers.isEmpty || layers.last?.cover === now.cover {
            layers = layers.dropLast() + [Layer(cover: now.cover, film: now.film, opacity: layers.last?.opacity ?? 1)]
            return
        }
        // Back to one that's still fading out: start it again on top.
        layers.removeAll { $0.cover === now.cover }
        layers = layers.suffix(2) + [Layer(cover: now.cover, film: now.film, opacity: 0)]
        withAnimation(.easeInOut(duration: CoverCascadeConfig.coverFade)) {
            layers[layers.count - 1].opacity = 1
        } completion: {
            // Unless another has come since.
            if layers.last?.cover === now.cover { layers = layers.suffix(1) }
        }
    }
}

/// The whole cover standing in the middle of the page, as tall as it is, nothing cut off. Its sides
/// melt into a blurred reflection of itself that carries its colors out to the edges. One soft
/// patch wanders over the lower half, and faint strands of light drift by.
private struct CoverBackdrop: View {
    var cover: PosterCover
    var film: URL?
    var size: CGSize
    var time: TimeInterval
    /// Just the cover: no soft patch, strands or veil.
    var isPlain: Bool
    /// The film playing over the still cover, which needn't be drawn any more.
    @State private var playing: URL?

    var body: some View {
        // Never smaller than the page is tall; on a page taller than it's wide, it still fills.
        let edge = size.height
        ZStack {
            still(edge)
            #if os(macOS)
            if let film {
                CoverFilm(file: film, time: time, sideFade: size.width > edge ? CoverCascadeConfig.sideFade : 0) { playing = film }
                    .frame(width: edge, height: edge)
                    .id(film)
            }
            #endif
            light
        }
        .frame(width: size.width, height: size.height)
    }

    private func still(_ edge: CGFloat) -> some View {
        ZStack {
            Image(decorative: cover.soft, scale: 1)
                .resizable()
                .interpolation(.high)
                .frame(width: max(edge * PosterCover.reach, size.width), height: edge)
                .frame(width: size.width, height: size.height)
                .clipped()
            if let sharp = cover.sharp, film == nil || playing != film {
                let width = edge * CGFloat(sharp.width) / CGFloat(max(1, sharp.height))
                Image(decorative: sharp, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: width, height: edge)
                    .mask { focus(width: width, height: edge) }
            }
        }
    }

    /// What lies over the cover while there are words on it.
    private var light: some View {
        ZStack {
            strands
            // A veil so white words read, heavier on a pale cover.
            Color.black.opacity(cover.veil)
        }
        .opacity(isPlain ? 0 : 1)
        .animation(.easeInOut(duration: CoverCascadeConfig.coverFade), value: isPlain)
    }

    /// Where the cover is in focus: all of it but its side edges and the wandering patch.
    private func focus(width: CGFloat, height: CGFloat) -> some View {
        func wave(_ period: Double, _ phase: Double) -> Double { sin(2 * .pi * time / period + phase) }
        let radius = height * CGFloat(0.42 + 0.06 * wave(13, 1))
        let fade = size.width > width ? CoverCascadeConfig.sideFade : 0
        return LinearGradient(stops: [
            .init(color: .clear, location: 0), .init(color: .black.opacity(0.5), location: fade * 0.5), .init(color: .black, location: fade),
            .init(color: .black, location: 1 - fade), .init(color: .black.opacity(0.5), location: 1 - fade * 0.5), .init(color: .clear, location: 1),
        ], startPoint: .leading, endPoint: .trailing)
        .overlay {
            RadialGradient(colors: [.black, .black.opacity(0.6), .clear], center: .center, startRadius: 0, endRadius: radius)
                .frame(width: radius * 2, height: radius * 2)
                .opacity(0.55 + 0.25 * wave(17, 2.4))
                .position(x: width * (0.5 + 0.34 * wave(29, 0.4)), y: height * (0.78 + 0.12 * wave(19, 3.1)))
                .opacity(isPlain ? 0 : 1)
                .animation(.easeInOut(duration: CoverCascadeConfig.coverFade), value: isPlain)
                .blendMode(.destinationOut)
        }
        .compositingGroup()
        .frame(width: width, height: height)
    }

    /// Thin glowing strands that bend and drift, bright in the middle and gone at the ends.
    private var strands: some View {
        // All blur, so half the size, drawn up to full, looks the same for a quarter of the work.
        let full = self.size
        let size = CGSize(width: full.width / 2, height: full.height / 2)
        return Canvas { context, _ in
            for strand in 0..<3 {
                let s = Double(strand)
                func wave(_ period: Double, _ phase: Double) -> Double { sin(2 * .pi * time / period + phase + s * 2.3) }
                // Off to the sides, clear of the words.
                let base = [(0.86, 0.72), (0.12, 0.3), (0.16, 0.8)][strand]
                let x = base.0 + 0.04 * wave(13, 0), y = base.1 + 0.07 * wave(17, 1)
                let span = 0.12 + 0.03 * wave(11, 2)
                func point(_ dx: Double, _ dy: Double) -> CGPoint { CGPoint(x: size.width * (x + dx), y: size.height * (y + dy)) }
                let from = point(-span, 0.12 + 0.05 * wave(9, 0.6)), to = point(span, -0.06 + 0.07 * wave(12, 3))
                var path = Path()
                path.move(to: from)
                path.addCurve(to: to, control1: point(-span * 0.1, 0.22 + 0.1 * wave(10, 1.7)), control2: point(span * 0.1, -0.22 + 0.1 * wave(8, 2.6)))
                let strength = 0.6 + 0.4 * wave(7, 0.5)
                // A soft glow under a fine line.
                for (line, opacity, blur) in [(0.008, 0.2, 0.006), (0.0018, 0.22, 0.0008)] {
                    var context = context
                    context.addFilter(.blur(radius: size.width * blur))
                    let light = Color(hex: 0xFFF4E2, opacity: opacity * strength)
                    let fade = Gradient(colors: [light.opacity(0), light, light, light.opacity(0)])
                    context.stroke(path, with: .linearGradient(fade, startPoint: from, endPoint: to),
                                   style: StrokeStyle(lineWidth: size.width * line, lineCap: .round))
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .scaleEffect(2)
        .frame(width: full.width, height: full.height)
        .allowsHitTesting(false)
    }
}
