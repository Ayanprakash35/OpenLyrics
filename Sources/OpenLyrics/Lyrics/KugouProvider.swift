import Foundation

/// Lyrics from Kugou Music. Its catalog includes a lot of Western music, often with word-timed
/// "KRC" lyrics, so it fills in where NetEase only times whole lines (or has nothing).
///
/// Two requests: a search for lyric candidates by artist, title and length
/// (`krcs.kugou.com/search`), ranked by `TrackMatcher`, then the chosen one's KRC
/// (`lyrics.kugou.com/download`), which comes base64-encoded, scrambled and compressed.
struct KugouProvider: LyricsProvider {
    let id = LyricsProviderID.kugou
    var searchURL = "https://krcs.kugou.com/search"
    var downloadURL = "https://lyrics.kugou.com/download"
    /// Candidates tried in turn until one has lyrics.
    var candidateLimit = 3

    struct SearchResponse: Decodable, Sendable {
        var candidates: [Candidate]?
    }

    struct Candidate: Decodable, Sendable {
        var id: String
        var accesskey: String
        var song: String?
        var singer: String?
        /// Milliseconds.
        var duration: Double?

        enum CodingKeys: String, CodingKey { case id, accesskey, song, singer, duration }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            // The id comes as a number or a string, depending on the day.
            if let number = try? container.decode(Int.self, forKey: .id) {
                id = String(number)
            } else {
                id = try container.decode(String.self, forKey: .id)
            }
            accesskey = try container.decode(String.self, forKey: .accesskey)
            song = try? container.decode(String.self, forKey: .song)
            singer = try? container.decode(String.self, forKey: .singer)
            duration = try? container.decode(Double.self, forKey: .duration)
        }
    }

    struct DownloadResponse: Decodable, Sendable {
        var content: String?
    }

    func lyrics(for query: TrackQuery) async throws(ProviderError) -> ProviderMatch? {
        guard let url = HTTP.url(searchURL, [
            ("ver", "1"), ("man", "yes"), ("client", "mobi"), ("hash", ""),
            ("keyword", "\(query.searchArtist) - \(query.searchTitle)"),
            ("duration", query.duration.map { String(Int($0 * 1000)) }),
        ]) else { return nil }
        let (data, status) = try await HTTP.get(url)
        guard status == 200 else { throw .badResponse }
        guard let search = try? JSONDecoder().decode(SearchResponse.self, from: data) else { throw .badResponse }
        let ranked = (search.candidates ?? []).compactMap { candidate -> (Candidate, Double)? in
            let match = TrackCandidate(
                title: candidate.song ?? "",
                artists: (candidate.singer ?? "").components(separatedBy: CharacterSet(charactersIn: "、,&/")).map { $0.trimmingCharacters(in: .whitespaces) },
                duration: candidate.duration.map { $0 / 1000 }
            )
            return TrackMatcher.score(match, for: query).map { (candidate, $0) }
        }
        .sorted { $0.1 > $1.1 }
        for (candidate, confidence) in ranked.prefix(candidateLimit) {
            guard let lyrics = try await lyrics(for: candidate, query: query) else { continue }
            return ProviderMatch(lyrics: lyrics, confidence: confidence)
        }
        return nil
    }

    private func lyrics(for candidate: Candidate, query: TrackQuery) async throws(ProviderError) -> Lyrics? {
        guard let url = HTTP.url(downloadURL, [
            ("ver", "1"), ("client", "pc"), ("id", candidate.id), ("accesskey", candidate.accesskey),
            ("fmt", "krc"), ("charset", "utf8"),
        ]) else { return nil }
        let (data, status) = try await HTTP.get(url)
        guard status == 200 else { throw .badResponse }
        guard let response = try? JSONDecoder().decode(DownloadResponse.self, from: data),
              let content = response.content, let text = KRCParser.decode(content) else { return nil }
        return KRCParser.parse(text, source: LyricsProviderID.kugou.displayName,
                               duration: query.duration ?? candidate.duration.map { $0 / 1000 },
                               title: query.searchTitle, artist: query.searchArtist)
    }
}

