import SwiftUI

/// Codestyle tuning.
enum CodeConfig {
    /// Lines of code on screen, the one being typed last. Sane range: 3–8.
    static let lines = 5
    /// Longest a word takes to type, so long held words don't crawl. Sane range: 0.15–0.6.
    static let longestWord: TimeInterval = 0.35
    static let keywords: Set<String> = [
        "i", "you", "me", "my", "your", "we", "us", "our", "they", "he", "she", "it", "the", "a", "an", "and", "or", "but",
        "to", "in", "on", "of", "for", "with", "at", "by", "from", "is", "are", "was", "be", "if", "so", "not", "no", "all",
        "this", "that", "when", "what", "where", "why", "how", "can", "do", "don't", "just", "oh", "yeah", "let", "like",
    ]
}

/// The "Codestyle" style: each line typed out as code in an editor's colors, character by
/// character, under a blinking red cursor. Earlier lines stay above with their line numbers.
struct CodeView: View {
    var lyrics: Lyrics
    var time: TimeInterval
    var size: CGFloat
    var icons: Bool

    var body: some View {
        let current = lyrics.lineIndex(at: time) ?? -1
        let shown = Array(lyrics.lines.indices.filter { $0 <= current }.suffix(CodeConfig.lines))
        VStack(alignment: .leading, spacing: size * 0.32) {
            ForEach(shown, id: \.self) { index in
                row(index, current: index == current)
                    .opacity(index == current ? 1 : 0.38 + 0.12 * Double(shown.firstIndex(of: index) ?? 0))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: current)
        .frame(width: size * 30, alignment: .leading)
        .shadow(color: .black.opacity(0.4), radius: size * 0.25)
    }

    private func row(_ index: Int, current: Bool) -> some View {
        let line = lyrics.lines[index]
        let indent = String(repeating: "  ", count: [0, 1, 2, 1][index % 4])
        let blink = (time * 1.6).truncatingRemainder(dividingBy: 1) < 0.55
        var text = Text(indent)
        if line.isGap {
            text = text + Text("// ♪").foregroundColor(Self.comment)
        } else {
            for (position, word) in line.words.enumerated() {
                let typed = current ? Self.typed(word, at: time) : word.text.count
                guard typed > 0 else { break }
                text = text + Text(String(word.text.prefix(typed))).foregroundColor(Self.color(of: word.text, first: position == 0))
                if typed == word.text.count {
                    if icons, let icon = WordIcons.icon(for: word.text) {
                        text = text + Text(" ") + (icon.isEmoji ? Text(icon.symbol) : Text(Image(systemName: icon.symbol)).foregroundColor(Self.function))
                    }
                    if word.spaceAfter { text = text + Text(" ") }
                }
            }
        }
        if current { text = text + Text("▍").foregroundColor(Color(red: 1, green: 0.27, blue: 0.27).opacity(blink ? 1 : 0)) }
        return HStack(alignment: .firstTextBaseline, spacing: size * 0.7) {
            Text("\(index + 1)").foregroundColor(.white.opacity(0.28)).frame(width: size * 1.6, alignment: .trailing)
            text.fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: size, weight: .medium, design: .monospaced))
    }

    private static func typed(_ word: LyricWord, at time: TimeInterval) -> Int {
        let span = min(max(word.end - word.start, 0.05), CodeConfig.longestWord)
        return Int((Motion.clamp((time - word.start) / span) * Double(word.text.count)).rounded(.up))
    }

    private static let keyword = Color(red: 0.99, green: 0.37, blue: 0.64)
    private static let type = Color(red: 0.36, green: 0.85, blue: 1)
    private static let function = Color(red: 0.4, green: 0.72, blue: 0.64)
    private static let number = Color(red: 0.82, green: 0.75, blue: 0.41)
    private static let string = Color(red: 0.99, green: 0.42, blue: 0.36)
    private static let comment = Color(red: 0.42, green: 0.47, blue: 0.53)

    private static func color(of word: String, first: Bool) -> Color {
        let bare = word.lowercased().trimmingCharacters(in: .punctuationCharacters)
        if word.first?.isNumber == true { return number }
        if word.hasPrefix("\"") || word.hasSuffix("\"") { return string }
        if CodeConfig.keywords.contains(bare) { return keyword }
        if !first, word.first?.isUppercase == true { return type }
        if WordIcons.icon(for: word) != nil { return function }
        return Color(white: 0.92)
    }
}

/// Where each word of a line sits for Branches and Web, laid out once per line.
private func labelWidth(_ text: String) -> Double { GlyphOutlines.outline(for: text).width }

/// The "Branches" style: a line draws itself across the screen, and each word lights a node on it
/// as it's sung. Each new line branches off the end of the last.
struct BranchesView: View {
    var lyrics: Lyrics
    var time: TimeInterval
    var colors: LyricColors
    var baseSize: CGFloat
    var beat: Beat

    /// Label size, and the vertical step between lines, in multiples of the base size.
    private static let label = 0.46
    private static let lineStep = 3.0

