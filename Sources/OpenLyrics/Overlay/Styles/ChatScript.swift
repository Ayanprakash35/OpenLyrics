import Foundation

/// One lyric line as a text message.
struct ChatMessage: Sendable, Identifiable {
    enum Side: Sendable { case received, sent }

    /// iMessage's bubble effects.
    enum Effect: String, Sendable {
        case slam = "Slam"
        case loud = "Loud"
        case gentle = "Gentle"
        case invisibleInk = "Invisible Ink"
    }

    /// The reactions iMessage pins to a bubble's corner.
    enum Tapback: Sendable { case heart, haha, exclaim, question, thumbsUp }

    var id: Int
    var line: LyricLine
    var side: Side
    /// Shown as a Maps card with this place under the text.
    var place: String?
    /// The earlier message this one replies to, quoted above it.
    var replyTo: Int?
    var tapback: Tapback?
    var effect: Effect?
    /// When the bubble joins the conversation: a received one as its first word is sung (it types
    /// in from there), a sent one when its line is done and it's sent.
    var appears: TimeInterval
    /// For a received message, when the other person starts typing ("•••").
    var typingFrom: TimeInterval?

    var text: String { line.text }
}

/// Tuning for the iMessage style.
enum ChatConfig {
    /// Seconds the typing bubble shows before a received message. Sane range: 0.4–1.5.
    static let typingLead: TimeInterval = 1
    /// Messages between two tapbacks, and between two effects. Sane range: 1–8.
    static let tapbackGap = 3
    static let effectGap = 1
    /// Lines a repeat must be from its original to be shown as a reply. Sane range: 2–10.
    static let replyDistance = 3
}

/// Turns lyrics into a conversation: which lines are received and which sent, which become Maps
/// cards, replies, tapbacks and bubble effects. Decided once per song, from the words alone.
struct ChatScript: Sendable {
    var messages: [ChatMessage] = []
    /// Moments something moves besides the words: typing starts, sends, tapbacks.
    var events: [TimeInterval] = []

    static let empty = ChatScript()

    init() {}

    init(lyrics: Lyrics) {
        let lines = lyrics.lines.filter { !$0.isGap && !$0.words.isEmpty }
        guard !lines.isEmpty else { return }
        let keys = lines.map { TrackMatcher.normalize($0.text) }
        var counts: [String: Int] = [:]
        for key in keys { counts[key, default: 0] += 1 }

        // Lines the song repeats (its chorus) are yours; the rest are theirs. A song that repeats
        // everything, or nothing, takes turns at each pause instead.
        var sides = keys.map { (counts[$0] ?? 0) > 1 ? ChatMessage.Side.sent : .received }
        let sentShare = Double(sides.filter { $0 == .sent }.count) / Double(sides.count)
        if sentShare < 0.15 || sentShare > 0.85 {
            var side = ChatMessage.Side.received
            for index in lines.indices {
                if index > 0, lines[index].start - lines[index - 1].end > 2 { side = side == .sent ? .received : .sent }
                sides[index] = side
            }
        }

        var firstIndex: [String: Int] = [:]
        var replied: Set<String> = []
        var lastTapback = -100, lastEffect = -100, lastSlam = -100
        var hasPlace = false
        for (index, line) in lines.enumerated() {
            let next = index + 1 < lines.count ? lines[index + 1].start : line.end + 1
            let sends = min(line.end, next)
            var message = ChatMessage(id: index, line: line, side: sides[index],
                                      appears: sides[index] == .sent ? sends : line.start)
            let words = line.words.map { $0.text }
            message.place = Places.place(in: words)
            hasPlace = hasPlace || message.place != nil

            let key = keys[index]
            if let first = firstIndex[key], index - first >= ChatConfig.replyDistance, !replied.contains(key) {
                message.replyTo = first
                replied.insert(key)
            } else if firstIndex[key] == nil {
                firstIndex[key] = index
            }

            if index - lastTapback >= ChatConfig.tapbackGap, let tapback = Self.tapback(for: line.text) {
                message.tapback = tapback
                lastTapback = index
            }
            if index - lastEffect >= ChatConfig.effectGap {
                if let effect = Self.effect(for: line.text) {
                    message.effect = effect
                    lastEffect = index
                }
            }
            // A chorus arriving after the other side has had its say lands with a slam.
            if message.effect == nil, message.side == .sent, index >= 2, sides[index - 1] == .received, sides[index - 2] == .received,
               index - lastSlam >= 8 {
                message.effect = .slam
                lastSlam = index
            }
            if message.side == .received {
                // Lines usually run straight into each other, so typing may start once the previous
                // line's last word is under way.
                let earliest = index > 0 ? max(messages.last!.appears, lines[index - 1].words.last?.start ?? lines[index - 1].start) + 0.4 : -.infinity
                let from = max(earliest, line.start - ChatConfig.typingLead)
                if line.start - from >= 0.3 { message.typingFrom = from }
            }
            messages.append(message)
        }
        // Every conversation gets a Maps card, as Messages shows a shared location.
        if !hasPlace, messages.count > 1 {
            let pick = messages.count > 2 ? 1 : 0
            let seed = keys[0].unicodeScalars.reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1.value) }
            messages[pick].place = Places.landmarks[Int(seed % UInt64(Places.landmarks.count))]
        }
        events = messages.flatMap { message in
            [message.appears, message.typingFrom, message.line.end + 0.35].compactMap { $0 }
        }.sorted()
    }

    static func tapback(for text: String) -> ChatMessage.Tapback? {
        let words = Set(TrackMatcher.normalize(text).split(separator: " ").map(String.init))
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.hasSuffix("?") { return .question }
        if trimmed.hasSuffix("!") { return .exclaim }
        if !words.isDisjoint(with: ["love", "heart", "darling", "baby", "babe", "kiss", "pyaar", "ishq", "dil"]) { return .heart }
        if !words.isDisjoint(with: ["haha", "laugh", "laughing", "funny", "joke", "lol", "crazy"]) { return .haha }
        if !words.isDisjoint(with: ["yeah", "yes", "okay", "ok", "alright", "sure"]) { return .thumbsUp }
        return nil
    }

    static func effect(for text: String) -> ChatMessage.Effect? {
        let words = Set(TrackMatcher.normalize(text).split(separator: " ").map(String.init))
        if !words.isDisjoint(with: ["secret", "secrets", "hidden", "hide", "mystery", "invisible", "disguise"]) { return .invisibleInk }
        if !words.isDisjoint(with: ["whisper", "whispers", "quiet", "quietly", "softly", "gentle", "gently", "hush", "slowly"]) { return .gentle }
        let letters = text.filter(\.isLetter)
        if letters.count >= 6, letters == letters.uppercased(), letters != letters.lowercased() { return .loud }
        if !words.isDisjoint(with: ["shout", "scream", "screaming", "loud", "louder", "yell"]) { return .loud }
        return nil
    }
}