/// Kugou's word-timed "KRC" lyrics:
///
///     [lineStartMs,lineDurationMs]<wordOffsetMs,wordDurationMs,0>Word <…>next
///
/// Word offsets count from the line's start. A word's text runs to the next mark.
enum KRCParser {
    /// The key the KRC bytes are scrambled with, after a 4-byte "krc1" header.
    private static let key: [UInt8] = [64, 71, 97, 119, 94, 50, 116, 71, 81, 54, 49, 45, 206, 210, 110, 105]
    private static let wordMark = try! NSRegularExpression(pattern: #"<(-?\d+),(\d+),-?\d+>"#)

    /// The KRC text inside a download's base64 `content`.
    static func decode(_ base64: String) -> String? {
        guard let data = Data(base64Encoded: base64), data.count > 6 else { return nil }
        let unscrambled = Data(data.dropFirst(4).enumerated().map { $0.element ^ key[$0.offset % key.count] })
        // zlib: a 2-byte header, raw deflate, then a checksum the inflater ignores.
        guard unscrambled.count > 2,
              let inflated = try? (unscrambled.dropFirst(2) as NSData).decompressed(using: .zlib) else { return nil }
        return String(data: inflated as Data, encoding: .utf8)
    }

    static func parse(_ text: String, source: String, duration: TimeInterval?, title: String = "", artist: String = "") -> Lyrics? {
        var lines: [LyricLine] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("["), let close = line.firstIndex(of: "]") else { continue }
            let header = line[line.index(after: line.startIndex)..<close].split(separator: ",")
            guard header.count == 2, let startMs = Double(header[0]), let lengthMs = Double(header[1]) else { continue }
            let words = self.words(in: String(line[line.index(after: close)...]), lineStart: startMs)
            guard !words.isEmpty else { continue }
            let lineText = words.map(\.text).joined(separator: " ")
            if LyricsCleanup.isCredit(lineText) || isTitleCard(lineText, title: title, artist: artist, index: lines.count) { continue }
            lines.append(LyricLine(start: startMs / 1000, end: (startMs + lengthMs) / 1000, words: words, hasWordTiming: true))
        }
        return Lyrics.synced(lines: lines, source: source, duration: duration)
    }

    /// Kugou often opens with a "Artist - Title" card before the first sung line.
    private static func isTitleCard(_ text: String, title: String, artist: String, index: Int) -> Bool {
        guard index < 2, text.contains(" - ") || text.contains("-") else { return false }
        let plain = TrackMatcher.normalize(text)
        let name = TrackMatcher.normalize(title)
        return !name.isEmpty && plain.contains(name) && (artist.isEmpty || plain.contains(TrackMatcher.normalize(artist)))
    }

    static func words(in body: String, lineStart: Double) -> [LyricWord] {
        let nsBody = body as NSString
        let matches = wordMark.matches(in: body, range: NSRange(location: 0, length: nsBody.length))
        var words: [LyricWord] = []
        for (index, match) in matches.enumerated() {
            guard let offset = Double(nsBody.substring(with: match.range(at: 1))),
                  let length = Double(nsBody.substring(with: match.range(at: 2))) else { continue }
            let textStart = match.range.location + match.range.length
            let textEnd = index + 1 < matches.count ? matches[index + 1].range.location : nsBody.length
            let raw = nsBody.substring(with: NSRange(location: textStart, length: textEnd - textStart))
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if raw.first?.isWhitespace == true, !words.isEmpty { words[words.count - 1].spaceAfter = true }
            guard !trimmed.isEmpty else { continue }
            // Western KRC sometimes splits a word into syllables with no space between: join them.
            if let last = words.last, !last.spaceAfter, raw.first?.isWhitespace != true,
               !WordTiming.isSpaceless(trimmed.first!), !WordTiming.isSpaceless(last.text.last!) {
                words[words.count - 1].text += trimmed
                words[words.count - 1].end = (lineStart + offset + length) / 1000
                words[words.count - 1].spaceAfter = raw.last?.isWhitespace == true
                continue
            }
            words.append(LyricWord(text: trimmed, start: (lineStart + offset) / 1000, end: (lineStart + offset + length) / 1000,
                                   spaceAfter: raw.last?.isWhitespace == true))
        }
        if !words.isEmpty { words[words.count - 1].spaceAfter = false }
        return words
    }
}
