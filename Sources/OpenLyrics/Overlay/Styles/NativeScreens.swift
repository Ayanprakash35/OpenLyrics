import SwiftUI

/// The words of a line as sung so far: theirs type in, the newest word fading up.
private func typedText(_ line: LyricLine, at time: TimeInterval, size: CGFloat, weight: Font.Weight = .regular) -> Text {
    let all = line.words
    return all.enumerated().reduce(Text("")) { text, item in
        let (index, word) = item
        let age = time - word.start
        let shown = age >= 0 ? Motion.clamp(age / 0.12 + 0.3) : 0
        return text + Text(word.text + (word.spaceAfter && index < all.count - 1 ? " " : ""))
            .font(.system(size: size, weight: weight))
            .foregroundColor(.white.opacity(shown))
    }
}

// MARK: - Money

/// The "Native Design Money" style: the song as a run of payments. Each line arrives as a
/// transaction under a Cash card — sent or received, the line as its note — and now and then
/// Apple Pay confirms one with a tick.
struct MoneyView: View {
    var chat: ChatScript
    var time: TimeInterval
    var size: CGFloat

    private static let green = Color(red: 0.2, green: 0.84, blue: 0.4)

    var body: some View {
        let arrived = chat.messages.filter { $0.line.start <= time }
        let balance = arrived.reduce(500) { $0 + ($1.side == .received ? $1.amount : -$1.amount) }
        let rows = Array(arrived.suffix(5).reversed())
        VStack(alignment: .leading, spacing: size * 0.6) {
            card(balance: balance)
            Text("Latest Transactions").font(.system(size: size * 0.85, weight: .bold)).foregroundStyle(.white)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, message in
                    row(message, newest: index == 0)
                    if index < rows.count - 1 { Divider().overlay(.white.opacity(0.1)).padding(.leading, size * 2.6) }
                }
            }
            .padding(.vertical, size * 0.3)
            .background(RoundedRectangle(cornerRadius: size * 0.8, style: .continuous).fill(Messages.gray))
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: rows.map(\.id))
            Spacer(minLength: 0)
        }
        .frame(width: size * 18)
        .overlay(alignment: .bottom) { applePay }
        .environment(\.colorScheme, .dark)
        .shadow(color: .black.opacity(0.35), radius: size * 0.3, y: size * 0.08)
    }

    private func card(balance: Int) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: size * 0.9, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.2), Color(white: 0.06)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: size * 0.9, style: .continuous).strokeBorder(.white.opacity(0.12)))
            VStack(alignment: .leading) {
                HStack(spacing: size * 0.15) {
                    Image(systemName: "applelogo")
                    Text("Cash")
                }
                .font(.system(size: size * 1.1, weight: .semibold))
                Spacer()
                Text("Balance").font(.system(size: size * 0.5, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                Text(balance, format: .currency(code: "USD")).font(.system(size: size * 1.3, weight: .semibold, design: .rounded))
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.4), value: balance)
            }
            .foregroundStyle(.white)
            .padding(size * 0.75)
        }
        .frame(height: size * 6.4)
    }

    private func row(_ message: ChatMessage, newest: Bool) -> some View {
        let received = message.side == .received
        let age = time - message.line.start
        return HStack(spacing: size * 0.55) {
            Image(systemName: received ? "arrow.down.left" : "arrow.up.right")
                .font(.system(size: size * 0.6, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: size * 1.6, height: size * 1.6)
                .background(Circle().fill(received ? Self.green : Messages.blue))
            VStack(alignment: .leading, spacing: size * 0.08) {
                (newest ? typedText(message.line, at: time, size: size * 0.78, weight: .semibold)
                        : Text(message.text).font(.system(size: size * 0.78, weight: .semibold)).foregroundColor(.white))
                    .lineLimit(2)
                Text(received ? "Apple Cash · Received" : message.effect == nil ? "Apple Cash · Sent" : "Apple Pay")
                    .font(.system(size: size * 0.55)).foregroundStyle(.white.opacity(0.5))
            }
            Spacer(minLength: size * 0.3)
            Text("\(received ? "+" : "−")$\(message.amount).00")
                .font(.system(size: size * 0.8, weight: .semibold, design: .rounded))
                .foregroundStyle(received ? Self.green : .white)
                .opacity(newest ? Motion.clamp(age / 0.3) : 1)
        }
        .padding(.horizontal, size * 0.6)
        .padding(.vertical, size * 0.42)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    /// Lines sent with an effect are paid with Apple Pay: the sheet rises and ticks as the line ends.
    @ViewBuilder
    private var applePay: some View {
        if let paid = chat.messages.last(where: { $0.side == .sent && $0.effect != nil && time >= $0.line.end - 0.3 && time < $0.line.end + 1.6 }) {
            let age = time - paid.line.end + 0.3
            let rise = Motion.backOut(age, duration: 0.4, overshoot: 1.2) * (1 - Motion.smooth(age - 1.5, duration: 0.4))
            VStack(spacing: size * 0.45) {
                ZStack {
                    Circle().stroke(Messages.blue, lineWidth: size * 0.14).frame(width: size * 2.4)
                    Image(systemName: "checkmark").font(.system(size: size * 1.1, weight: .bold)).foregroundStyle(Messages.blue)
                        .scaleEffect(Motion.backOut(age - 0.3, duration: 0.3, overshoot: 2))
                }
                Text("Done").font(.system(size: size * 0.8, weight: .semibold)).foregroundStyle(.white)
                Text("$\(paid.amount).00 · Apple Pay").font(.system(size: size * 0.55)).foregroundStyle(.white.opacity(0.55))
            }
            .padding(size * 0.9)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: size * 1.2, style: .continuous).fill(Color(white: 0.11)))
            .offset(y: (1 - rise) * size * 9)
            .opacity(rise)
        }
    }
}

