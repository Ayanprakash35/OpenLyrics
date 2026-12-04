import SwiftUI

/// iMessage's own colors, which the phone-screen styles always keep.
enum Messages {
    static let blue = Color(red: 0.04, green: 0.52, blue: 1)
    static let gray = Color(red: 0.15, green: 0.15, blue: 0.16)
    static let label = Color.white.opacity(0.45)
}

/// The "Native Design" style: the song as a Messages thread. Their lines arrive as gray bubbles that
/// type in word by word after a "•••"; yours are typed into the message field and sent up in blue.
/// The two of you take turns; every few messages the screen clears for the next.
struct ChatView: View {
    var chat: ChatScript
    var time: TimeInterval
    var colors: LyricColors
    /// The message text size; everything else is measured from it.
    var size: CGFloat
    var beat: Beat
    @ObservedObject private var maps = MapSnapshots.shared

    init(chat: ChatScript, time: TimeInterval, colors: LyricColors, size: CGFloat, beat: Beat) {
        self.chat = chat
        self.time = time
        self.colors = colors
        self.size = size
        self.beat = beat
    }

    /// Seconds a screen takes to give way to the next. Sane range: 0.3–0.9.
    private static let pageTurn: TimeInterval = 0.55

    var body: some View {
        let page = currentPage
        let since = time - pageStart(page)
        let leave = Motion.smooth(since, duration: Self.pageTurn)
        VStack(spacing: size * 0.55) {
            ZStack(alignment: .bottom) {
                if page > 0, leave < 1 {
                    // The last screen blurs and drifts toward you as the next arrives.
                    thread(page: page - 1, at: pageStart(page))
                        .blur(radius: size * 0.9 * leave)
                        .scaleEffect(1 + 0.1 * leave)
                        .opacity(1 - leave)
                }
                thread(page: page, at: time)
                    .opacity(page > 0 ? Motion.clamp((since - 0.15) / 0.35) : 1)
                    .scaleEffect(page > 0 ? 0.96 + 0.04 * Motion.smooth(since - 0.15, duration: 0.4) : 1)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18)],
                                 startPoint: .top, endPoint: .bottom))
            if chat.messages.contains(where: { $0.side == .sent }) {
                MessageField(text: drafting.text, caret: drafting.caret, time: time, size: size)
            }
        }
        .frame(width: size * 19)
        .offset(x: shake)
        .scaleEffect(1 + 0.012 * beat.pulse)
        .shadow(color: .black.opacity(0.35), radius: size * 0.3, y: size * 0.08)
        .environment(\.colorScheme, .dark)
    }

    private var currentPage: Int {
        let pages = chat.messages.map(\.page)
        guard let last = pages.max() else { return 0 }
        return (0...last).last { pageStart($0) <= time } ?? 0
    }

    /// When a screen begins: its first message's typing, or its first word.
    private func pageStart(_ page: Int) -> TimeInterval {
        guard let first = chat.messages.first(where: { $0.page == page }) else { return .infinity }
        return min(first.typingFrom ?? first.line.start, first.line.start)
    }

    /// One screen of the thread as it stands at `moment`.
    private func thread(page: Int, at moment: TimeInterval) -> some View {
        let visible = chat.messages.filter { $0.page == page && $0.appears <= moment }
        let typing = chat.messages.first { $0.page == page && ($0.typingFrom.map { moment >= $0 && moment < $0 + 99 } ?? false) && moment < $0.line.start }
        let lastSent = visible.last { $0.side == .sent }
        return Color.clear.overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                Text("Today \(Date.now.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: size * 0.48, weight: .medium))
                    .foregroundStyle(Messages.label)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, size * 0.45)
                ForEach(Array(visible.enumerated()), id: \.element.id) { index, message in
                    let previous = index > 0 ? visible[index - 1] : nil
                    let next = index + 1 < visible.count ? visible[index + 1] : nil
                    // Bubbles from one person group together; only the last of a run has a tail.
                    let endsRun = next?.side != message.side && !(typing != nil && next == nil && message.side == .received)
                    row(for: message, at: moment, tail: endsRun,
                        receipt: message.id == lastSent?.id ? receipt(for: message, after: visible) : nil)
                        .padding(.top, previous == nil ? 0 : previous?.side == message.side ? size * 0.12 : size * 0.5)
                }
                if typing != nil {
                    TypingBubble(time: moment, size: size)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, visible.last?.side == .received ? size * 0.12 : size * 0.5)
                        .transition(.scale(scale: 0.5, anchor: .bottomLeading).combined(with: .opacity))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .animation(.spring(response: 0.38, dampingFraction: 0.86), value: visible.map(\.id))
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: typing?.id)
        }
    }

    /// Your line being typed into the field, letter by letter as it's sung, until it's sent.
    private var drafting: (text: String, caret: Bool) {
        guard let message = chat.messages.first(where: { $0.side == .sent && $0.line.start <= time && time < $0.appears }) else {
            return ("", false)
        }
        var text = ""
        for word in message.line.words where word.start <= time {
            let span = min(max(word.end - word.start, 0.05), 0.3)
            let letters = Int((Motion.clamp((time - word.start) / span) * Double(word.text.count)).rounded(.up))
            text += String(word.text.prefix(letters))
            if letters == word.text.count, word.spaceAfter { text += " " }
        }
        return (text, true)
    }

    /// Shakes the conversation when a message slams or shouts in.
    private var shake: CGFloat {
        guard let hit = chat.messages.last(where: { ($0.effect == .slam || $0.effect == .loud) && $0.appears <= time }) else { return 0 }
        let age = time - hit.appears - (hit.effect == .slam ? 0.18 : 0)
        guard age > 0, age < 0.5 else { return 0 }
        return CGFloat(sin(age * 60) * (0.5 - age) * 2) * size * 0.25
    }

    private func receipt(for message: ChatMessage, after visible: [ChatMessage]) -> String {
        visible.contains { $0.id > message.id && $0.side == .received } ? "Read" : "Delivered"
    }

    @ViewBuilder
    private func row(for message: ChatMessage, at moment: TimeInterval, tail: Bool, receipt: String?) -> some View {
        let sent = message.side == .sent
        let age = moment - message.appears
        VStack(alignment: sent ? .trailing : .leading, spacing: size * 0.18) {
            if let reply = message.replyTo.flatMap({ id in chat.messages.first { $0.id == id } }) {
                Quote(text: reply.text, sent: sent, size: size)
            }
            ChatBubble(message: message, time: moment, tail: tail, map: message.place.flatMap { maps.card(for: $0) }, size: size)
                .modifier(Arrival(effect: message.effect, sent: sent, age: age, size: size))
            if sent, let effect = message.effect, age < 3 {
                Text("Sent with \(effect.rawValue)").font(.system(size: size * 0.45)).foregroundStyle(Messages.label)
            } else if let receipt {
                Text(receipt).font(.system(size: size * 0.45, weight: .medium)).foregroundStyle(Messages.label)
            }
        }
        .frame(maxWidth: .infinity, alignment: sent ? .trailing : .leading)
    }
}