/// Places a song might mention, for Maps cards.
enum Places {
    private static let pairs: [String: String] = [
        "new york": "New York, NY", "los angeles": "Los Angeles, CA", "san francisco": "San Francisco, CA",
        "las vegas": "Las Vegas, NV", "hong kong": "Hong Kong", "new orleans": "New Orleans, LA",
        "rio de": "Rio de Janeiro, Brazil", "buenos aires": "Buenos Aires, Argentina", "abu dhabi": "Abu Dhabi, UAE",
    ]
    private static let singles: [String: String] = [
        "paris": "Paris, France", "london": "London, England", "tokyo": "Tokyo, Japan", "nyc": "New York, NY",
        "brooklyn": "Brooklyn, NY", "manhattan": "Manhattan, NY", "hollywood": "Hollywood, CA", "california": "California",
        "miami": "Miami, FL", "vegas": "Las Vegas, NV", "chicago": "Chicago, IL", "texas": "Texas", "atlanta": "Atlanta, GA",
        "detroit": "Detroit, MI", "nashville": "Nashville, TN", "memphis": "Memphis, TN", "seattle": "Seattle, WA",
        "boston": "Boston, MA", "malibu": "Malibu, CA", "toronto": "Toronto, Canada", "canada": "Canada",
        "mexico": "Mexico", "havana": "Havana, Cuba", "rio": "Rio de Janeiro, Brazil", "brazil": "Brazil",
        "rome": "Rome, Italy", "italy": "Italy", "france": "France", "spain": "Spain", "madrid": "Madrid, Spain",
        "barcelona": "Barcelona, Spain", "berlin": "Berlin, Germany", "amsterdam": "Amsterdam, Netherlands",
        "ireland": "Ireland", "dublin": "Dublin, Ireland", "scotland": "Scotland", "moscow": "Moscow, Russia",
        "istanbul": "Istanbul, Türkiye", "dubai": "Dubai, UAE", "cairo": "Cairo, Egypt", "africa": "Africa",
        "mumbai": "Mumbai, India", "bombay": "Mumbai, India", "delhi": "New Delhi, India", "goa": "Goa, India",
        "india": "India", "punjab": "Punjab, India", "seoul": "Seoul, South Korea", "korea": "South Korea",
        "japan": "Japan", "china": "China", "beijing": "Beijing, China", "shanghai": "Shanghai, China",
        "bangkok": "Bangkok, Thailand", "bali": "Bali, Indonesia", "sydney": "Sydney, Australia",
        "australia": "Australia", "hawaii": "Hawaii", "jamaica": "Jamaica", "london's": "London, England",
    ]

    /// Somewhere to share when the song names nowhere.
    static let landmarks = [
        "Christ the Redeemer, Rio de Janeiro", "Eiffel Tower, Paris", "Golden Gate Bridge, San Francisco",
        "Shibuya Crossing, Tokyo", "Santa Monica Pier, Los Angeles", "Marine Drive, Mumbai", "Brooklyn Bridge, New York",
        "Sydney Opera House, Sydney", "Big Ben, London", "Taj Mahal, Agra", "Times Square, New York", "Colosseum, Rome",
    ]

    static func place(in words: [String]) -> String? {
        let plain = words.map { TrackMatcher.normalize($0) }
        for (index, word) in plain.enumerated() {
            if index + 1 < plain.count, let pair = pairs["\(word) \(plain[index + 1])"] { return pair }
            if let single = singles[word] { return single }
        }
        return nil
    }
}