// MARK: - Map

/// The "Native Design Map" style: a walk across San Francisco. Each line drops a pin at the next
/// stop with the line in its callout; the blue route follows, and the map glides along.
struct MapStyleView: View {
    var chat: ChatScript
    var time: TimeInterval
    var size: CGFloat
    @ObservedObject private var maps = MapSnapshots.shared

    init(chat: ChatScript, time: TimeInterval, size: CGFloat) {
        self.chat = chat
        self.time = time
        self.size = size
    }

    /// How much the map is enlarged on screen. Sane range: 0.5–2.
    private static let zoom = 0.85

    var body: some View {
        let current = chat.messages.lastIndex { $0.line.start <= time } ?? -1
        Canvas { context, area in
            let frame = CGRect(origin: .zero, size: area)
            context.clip(to: Path(roundedRect: frame, cornerRadius: size * 1.2, style: .continuous))
            guard let city = maps.city, !city.stops.isEmpty else {
                context.fill(Path(frame), with: .color(Color(red: 0.13, green: 0.14, blue: 0.18)))
                context.draw(Text("Loading the map…").font(.system(size: size * 0.7)).foregroundColor(.white.opacity(0.5)),
                             at: CGPoint(x: frame.midX, y: frame.midY))
                return
            }
            let stops = city.stops
            func stop(_ index: Int) -> CGPoint { stops[((index % stops.count) + stops.count) % stops.count] }
            // The camera glides from the last stop to this one.
            let glide = current >= 0 ? Motion.smooth(time - chat.messages[current].line.start, duration: 1.2) : 1
            let from = stop(max(current - 1, 0)), to = stop(max(current, 0))
            let camera = CGPoint(x: from.x + (to.x - from.x) * glide, y: from.y + (to.y - from.y) * glide)
            let scale = Self.zoom * area.width / 1100
            func screen(_ p: CGPoint) -> CGPoint {
                CGPoint(x: frame.midX + (p.x - camera.x) * scale, y: frame.midY + size * 1.5 + (p.y - camera.y) * scale)
            }
            let image = context.resolve(Image(decorative: city.image, scale: 1))
            let origin = screen(.zero)
            context.draw(image, in: CGRect(x: origin.x, y: origin.y, width: CGFloat(city.image.width) * scale, height: CGFloat(city.image.height) * scale))
            guard current >= 0 else { return }

            // The route so far, the newest leg drawn as the camera travels.
            var route = Path()
            route.move(to: screen(stop(0)))
            for index in 1..<max(current + 1, 1) where index < current { route.addLine(to: screen(stop(index))) }
            if current > 0 {
                let last = stop(current - 1), next = stop(current)
                route.addLine(to: screen(CGPoint(x: last.x + (next.x - last.x) * glide, y: last.y + (next.y - last.y) * glide)))
            }
            context.stroke(route, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: size * 0.42, lineCap: .round, lineJoin: .round))
            context.stroke(route, with: .color(Messages.blue), style: StrokeStyle(lineWidth: size * 0.26, lineCap: .round, lineJoin: .round))

            let pin = context.resolve(Image(systemName: "mappin.circle.fill"))
            for index in max(0, current - 6)..<current {
                let at = screen(stop(index))
                context.draw(pin, in: CGRect(x: at.x - size * 0.55, y: at.y - size * 1.1, width: size * 1.1, height: size * 1.1))
            }
            // Where you are now: a blue dot with its halo.
            let here = screen(camera)
            let pulse = (time * 0.9).truncatingRemainder(dividingBy: 1)
            let halo = size * (0.6 + 1.2 * pulse)
            context.fill(Path(ellipseIn: CGRect(x: here.x - halo, y: here.y - halo, width: halo * 2, height: halo * 2)),
                         with: .color(Messages.blue.opacity(0.35 * (1 - pulse))))
            for (radius, color) in [(size * 0.5, Color.white), (size * 0.34, Messages.blue)] {
                context.fill(Path(ellipseIn: CGRect(x: here.x - radius, y: here.y - radius, width: radius * 2, height: radius * 2)), with: .color(color))
            }
        }
        .foregroundStyle(.white, Color(red: 1, green: 0.27, blue: 0.27))
        .overlay(alignment: .top) { callout(current) }
        .overlay(alignment: .topLeading) {
            Label("San Francisco", systemImage: "magnifyingglass")
                .font(.system(size: size * 0.6, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, size * 0.6).padding(.vertical, size * 0.35)
                .background(Capsule().fill(.black.opacity(0.55)))
                .padding(size * 0.6)
        }
        .frame(width: size * 24, height: size * 16)
        .onAppear { maps.loadCity() }
        .environment(\.colorScheme, .dark)
        .shadow(color: .black.opacity(0.4), radius: size * 0.4, y: size * 0.1)
    }