/// How a bubble enters, by its effect.
private struct Arrival: ViewModifier {
    var effect: ChatMessage.Effect?
    var sent: Bool
    var age: TimeInterval
    var size: CGFloat

    func body(content: Content) -> some View {
        let (scale, lift, opacity) = arrival
        content
            .scaleEffect(scale, anchor: sent ? .bottomTrailing : .bottomLeading)
            .offset(y: lift * size)
            .opacity(opacity)
    }

    private var arrival: (CGFloat, CGFloat, Double) {
        switch effect {
        case .slam:
            let drop = Motion.backOut(age, duration: 0.32, overshoot: 1.2)
            return (CGFloat(2.2 - 1.2 * drop), CGFloat(-1.5 * (1 - drop)), Motion.clamp(age / 0.08))
        case .loud:
            let swell = Motion.curve(age, [(0, 0.6), (0.18, 1.6), (0.55, 1.6), (0.9, 1)])
            return (CGFloat(swell), 0, Motion.clamp(age / 0.08))
        case .gentle:
            return (CGFloat(0.5 + 0.5 * Motion.smooth(age, duration: 1.4)), 0, Motion.clamp(age / 0.5))
        default:
            let pop = Motion.backOut(age, duration: sent ? 0.42 : 0.3, overshoot: 1.6)
            // Sent ones rise from the message field; received ones pop in where they are.
            return (CGFloat(0.85 + 0.15 * pop), sent ? CGFloat(2.4 * (1 - pop)) : 0, Motion.clamp(age / 0.1))
        }
    }
}

