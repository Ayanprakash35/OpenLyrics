import AVFoundation
import Foundation
import os

/// Tuning for moving covers.
enum MotionCoverConfig {
    /// Seconds allowed for each page and playlist. Sane range: 5–20.
    static let timeout: TimeInterval = 12
    /// Most pixels across the film fetched: covers stand about as tall as the screen. Larger ones
    /// cost several times the download and power. Sane range: 768–2160.
    static let mostPixels = 1080
    /// Most bits a second picked for it. Sane range: 2–6 million.
    static let mostBandwidth = 4_000_000
    /// Largest film saved, and how much all the saved ones may take, in bytes.
    static let maximumBytes: Int64 = 40_000_000
    static let cacheBytes = 250_000_000
    /// Days before asking again about an album that had none. Sane range: 3–30.
    static let noneLifetimeDays = 14.0
}

/// Albums' moving covers: the short silent loops Apple Music shows in place of some covers.
///
/// They're on the album's public page at music.apple.com, the one anybody can open in a browser,
/// as an ordinary unprotected video stream. `film(for:)` reads the page, picks a stream about as
/// sharp as the screen needs, and saves it, so each album is fetched once. Apple offers no
/// official way to ask for them: if the page changes, nothing is found and the still cover stays.
///
/// What it sends, over https with no cookies: a request for the album's page, then for the video
/// on Apple's server. Nothing about you or the song beyond that album's address.
enum MotionCover {
    private static let logger = Logger(subsystem: "com.openlyrics.app", category: "MotionCover")