    /// The line at the current stop, typing in, with the stop's name under it.
    @ViewBuilder
    private func callout(_ current: Int) -> some View {
        if current >= 0 {
            let message = chat.messages[current]
            let stop = MapSnapshots.walk[current % MapSnapshots.walk.count]
            VStack(alignment: .leading, spacing: size * 0.18) {
                typedText(message.line, at: time, size: size * 0.95, weight: .semibold).fixedSize(horizontal: false, vertical: true)
                Label(stop.name, systemImage: "mappin.and.ellipse")
                    .font(.system(size: size * 0.55, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            }
            .padding(.horizontal, size * 0.6).padding(.vertical, size * 0.45)
            .frame(maxWidth: size * 14, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: size * 0.7, style: .continuous).fill(Messages.gray.opacity(0.94)))
            .padding(.top, size * 2.4)
            .scaleEffect(0.9 + 0.1 * Motion.backOut(time - message.line.start, duration: 0.35, overshoot: 1.6))
            .id(message.id)
            .transition(.opacity)
        }
    }
}

// MARK: - Notifications

/// The "Native Design Notifications" style: lines arrive as lock-screen notifications from all
/// sorts of apps. The newest slides in on top; older ones collapse into a stack. Now and then a line
/// takes a widget instead.
struct NotificationsView: View {
    var chat: ChatScript
    var time: TimeInterval
    var size: CGFloat

    private struct App {
        var name: String
        var symbol: String
        var colors: [Color]
        var sender: String
    }

    private static let apps: [App] = [
        App(name: "Messages", symbol: "message.fill", colors: [Color(red: 0.4, green: 0.9, blue: 0.4), Color(red: 0.15, green: 0.75, blue: 0.3)], sender: "Alex"),
        App(name: "Music", symbol: "music.note", colors: [Color(red: 1, green: 0.38, blue: 0.45), Color(red: 0.98, green: 0.17, blue: 0.3)], sender: "Now Playing"),
        App(name: "Mail", symbol: "envelope.fill", colors: [Color(red: 0.3, green: 0.7, blue: 1), Color(red: 0.08, green: 0.45, blue: 0.98)], sender: "Jordan"),
        App(name: "Calendar", symbol: "calendar", colors: [Color(white: 1), Color(white: 0.92)], sender: "Up Next"),
        App(name: "Reminders", symbol: "checklist", colors: [Color(red: 1, green: 0.7, blue: 0.2), Color(red: 1, green: 0.55, blue: 0.1)], sender: "Today"),
        App(name: "Notes", symbol: "note.text", colors: [Color(red: 1, green: 0.85, blue: 0.3), Color(red: 0.98, green: 0.75, blue: 0.1)], sender: "New Note"),
    ]