/// One message: a bubble, or a Maps card, with its tapback.
struct ChatBubble: View {
    var message: ChatMessage
    var time: TimeInterval
    /// Only the last bubble of a run has the tail.
    var tail = true
    var map: CGImage?
    var size: CGFloat

    private var sent: Bool { message.side == .sent }

    var body: some View {
        content
            .frame(maxWidth: size * 13, alignment: sent ? .trailing : .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var tapback: some View {
        Group {
            if let tapback = message.tapback, time - message.line.end - 0.35 > 0 {
                TapbackBadge(tapback: tapback, onSent: sent, size: size)
                    .scaleEffect(Motion.backOut(time - message.line.end - 0.35, duration: 0.35, overshoot: 2.4))
                    .offset(x: (sent ? -0.55 : 0.55) * size, y: -0.6 * size)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let place = message.place {
            MapCard(text: words, place: place, map: map, time: time, size: size)
                .overlay(alignment: .topTrailing) { tapback }
        } else {
            words
                .padding(.horizontal, size * 0.62)
                .padding(.vertical, size * 0.36)
                .overlay {
                    if message.effect == .invisibleInk {
                        InkCover(progress: progress, time: time, seed: message.id)
                            .clipShape(RoundedRectangle(cornerRadius: size * 1.05, style: .continuous))
                    }
                }
                .background(BubbleShape(tailOnLeft: !sent, tail: tail, size: size).fill(sent ? Messages.blue : Messages.gray))
                .overlay(alignment: sent ? .topLeading : .topTrailing) { tapback }
        }
    }

    private var progress: Double {
        let words = message.line.words
        return words.isEmpty ? 1 : Double(words.filter { $0.start <= time }.count) / Double(words.count)
    }

    /// The whole line, so the bubble has its full size from the start: theirs types in as it's
    /// sung, the word being sung briefly larger; yours arrives complete.
    private var words: some View {
        let all = message.line.words
        let line = all.enumerated().reduce(Text("")) { text, item in
            let (index, word) = item
            let age = time - word.start
            let shown = sent ? 1 : (age >= 0 ? Motion.clamp(age / 0.12 + 0.3) : 0)
            let swell = sent || age < 0 ? 1 : 1 + 0.2 * (1 - Motion.smooth(age, duration: 0.35))
            return text + Text(word.text + (word.spaceAfter && index < all.count - 1 ? " " : ""))
                .font(.system(size: size * swell, weight: .regular))
                .foregroundColor(.white.opacity(shown))
        }
        return line.multilineTextAlignment(.leading)
    }
}

/// A message bubble with iMessage's little tail at the bottom corner.
struct BubbleShape: Shape {
    var tailOnLeft: Bool
    var tail = true
    var size: CGFloat

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.height / 2, size * 1.05)
        let path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
        guard tail else { return path }
        let unit = size / 17
        var tail = Path()
        tail.move(to: CGPoint(x: 5 * unit, y: rect.height - 15 * unit))
        tail.addCurve(to: CGPoint(x: -5 * unit, y: rect.height), control1: CGPoint(x: 5 * unit, y: rect.height - 5 * unit),
                      control2: CGPoint(x: 1 * unit, y: rect.height - 0.5 * unit))
        tail.addCurve(to: CGPoint(x: 15 * unit, y: rect.height - 4 * unit), control1: CGPoint(x: 3 * unit, y: rect.height + 1 * unit),
                      control2: CGPoint(x: 10 * unit, y: rect.height))
        tail.closeSubpath()
        if !tailOnLeft {
            tail = tail.applying(CGAffineTransform(scaleX: -1, y: 1).translatedBy(x: -rect.width, y: 0))
        }
        // Merged, not just added: the two wind opposite ways, and adding would cut a hole where they overlap.
        return Path(path.cgPath.union(tail.cgPath))
    }
}

/// "•••": the other person is typing.
struct TypingBubble: View {
    var time: TimeInterval
    var size: CGFloat

    var body: some View {
        HStack(spacing: size * 0.22) {
            ForEach(0..<3, id: \.self) { dot in
                let wave = max(0, sin(time * 7 - Double(dot) * 0.9))
                Circle()
                    .fill(.white.opacity(0.35 + 0.5 * wave))
                    .frame(width: size * 0.42, height: size * 0.42)
                    .offset(y: -size * 0.08 * wave)
            }
        }
        .padding(.horizontal, size * 0.6)
        .padding(.vertical, size * 0.48)
        .background(Capsule().fill(Messages.gray))
        .background(alignment: .bottomLeading) {
            Circle().fill(Messages.gray).frame(width: size * 0.42).offset(x: -size * 0.12, y: size * 0.12)
            Circle().fill(Messages.gray).frame(width: size * 0.2).offset(x: -size * 0.38, y: size * 0.34)
        }
    }
}

/// A shared location: a real map with the route to the place, the message, then the place.
struct MapCard<Words: View>: View {
    var text: Words
    var place: String
    var map: CGImage?
    var time: TimeInterval
    var size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                if let map {
                    Image(decorative: map, scale: 1).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [Color(red: 0.2, green: 0.22, blue: 0.3), Color(red: 0.16, green: 0.17, blue: 0.24)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
                Canvas { context, area in
                    let w = area.width, h = area.height
                    // The route: a blue line wandering to the pin, cased in white like Maps draws it.
                    var route = Path()
                    let start = CGPoint(x: w * 0.12, y: h * 0.68), end = CGPoint(x: w * 0.82, y: h * 0.42)
                    route.move(to: start)
                    route.addCurve(to: CGPoint(x: w * 0.45, y: h * 0.6), control1: CGPoint(x: w * 0.22, y: h * 0.4), control2: CGPoint(x: w * 0.33, y: h * 0.78))
                    route.addCurve(to: end, control1: CGPoint(x: w * 0.6, y: h * 0.45), control2: CGPoint(x: w * 0.7, y: h * 0.62))
                    context.stroke(route, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: size * 0.32, lineCap: .round, lineJoin: .round))
                    context.stroke(route, with: .color(Messages.blue), style: StrokeStyle(lineWidth: size * 0.2, lineCap: .round, lineJoin: .round))
                    let ring = size * 0.36
                    context.fill(Path(ellipseIn: CGRect(x: start.x - ring, y: start.y - ring, width: ring * 2, height: ring * 2)), with: .color(.white))
                    let core = size * 0.24
                    context.fill(Path(ellipseIn: CGRect(x: start.x - core, y: start.y - core, width: core * 2, height: core * 2)), with: .color(Messages.blue))
                    let pin = context.resolve(Image(systemName: "mappin.circle.fill"))
                    let bob = sin(time * 3) * size * 0.06
                    context.draw(pin, in: CGRect(x: end.x - size * 0.6, y: end.y - size * 1.25 + bob, width: size * 1.2, height: size * 1.2))
                }
                .foregroundStyle(.white, Color(red: 1, green: 0.27, blue: 0.27))
            }
            .frame(height: size * 3.2)
            .clipped()
            .overlay(alignment: .bottomLeading) {
                Label("Maps", systemImage: "map.fill").font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.9)).padding(size * 0.3)
            }
            VStack(alignment: .leading, spacing: size * 0.2) {
                text.font(.system(size: size, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                Label(place, systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.system(size: size * 0.55, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(.horizontal, size * 0.55)
            .padding(.vertical, size * 0.45)
        }
        .frame(width: size * 12.5, alignment: .leading)
        .background(Messages.gray)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.9, style: .continuous))
    }
}

/// A reply's quote of the message it answers, small and faint, joined to it by a curved line.
struct Quote: View {
    var text: String
    var sent: Bool
    var size: CGFloat

