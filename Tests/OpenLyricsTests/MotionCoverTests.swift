import AVFoundation
import AppKit
import Foundation
import Testing
@testable import OpenLyrics

@Suite("Moving covers")
struct MotionCoverTests {
    private let base = URL(string: "https://mvod.itunes.apple.com/a/b/P1_default.m3u8")!

    @Test func readsTheAlbumFromItsPage() throws {
        let page = try #require(URL(string: "https://music.apple.com/in/album/some-song/1122782080?i=1122782283&uo=4"))
        #expect(MotionCover.albumID(of: page) == "1122782080")
        #expect(MotionCover.cleaned(page)?.absoluteString == "https://music.apple.com/in/album/some-song/1122782080")
        #expect(MotionCover.albumID(of: try #require(URL(string: "https://example.com/album/1122782080"))) == nil)
    }

    @Test func takesTheSquareFilmNotTheTallOne() {
        let square = "https://mvod.itunes.apple.com/x/square.m3u8"
        let data = """
        "tallVideoArtwork":{"dictionary":{"motionDetailTall":{"previewFrame":{},"video":"https://mvod.itunes.apple.com/x/tall.m3u8"}}},
        "videoArtwork":{"dictionary":{"motionDetailSquare":{"previewFrame":{"height":3840},"video":"\(square)"}}}
        """
        #expect(MotionCover.streamAddress(inPage: data)?.absoluteString == square)
        let tag = "<amp-ambient-video class=\"editorial-video x editorial-video--cover\" src=\"\(square)\" playing=\"false\">"
        #expect(MotionCover.streamAddress(inPage: tag)?.absoluteString == square)
        #expect(MotionCover.streamAddress(inPage: "\"videoArtwork\":null") == nil)
        // Only ever from Apple.
        #expect(MotionCover.streamAddress(inPage: data.replacingOccurrences(of: "mvod.itunes.apple.com", with: "apple.com.example.net")) == nil)
    }

    @Test func picksTheSharpestStreamWithinReason() {
        func entry(_ edge: Int, _ rate: Int, _ codec: String, _ name: String, range: String = "SDR") -> String {
            "#EXT-X-STREAM-INF:AVERAGE-BANDWIDTH=1,_AVG-BANDWIDTH=1,BANDWIDTH=\(rate),VIDEO-RANGE=\(range),CODECS=\"\(codec)\",RESOLUTION=\(edge)x\(edge)\n\(name)\n"
        }
        let list = "#EXTM3U\n\n" + entry(768, 1_300_000, "hvc1.2", "small.m3u8") + entry(1080, 3_600_000, "avc1.64", "old.m3u8")
            + entry(1080, 2_600_000, "hvc1.2", "good.m3u8") + entry(1080, 2_700_000, "hvc1.2", "hdr.m3u8", range: "PQ")
            + entry(2160, 3_000_000, "hvc1.2", "huge.m3u8")
        #expect(MotionCover.bestStream(in: list, at: base)?.absoluteString == "https://mvod.itunes.apple.com/a/b/good.m3u8")
        #expect(MotionCover.bestStream(in: "#EXTM3U", at: base) == nil)
    }

    @Test func leavesProtectedFilmsAlone() {
        let list = "#EXTM3U\n#EXT-X-MAP:URI=\"film-.mp4\",BYTERANGE=\"897@0\"\n#EXTINF:3.48,\n#EXT-X-BYTERANGE:10@897\nfilm-.mp4\n#EXT-X-ENDLIST\n"
        #expect(MotionCover.videoFile(in: list, at: base)?.absoluteString == "https://mvod.itunes.apple.com/a/b/film-.mp4")
        #expect(MotionCover.videoFile(in: "#EXT-X-KEY:METHOD=SAMPLE-AES\n" + list, at: base) == nil)
        #expect(MotionCover.videoFile(in: list + "other.mp4\n", at: base) == nil)
    }

    /// Half a second of film, two colors.
    private func makeFilm() async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "film-\(UUID().uuidString).mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 64])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<12 {
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 64, 64, kCVPixelFormatType_32BGRA, nil, &buffer)
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            adaptor.append(try #require(buffer), withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 24))
        }
        input.markAsFinished()
        await writer.finishWriting()
        return url
    }

    @MainActor @Test func theFilmLoopsWhileThePosterRunsAndPausesWithIt() async throws {
        let file = try await makeFilm()
        defer { try? FileManager.default.removeItem(at: file) }
        let view = CoverFilmView(file: file) {}
        view.show(time: 1, sideFade: 0.16)
        view.show(time: 1, sideFade: 0.16)
        #expect(!view.isPlaying)
        // Three times its length.
        for step in 1...30 {
            view.show(time: 1 + Double(step) * 0.05, sideFade: 0.16)
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(view.isPlaying)
        #expect(view.loops >= 1)
        try await Task.sleep(for: .seconds(CoverFilmConfig.idle + 0.5))
        #expect(!view.isPlaying)
        view.show(time: 9, sideFade: 0.16)
        #expect(view.isPlaying)
        view.stop()
        #expect(!view.isPlaying)
    }
}