    var body: some View {
        Canvas { context, size in
            guard let current = lyrics.lineIndex(at: time) else { return }
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let since = time - lyrics.lines[current].start
            let shift = Motion.smooth(since, duration: 0.5)
            var previousEnd: CGPoint?
            for (offset, index) in [current - 1, current].enumerated() where index >= 0 && !lyrics.lines[index].isGap {
                let older: Double = -Self.lineStep * (0.6 + 0.4 * shift)
                let newer: Double = Self.lineStep * 0.4 * (1 - shift)
                let rise: Double = offset == 0 ? older : newer
                let points: [CGPoint] = nodes(of: lyrics.lines[index], seed: index).map { node in
                    CGPoint(x: center.x + node.x * baseSize, y: center.y + (node.y + rise) * baseSize)
                }
                guard let first = points.first else { continue }
                let fade: Double = offset == 0 ? 0.45 * (1 - 0.6 * shift) : 1
                if let previousEnd, offset == 1 {
                    var branch = Path()
                    branch.move(to: previousEnd)
                    branch.addCurve(to: first, control1: CGPoint(x: previousEnd.x + baseSize * 1.5, y: previousEnd.y),
                                    control2: CGPoint(x: first.x - baseSize * 1.5, y: first.y))
                    context.stroke(branch.trimmedPath(from: 0, to: Motion.smooth(since, duration: 0.35)),
                                   with: .color(colors.lyric.color.opacity(0.35)), style: StrokeStyle(lineWidth: baseSize * 0.04, lineCap: .round, dash: [baseSize * 0.1, baseSize * 0.12]))
                }
                draw(lyrics.lines[index], points: points, live: offset == 1, fade: fade, in: &context)
                previousEnd = points.last
            }
        }
        .scaleEffect(1 + 0.015 * beat.pulse)
        .allowsHitTesting(false)
    }

    /// The nodes of a line, in base sizes from the middle: spaced by the words' widths along a gentle wave.
    private func nodes(of line: LyricLine, seed: Int) -> [CGPoint] {
        let widths = line.words.map { max(labelWidth($0.text) * Self.label, 0.4) }
        let total = widths.reduce(0, +) + Double(max(widths.count - 1, 0)) * 0.55
        let scale = min(1, 10 / max(total, 0.1))
        var x = -total * scale / 2
        let phase = Double(seed) * 1.7
        return widths.map { width in
            defer { x += (width + 0.55) * scale }
            let mid = x + width * scale / 2
            return CGPoint(x: mid, y: 0.45 * sin(mid * 0.55 + phase))
        }
    }

    private func draw(_ line: LyricLine, points: [CGPoint], live: Bool, fade: Double, in context: inout GraphicsContext) {
        var path = Path()
        guard let first = points.first else { return }
        let lead = CGPoint(x: first.x - baseSize * 0.8, y: first.y)
        path.move(to: lead)
        var last = lead
        for point in points {
            path.addCurve(to: point, control1: CGPoint(x: (last.x + point.x) / 2, y: last.y), control2: CGPoint(x: (last.x + point.x) / 2, y: point.y))
            last = point
        }
        // Drawn up to the word being sung, easing toward the next node.
        let sung = line.words.lastIndex { $0.start <= time } ?? -1
        var reach = Double(sung + 1) / Double(points.count)
        if live, sung >= 0, sung + 1 < line.words.count {
            let span = max(line.words[sung + 1].start - line.words[sung].start, 0.05)
            reach += Motion.clamp((time - line.words[sung].start) / span) / Double(points.count)
        }
        if !live { reach = 1 }
        var layer = context
        layer.opacity = fade
        layer.stroke(path.trimmedPath(from: 0, to: reach), with: .linearGradient(
            Gradient(colors: [colors.lyric.color.opacity(0.5), colors.highlight.color]), startPoint: lead, endPoint: points.last ?? lead),
            style: StrokeStyle(lineWidth: baseSize * 0.06, lineCap: .round))
        for (index, point) in points.enumerated() {
            let word = line.words[index]
            let age = live ? time - word.start : 10
            guard age >= 0 else { continue }
            let own = colors.resolved(slot: index + Int(line.start.rounded()))
            let isCurrent = live && index == sung
            let pop = Motion.backOut(age, duration: 0.35, overshoot: 2)
            let radius = baseSize * (isCurrent ? 0.16 : 0.1) * pop
            if isCurrent {
                let glow = radius * 3.2
                layer.fill(Path(ellipseIn: CGRect(x: point.x - glow, y: point.y - glow, width: glow * 2, height: glow * 2)),
                           with: .radialGradient(Gradient(colors: [own.highlight.color.opacity(0.6), .clear]), center: point, startRadius: 0, endRadius: glow))
            }
            layer.fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)),
                       with: .color(isCurrent ? .white : own.highlight.color))
            let size = baseSize * Self.label * (isCurrent ? 1.25 : 1)
            let label = layer.resolve(Text(word.text).font(LyricFont.current.font(size: size)).foregroundColor(isCurrent ? own.highlight.color : own.lyric.color))
            let above = index % 2 == 0
            var text = layer
            text.opacity *= Motion.clamp(age / 0.15)
            text.draw(label, at: CGPoint(x: point.x, y: point.y + (above ? -1 : 1) * baseSize * 0.55), anchor: above ? .bottom : .top)
        }
    }
}