    var body: some View {
        HStack(alignment: .bottom, spacing: size * 0.25) {
            if sent { line }
            Text(text)
                .font(.system(size: size * 0.72, weight: .medium))
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
                .padding(.horizontal, size * 0.5)
                .padding(.vertical, size * 0.26)
                .background(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 1))
                .frame(maxWidth: size * 10, alignment: sent ? .trailing : .leading)
            if !sent { line }
        }
    }

    private var line: some View {
        Path { path in
            path.move(to: CGPoint(x: size * 0.5, y: 0))
            path.addQuadCurve(to: CGPoint(x: sent ? size : 0, y: size * 0.9), control: CGPoint(x: sent ? size : 0, y: 0))
        }
        .stroke(.white.opacity(0.3), lineWidth: 1.5)
        .frame(width: size, height: size * 0.9)
        .offset(y: size * 0.55)
    }
}

/// A tapback in its little bubble on the message's corner.
struct TapbackBadge: View {
    var tapback: ChatMessage.Tapback
    var onSent: Bool
    var size: CGFloat

    var body: some View {
        symbol
            .frame(width: size * 1.55, height: size * 1.55)
            .background(Circle().fill(onSent ? Color(white: 0.26) : Messages.blue))
            .overlay(Circle().strokeBorder(.black.opacity(0.6), lineWidth: size * 0.1))
    }