    static var directory: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appending(path: "com.openlyrics.app/covers", directoryHint: .isDirectory)
    }

    /// The moving cover for the album whose store page is `page`, as a file on disk; nil without one.
    static func film(for page: URL) async -> URL? {
        guard let id = albumID(of: page), let directory, let address = cleaned(page) else { return nil }
        let files = FileManager.default
        let file = directory.appending(path: "\(id).mp4"), none = directory.appending(path: "\(id).none")
        if files.fileExists(atPath: file.path) {
            // Recently used ones are kept longest.
            try? files.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
            return file
        }
        if let made = (try? files.attributesOfItem(atPath: none.path))?[.modificationDate] as? Date,
           Date().timeIntervalSince(made) < MotionCoverConfig.noneLifetimeDays * 86_400 { return nil }
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        do {
            try files.createDirectory(at: directory, withIntermediateDirectories: true)
            guard let html = try await text(at: address, session: session) else { return nil }
            guard let master = streamAddress(inPage: html) else {
                logger.info("No moving cover for album \(id, privacy: .public)")
                try? Data().write(to: none)
                return nil
            }
            guard let list = try await text(at: master, session: session), let stream = bestStream(in: list, at: master),
                  let parts = try await text(at: stream, session: session), let video = videoFile(in: parts, at: stream) else {
                logger.notice("The moving cover for album \(id, privacy: .public) isn't in a form that can be played")
                return nil
            }
            let (temporary, response) = try await session.download(for: request(video, timeout: 60))
            defer { try? files.removeItem(at: temporary) }
            let size = (try? files.attributesOfItem(atPath: temporary.path))?[.size] as? Int64 ?? 0
            guard (response as? HTTPURLResponse)?.statusCode == 200, size > 0, size <= MotionCoverConfig.maximumBytes else { return nil }
            try Task.checkCancellation()
            try? files.removeItem(at: file)
            try files.moveItem(at: temporary, to: file)
            guard try await AVURLAsset(url: file).load(.isPlayable) else {
                try? files.removeItem(at: file)
                return nil
            }
            logger.info("Saved a moving cover for album \(id, privacy: .public), \(size / 1000, privacy: .public) kB")
            trim(directory, keeping: file)
            return file
        } catch {
            if !(error is CancellationError), (error as? URLError)?.code != .cancelled {
                logger.notice("Moving cover failed: \(error.localizedDescription, privacy: .public)")
            }
            return nil
        }
    }

    static func clearCache() {
        if let directory { try? FileManager.default.removeItem(at: directory) }
    }

    /// Drops the longest-unused films past `cacheBytes`.
    private static func trim(_ directory: URL, keeping kept: URL) {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys)) else { return }
        let films = files.filter { $0.pathExtension == "mp4" }.compactMap { url -> (url: URL, size: Int, used: Date)? in
            guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
            return (url, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
        }.sorted { $0.used > $1.used }
        var total = 0
        for film in films {
            total += film.size
            if total > MotionCoverConfig.cacheBytes, film.url.lastPathComponent != kept.lastPathComponent {
                try? FileManager.default.removeItem(at: film.url)
            }
        }
    }

    private static func request(_ url: URL, timeout: TimeInterval = MotionCoverConfig.timeout) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.httpShouldHandleCookies = false
        return request
    }

    private static func text(at url: URL, session: URLSession) async throws -> String? {
        let (data, response) = try await session.data(for: request(url))
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 8_000_000 else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - Pieces (internal for tests)

    /// The album's number: the last part of its page's path that is one.
    static func albumID(of page: URL) -> String? {
        guard page.host() == "music.apple.com" else { return nil }
        return page.pathComponents.last { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
    }

    /// The page's address over https, without the song and tracking parameters.
    static func cleaned(_ page: URL) -> URL? {
        var parts = URLComponents(url: page, resolvingAgainstBaseURL: false)
        parts?.scheme = "https"
        parts?.query = nil
        parts?.fragment = nil
        return parts?.url
    }

    /// The square moving cover's stream, from the album page: the page has a tall one for phones too.
    static func streamAddress(inPage html: String) -> URL? {
        let patterns: [Regex<(Substring, Substring)>] = [
            /"motionDetailSquare":\{[\s\S]{0,2000}?"video":"(https:[^"]+?\.m3u8)"/,
            /editorial-video--cover"[^>]*?src="(https:[^"]+?\.m3u8)"/,
        ]
        for pattern in patterns {
            if let match = html.firstMatch(of: pattern),
               let url = URL(string: match.1.replacingOccurrences(of: "\\/", with: "/")), isApples(url) { return url }
        }
        return nil
    }

    /// The sharpest stream within `mostPixels` and `mostBandwidth`, HEVC over H.264 at the same size.
    static func bestStream(in list: String, at address: URL) -> URL? {
        var best: (url: URL, rank: (Int, Int, Int))?
        let lines = list.split(whereSeparator: \.isNewline).map(String.init)
        for (line, next) in zip(lines, lines.dropFirst()) where line.hasPrefix("#EXT-X-STREAM-INF:") && !next.hasPrefix("#") {
            guard let size = line.firstMatch(of: /RESOLUTION=(\d+)x(\d+)/), let height = Int(size.2), height <= MotionCoverConfig.mostPixels,
                  let rate = line.firstMatch(of: /[:,]BANDWIDTH=(\d+)/).flatMap({ Int($0.1) }), rate <= MotionCoverConfig.mostBandwidth,
                  !line.contains("VIDEO-RANGE=PQ"), !line.contains("VIDEO-RANGE=HLG"),
                  let url = URL(string: next, relativeTo: address)?.absoluteURL, isApples(url) else { continue }
            let rank = (height, line.contains("hvc1") ? 1 : 0, rate)
            if best == nil || rank > best!.rank { best = (url, rank) }
        }
        return best?.url
    }

    /// The one file a stream is cut from. Nil if it's protected, or in many files.
    static func videoFile(in playlist: String, at address: URL) -> URL? {
        guard !playlist.contains("#EXT-X-KEY"), !playlist.contains("#EXT-X-SESSION-KEY"),
              let name = playlist.firstMatch(of: /#EXT-X-MAP:[^\n]*?URI="([^"]+)"/)?.1 else { return nil }
        let parts = Set(playlist.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("#") && !$0.isEmpty })
        guard parts == [name], let url = URL(string: String(name), relativeTo: address)?.absoluteURL, isApples(url) else { return nil }
        return url
    }

    private static func isApples(_ url: URL) -> Bool {
        url.scheme == "https" && (url.host()?.hasSuffix(".apple.com") ?? false)
    }
}