/// The "Web" style: each line spun into a spider's web. A strand reaches out for every word as it's
/// sung, and the spiral threads wind round as the strands appear.
struct WebView: View {
    var lyrics: Lyrics
    var time: TimeInterval
    var colors: LyricColors
    var baseSize: CGFloat
    var beat: Beat

    private static let reach = 2.1
    private static let label = 0.42

    var body: some View {
        Canvas { context, size in
            guard let current = lyrics.lineIndex(at: time) else { return }
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let since = time - lyrics.lines[current].start
            if current > 0, !lyrics.lines[current - 1].isGap, since < 0.45 {
                // The last web shrinks away as the next is spun.
                let leave = Motion.smooth(since, duration: 0.45)
                var old = context
                old.opacity = 1 - leave
                draw(lyrics.lines[current - 1], line: current - 1, live: false, scale: 1 - 0.5 * leave, spin: 0, center: center, in: &old)
            }
            guard !lyrics.lines[current].isGap else { return }
            let arrive = Motion.backOut(since, duration: 0.5, overshoot: 1.2)
            draw(lyrics.lines[current], line: current, live: true, scale: 0.7 + 0.3 * arrive, spin: (1 - Motion.smooth(since, duration: 0.6)) * -0.5,
                 center: center, in: &context)
        }
        .scaleEffect(1 + 0.02 * beat.pulse)
        .allowsHitTesting(false)
    }

    private func draw(_ line: LyricLine, line number: Int, live: Bool, scale: Double, spin: Double, center: CGPoint, in context: inout GraphicsContext) {
        let count = line.words.count
        guard count > 0 else { return }
        let sung = live ? (line.words.lastIndex { $0.start <= time } ?? -1) : count - 1
        let rotation = Double(number) * 0.7 + spin
        func point(_ strand: Int, _ fraction: Double) -> CGPoint {
            let angle = -Double.pi / 2 + rotation + 2 * Double.pi * Double(strand) / Double(count)
            let r = Self.reach * fraction * scale
            return CGPoint(x: center.x + cos(angle) * r * 1.35 * baseSize, y: center.y + sin(angle) * r * baseSize)
        }
        let thread = colors.lyric.color.opacity(0.4)
        let grown = (0..<count).map { index -> Double in
            guard index <= sung else { return 0 }
            return live ? Motion.smooth(time - line.words[index].start + 0.05, duration: 0.3) : 1
        }
        for index in 0..<count where grown[index] > 0 {
            var strand = Path()
            strand.move(to: center)
            strand.addLine(to: point(index, grown[index]))
            context.stroke(strand, with: .color(thread), lineWidth: baseSize * 0.025)
        }
        // The spiral: rings between neighboring strands once both are out.
        for ring in 1...4 {
            let fraction = 0.22 * Double(ring)
            var spiral = Path()
            for index in 0..<count where grown[index] >= 1 && grown[(index + 1) % count] >= 1 && (index + 1 < count || sung == count - 1) && count > 2 {
                let a = point(index, fraction), b = point((index + 1) % count, fraction)
                spiral.move(to: a)
                spiral.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) / 2 * 0.92 + center.x * 0.08, y: (a.y + b.y) / 2 * 0.92 + center.y * 0.08))
            }
            context.stroke(spiral, with: .color(thread), lineWidth: baseSize * 0.018)
        }
        context.fill(Path(ellipseIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)), with: .color(colors.highlight.color))
        for index in 0..<count where grown[index] > 0 {
            let word = line.words[index]
            let own = colors.resolved(slot: index + Int(line.start.rounded()))
            let isCurrent = live && index == sung
            let end = point(index, grown[index])
            let size = baseSize * Self.label * (isCurrent ? 1.3 : 1) * scale
            let label = context.resolve(Text(word.text).font(LyricFont.current.font(size: size))
                .foregroundColor(isCurrent ? own.highlight.color : own.lyric.color))
            let dx = end.x - center.x, dy = end.y - center.y
            let anchor = UnitPoint(x: dx > baseSize * 0.3 ? 0 : dx < -baseSize * 0.3 ? 1 : 0.5, y: dy > 0 ? 0 : 1)
            var text = context
            text.opacity *= grown[index]
            text.draw(label, at: CGPoint(x: end.x + dx * 0.06, y: end.y + dy * 0.08), anchor: anchor)
            let dot = baseSize * (isCurrent ? 0.11 : 0.07)
            context.fill(Path(ellipseIn: CGRect(x: end.x - dot, y: end.y - dot, width: dot * 2, height: dot * 2)), with: .color(own.highlight.color))
        }
    }
}