    @ViewBuilder
    private var symbol: some View {
        switch tapback {
        case .heart: Image(systemName: "heart.fill").font(.system(size: size * 0.7, weight: .bold)).foregroundStyle(Color(red: 1, green: 0.27, blue: 0.4))
        case .haha:
            VStack(spacing: -size * 0.12) { Text("HA"); Text("HA") }
                .font(.system(size: size * 0.38, weight: .heavy)).foregroundStyle(.white)
        case .exclaim: Text("‼").font(.system(size: size * 0.8, weight: .heavy)).foregroundStyle(.white)
        case .question: Text("?").font(.system(size: size * 0.8, weight: .heavy)).foregroundStyle(.white)
        case .thumbsUp: Image(systemName: "hand.thumbsup.fill").font(.system(size: size * 0.65)).foregroundStyle(.white)
        }
    }
}

/// Invisible Ink: a shimmer of specks over the words, thinning as they're sung.
struct InkCover: View {
    var progress: Double
    var time: TimeInterval
    var seed: Int

    var body: some View {
        Canvas { context, area in
            let count = Int(area.width * area.height / 18 * (1 - progress))
            for index in 0..<count {
                let key = UInt64(seed &* 7919 &+ index)
                let x = (Motion.jitter(key) + 1) / 2 * area.width
                let y = (Motion.jitter(key &+ 99) + 1) / 2 * area.height
                let drift = sin(time * 3 + Double(index)) * 1.5
                let alpha = 0.35 + 0.5 * max(0, sin(time * 5 + Double(index) * 1.7))
                let speck = 1.4 + 1.6 * (Motion.jitter(key &+ 7) + 1) / 2
                context.fill(Path(ellipseIn: CGRect(x: x + drift, y: y - drift, width: speck, height: speck)), with: .color(.white.opacity(alpha)))
            }
        }
        .allowsHitTesting(false)
    }
}

/// The message field at the bottom, where your lines are typed letter by letter before they're sent.
struct MessageField: View {
    var text: String
    var caret: Bool
    var time: TimeInterval
    var size: CGFloat

    var body: some View {
        HStack(spacing: size * 0.4) {
            Image(systemName: "plus").font(.system(size: size * 0.75, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                .frame(width: size * 1.5, height: size * 1.5).background(Circle().fill(.white.opacity(0.1)))
            HStack(spacing: 0) {
                if text.isEmpty && !caret {
                    Text("iMessage").foregroundStyle(.white.opacity(0.35))
                } else {
                    Text(text).foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                        .truncationMode(.head)
                    // The caret blinks while you type.
                    Rectangle().fill(Messages.blue)
                        .frame(width: max(1.5, size * 0.07), height: size * 0.95)
                        .opacity((time * 1.8).truncatingRemainder(dividingBy: 1) < 0.55 ? 1 : 0)
                        .padding(.leading, 1)
                }
                Spacer(minLength: size * 0.3)
                Image(systemName: text.isEmpty ? "mic.fill" : "arrow.up.circle.fill")
                    .font(.system(size: size * (text.isEmpty ? 0.7 : 1.05), weight: .semibold))
                    .foregroundStyle(text.isEmpty ? Color.white.opacity(0.4) : Messages.blue)
                    .background(Circle().fill(.white).padding(size * 0.15).opacity(text.isEmpty ? 0 : 1))
            }
            .font(.system(size: size * 0.8))
            .padding(.leading, size * 0.6)
            .padding(.trailing, size * 0.2)
            .frame(height: size * 1.55)
            .background(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 1).background(Capsule().fill(.black.opacity(0.25))))
        }
    }
}