    /// Lines between widgets. Sane range: 4–12.
    private static let widgetEvery = 6

    var body: some View {
        let arrived = chat.messages.filter { $0.line.start <= time }
        let widget = arrived.last { $0.id % Self.widgetEvery == Self.widgetEvery - 1 }
        let notes = Array(arrived.filter { $0.id != widget?.id }.suffix(6).reversed())
        VStack(spacing: size * 0.4) {
            if let widget, time - widget.line.start < 12 {
                widgetView(widget)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
            ForEach(Array(notes.prefix(3).enumerated()), id: \.element.id) { index, message in
                notification(message, live: index == 0 && message.id == arrived.last?.id)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            if notes.count > 3 {
                // The rest, stacked behind.
                ZStack(alignment: .top) {
                    ForEach(0..<min(notes.count - 3, 2), id: \.self) { depth in
                        RoundedRectangle(cornerRadius: size * 1.1, style: .continuous).fill(Color(white: 0.2).opacity(0.75 - 0.2 * Double(depth)))
                            .frame(height: size * 1.2)
                            .padding(.horizontal, size * (0.6 + 0.6 * Double(depth)))
                            .offset(y: size * 0.45 * Double(depth))
                    }
                    Text("\(notes.count - 3) more").font(.system(size: size * 0.5, weight: .medium)).foregroundStyle(.white.opacity(0.5))
                        .offset(y: size * 0.2)
                }
            }
            Spacer(minLength: 0)
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.82), value: notes.map(\.id))
        .frame(width: size * 19)
        .environment(\.colorScheme, .dark)
        .shadow(color: .black.opacity(0.3), radius: size * 0.3, y: size * 0.08)
    }

    private func icon(_ app: App) -> some View {
        Image(systemName: app.symbol)
            .font(.system(size: size * 0.9, weight: .semibold))
            .foregroundStyle(app.name == "Calendar" ? Color.red : .white)
            .frame(width: size * 1.9, height: size * 1.9)
            .background(RoundedRectangle(cornerRadius: size * 0.45, style: .continuous)
                .fill(LinearGradient(colors: app.colors, startPoint: .top, endPoint: .bottom)))
    }

    private func notification(_ message: ChatMessage, live: Bool) -> some View {
        let app = Self.apps[message.id % Self.apps.count]
        let age = time - message.line.start
        return HStack(alignment: .top, spacing: size * 0.55) {
            icon(app)
            VStack(alignment: .leading, spacing: size * 0.08) {
                HStack {
                    Text(app.sender).font(.system(size: size * 0.75, weight: .semibold))
                    Spacer()
                    Text(age < 60 ? "now" : "\(Int(age / 60))m ago").font(.system(size: size * 0.55)).foregroundStyle(.white.opacity(0.5))
                }
                (live ? typedText(message.line, at: time, size: size * 0.75)
                      : Text(message.text).font(.system(size: size * 0.75)).foregroundColor(.white.opacity(0.85)))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.white)
        .padding(size * 0.6)
        .background(RoundedRectangle(cornerRadius: size * 1.1, style: .continuous).fill(Color(white: 0.17).opacity(0.86)))
    }

    /// A Now Playing widget, the line large in it.
    private func widgetView(_ message: ChatMessage) -> some View {
        let words = message.line.words
        let sung = words.isEmpty ? 1 : Double(words.filter { $0.start <= time }.count) / Double(words.count)
        return VStack(alignment: .leading, spacing: size * 0.4) {
            HStack(spacing: size * 0.3) {
                Image(systemName: "waveform").foregroundStyle(Color(red: 1, green: 0.3, blue: 0.4))
                Text("NOW PLAYING").font(.system(size: size * 0.5, weight: .bold)).foregroundStyle(.white.opacity(0.6))
            }
            .font(.system(size: size * 0.6, weight: .bold))
            typedText(message.line, at: time, size: size * 1.25, weight: .bold).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            GeometryReader { bar in
                Capsule().fill(.white.opacity(0.18))
                    .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: bar.size.width * sung) }
            }
            .frame(height: size * 0.18)
        }
        .padding(size * 0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: size * 1.3, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.32, green: 0.12, blue: 0.2), Color(red: 0.14, green: 0.07, blue: 0.14)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing)))
    }
}
