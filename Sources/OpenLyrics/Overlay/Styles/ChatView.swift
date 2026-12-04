import SwiftUI

/// The "iMessage" style: the song as a text conversation. Their lines arrive as gray bubbles that
/// type in word by word after a "•••"; yours are typed into the message field and sent up in the
/// album's color. Older messages scroll up and fade.
struct ChatView: View {
    var chat: ChatScript
    var time: TimeInterval
    var colors: LyricColors
    /// The message text size; everything else is measured from it.
    var size: CGFloat
    var beat: Beat

    /// Messages kept on screen. Sane range: 3–8.
    private static let shown = 6

    var body: some View {
        let visible = Array(chat.messages.filter { $0.appears <= time }.suffix(Self.shown))
        let typing = chat.messages.first { message in
            message.typingFrom.map { time >= $0 && time < message.line.start } ?? false
        }
        let lastSent = visible.last { $0.side == .sent }
        VStack(spacing: size * 0.55) {
            // The conversation keeps its newest message at the bottom; older ones scroll off the top.
            Color.clear.overlay(alignment: .bottom) {
            VStack(spacing: size * 0.32) {
                if visible.first?.id == 0 || (visible.isEmpty && typing != nil) {
                    header
                }
                ForEach(visible) { message in
                    row(for: message, receipt: message.id == lastSent?.id ? receipt(for: message, after: visible) : nil)
                        .transition(.identity)
                }
                if let typing {
                    TypingBubble(time: time, size: size)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.scale(scale: 0.5, anchor: .bottomLeading).combined(with: .opacity))
                        .id("typing-\(typing.id)")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .offset(x: shake)
            .animation(.spring(response: 0.38, dampingFraction: 0.86), value: visible.map(\.id))
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: typing?.id)
            }
            .clipped()
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.32)],
                                 startPoint: .top, endPoint: .bottom))
            if chat.messages.contains(where: { $0.side == .sent }) {
                MessageField(text: drafting, accent: accent(for: chat.messages.first { $0.side == .sent }?.id ?? 0), size: size)
            }
        }
        .frame(width: size * 19)
        .scaleEffect(1 + 0.012 * beat.pulse)
        .shadow(color: .black.opacity(0.35), radius: size * 0.3, y: size * 0.08)
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        VStack(spacing: 2) {
            Text("iMessage").font(.system(size: size * 0.5, weight: .semibold))
            Text("Today \(Date.now.formatted(date: .omitted, time: .shortened))").font(.system(size: size * 0.5))
        }
        .foregroundStyle(.white.opacity(0.45))
        .frame(maxWidth: .infinity)
        .padding(.bottom, size * 0.2)
    }

    /// The words of the line being sung on your side, typed into the field until it's sent.
    private var drafting: String {
        guard let message = chat.messages.first(where: { $0.side == .sent && $0.line.start <= time && time < $0.appears }) else { return "" }
        return message.line.words.filter { $0.start <= time }.map(\.text).joined(separator: " ")
    }

    /// Shakes the conversation when a message slams or shouts in.
    private var shake: CGFloat {
        guard let hit = chat.messages.last(where: { ($0.effect == .slam || $0.effect == .loud) && $0.appears <= time }) else { return 0 }
        let age = time - hit.appears - (hit.effect == .slam ? 0.18 : 0)
        guard age > 0, age < 0.5 else { return 0 }
        return CGFloat(sin(age * 60) * (0.5 - age) * 2) * size * 0.25
    }

    private func accent(for id: Int) -> Color {
        colors.resolved(slot: id).highlight.mixed(with: PaletteColor(red: 0.1, green: 0.1, blue: 0.15), 0.12).color
    }

    private func receipt(for message: ChatMessage, after visible: [ChatMessage]) -> String {
        visible.contains { $0.id > message.id && $0.side == .received } ? "Read" : "Delivered"
    }

    @ViewBuilder
    private func row(for message: ChatMessage, receipt: String?) -> some View {
        let sent = message.side == .sent
        let age = time - message.appears
        VStack(alignment: sent ? .trailing : .leading, spacing: size * 0.18) {
            if let reply = message.replyTo.flatMap({ id in chat.messages.first { $0.id == id } }) {
                Quote(text: reply.text, sent: sent, size: size)
            }
            ChatBubble(message: message, time: time, accent: accent(for: message.id), size: size)
                .modifier(Arrival(effect: message.effect, sent: sent, age: age, size: size))
            if sent, let effect = message.effect, age < 3 {
                Text("Sent with \(effect.rawValue)").font(.system(size: size * 0.45)).foregroundStyle(.white.opacity(0.45))
            } else if let receipt {
                Text(receipt).font(.system(size: size * 0.45, weight: .medium)).foregroundStyle(.white.opacity(0.45))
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
    var accent: Color
    var size: CGFloat

    private var sent: Bool { message.side == .sent }
    private static let received = Color(white: 0.19)

    var body: some View {
        content
            .frame(maxWidth: size * 13, alignment: sent ? .trailing : .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var tapback: some View {
        Group {
            if let tapback = message.tapback, time - message.line.end - 0.35 > 0 {
                TapbackBadge(tapback: tapback, onSent: sent, accent: accent, size: size)
                    .scaleEffect(Motion.backOut(time - message.line.end - 0.35, duration: 0.35, overshoot: 2.4))
                    .offset(x: (sent ? -0.55 : 0.55) * size, y: -0.6 * size)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if let place = message.place {
            MapCard(text: words, place: place, time: time, size: size)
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
                .background(BubbleShape(tailOnLeft: !sent, size: size).fill(sent ? accent : Self.received))
                .overlay(alignment: sent ? .topLeading : .topTrailing) { tapback }
                .animation(.easeOut(duration: 0.14), value: typed)
        }
    }

    /// Words shown: theirs type in as they're sung; yours arrive complete. Invisible ink keeps the
    /// whole line in place, hidden until sung.
    private var typed: Int {
        guard !sent, message.effect != .invisibleInk else { return message.line.words.count }
        return message.line.words.filter { $0.start <= time }.count
    }

    private var progress: Double {
        let words = message.line.words
        return words.isEmpty ? 1 : Double(words.filter { $0.start <= time }.count) / Double(words.count)
    }

    private var words: some View {
        let ink = message.effect == .invisibleInk
        let line = message.line.words.prefix(max(typed, 1)).enumerated().reduce(Text("")) { text, item in
            let (index, word) = item
            // The newest word fades in; inked words stay clear until sung.
            let shown = ink ? (word.start <= time ? 1 : 0) : (sent ? 1 : Motion.clamp((time - word.start) / 0.15 + 0.25))
            return text + Text(word.text + (word.spaceAfter && index < message.line.words.count - 1 ? " " : ""))
                .foregroundColor(.white.opacity(shown))
        }
        return line.font(.system(size: size, weight: .medium))
            .multilineTextAlignment(.leading)
    }
}

/// A message bubble with iMessage's little tail at the bottom corner.
struct BubbleShape: Shape {
    var tailOnLeft: Bool
    var size: CGFloat

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.height / 2, size * 1.05)
        let path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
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
        .background(Capsule().fill(Color(white: 0.19)))
        .background(alignment: .bottomLeading) {
            Circle().fill(Color(white: 0.19)).frame(width: size * 0.42).offset(x: -size * 0.12, y: size * 0.12)
            Circle().fill(Color(white: 0.19)).frame(width: size * 0.2).offset(x: -size * 0.38, y: size * 0.34)
        }
    }
}

/// A shared location: a map with a pulsing blue dot over the message, the place beneath.
struct MapCard<Words: View>: View {
    var text: Words
    var place: String
    var time: TimeInterval
    var size: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Canvas { context, area in
                let w = area.width, h = area.height
                context.fill(Path(CGRect(origin: .zero, size: area)), with: .linearGradient(
                    Gradient(colors: [Color(red: 0.22, green: 0.5, blue: 0.4), Color(red: 0.18, green: 0.42, blue: 0.34)]),
                    startPoint: .zero, endPoint: CGPoint(x: w, y: h)))
                // A river, a park and a few roads.
                var water = Path()
                water.move(to: CGPoint(x: 0, y: h * 0.78))
                water.addCurve(to: CGPoint(x: w, y: h * 0.62), control1: CGPoint(x: w * 0.35, y: h * 0.5), control2: CGPoint(x: w * 0.6, y: h * 0.95))
                context.stroke(water, with: .color(Color(red: 0.35, green: 0.6, blue: 0.75).opacity(0.55)), lineWidth: size * 0.5)
                context.fill(Path(ellipseIn: CGRect(x: w * 0.08, y: h * 0.12, width: w * 0.2, height: h * 0.35)), with: .color(.white.opacity(0.06)))
                for road in [(0.1, 0.0, 0.3, 1.0), (0.0, 0.35, 1.0, 0.25), (0.62, 0.0, 0.85, 1.0), (0.4, 1.0, 1.0, 0.1)] {
                    var path = Path()
                    path.move(to: CGPoint(x: w * road.0, y: h * road.1))
                    path.addLine(to: CGPoint(x: w * road.2, y: h * road.3))
                    context.stroke(path, with: .color(.white.opacity(0.22)), lineWidth: size * 0.12)
                }
                let dot = CGPoint(x: w * 0.6, y: h * 0.5)
                let pulse = (time * 0.8).truncatingRemainder(dividingBy: 1)
                let halo = size * (0.5 + 1.1 * pulse)
                context.fill(Path(ellipseIn: CGRect(x: dot.x - halo, y: dot.y - halo, width: halo * 2, height: halo * 2)),
                             with: .color(Color(red: 0.25, green: 0.55, blue: 1).opacity(0.35 * (1 - pulse))))
                let ring = size * 0.5, core = size * 0.34
                context.fill(Path(ellipseIn: CGRect(x: dot.x - ring, y: dot.y - ring, width: ring * 2, height: ring * 2)), with: .color(.white))
                context.fill(Path(ellipseIn: CGRect(x: dot.x - core, y: dot.y - core, width: core * 2, height: core * 2)),
                             with: .color(Color(red: 0.2, green: 0.5, blue: 1)))
            }
            .frame(height: size * 2.8)
            .overlay(alignment: .bottomLeading) {
                Label("Maps", systemImage: "map.fill").font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85)).padding(size * 0.3)
            }
            VStack(alignment: .leading, spacing: size * 0.15) {
                text.fixedSize(horizontal: false, vertical: true)
                Label(place, systemImage: "location.fill")
                    .font(.system(size: size * 0.55, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(.horizontal, size * 0.5)
            .padding(.vertical, size * 0.4)
        }
        .frame(width: size * 12.5, alignment: .leading)
        .background(Color(white: 0.19).opacity(0.96))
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
    var accent: Color
    var size: CGFloat

    var body: some View {
        symbol
            .frame(width: size * 1.55, height: size * 1.55)
            .background(Circle().fill(onSent ? Color(white: 0.26) : accent))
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

/// The message field at the bottom, where your lines are typed before they're sent.
struct MessageField: View {
    var text: String
    var accent: Color
    var size: CGFloat

    var body: some View {
        HStack(spacing: size * 0.4) {
            Image(systemName: "plus").font(.system(size: size * 0.75, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                .frame(width: size * 1.5, height: size * 1.5).background(Circle().fill(.white.opacity(0.1)))
            HStack {
                Text(text.isEmpty ? "iMessage" : text)
                    .font(.system(size: size * 0.8, weight: .medium))
                    .foregroundStyle(.white.opacity(text.isEmpty ? 0.35 : 0.95))
                    .lineLimit(1)
                    .truncationMode(.head)
                Spacer(minLength: size * 0.3)
                Image(systemName: text.isEmpty ? "mic.fill" : "arrow.up.circle.fill")
                    .font(.system(size: size * (text.isEmpty ? 0.7 : 1.05), weight: .semibold))
                    .foregroundStyle(text.isEmpty ? Color.white.opacity(0.4) : accent)
                    .background(Circle().fill(.white).padding(size * 0.15).opacity(text.isEmpty ? 0 : 1))
            }
            .padding(.leading, size * 0.6)
            .padding(.trailing, size * 0.2)
            .frame(height: size * 1.55)
            .background(Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 1).background(Capsule().fill(.black.opacity(0.25))))
        }
    }
}
