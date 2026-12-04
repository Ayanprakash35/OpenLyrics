import Foundation
import Testing
@testable import OpenLyrics

// Lyric text here is invented for the tests.

@Suite("iMessage style")
struct ChatTests {
    private let chat = ChatScript(lyrics: DemoContent.chatLyrics)

    private func message(containing text: String) -> ChatMessage? {
        chat.messages.first { $0.text.contains(text) }
    }

    @Test func repeatedLinesAreYoursTheRestTheirs() {
        #expect(message(containing: "Always on my mind")?.side == .sent)
        #expect(message(containing: "city lights")?.side == .received)
    }

    @Test func theirMessagesAreTypedFirstAndYoursSentWhenSung() throws {
        let theirs = try #require(message(containing: "city lights"))
        let typing = try #require(theirs.typingFrom)
        #expect(typing < theirs.line.start && theirs.line.start - typing <= ChatConfig.typingLead)
        #expect(theirs.appears == theirs.line.start)
        let yours = try #require(message(containing: "Always on my mind"))
        #expect(yours.typingFrom == nil)
        #expect(yours.appears == yours.line.end)
    }

    @Test func placesBecomeMapsCards() {
        #expect(message(containing: "Paris")?.place == "Paris, France")
        #expect(Places.place(in: ["back", "to", "New", "York"]) == "New York, NY")
        #expect(Places.place(in: ["nowhere", "special"]) == nil)
    }

    @Test func aSongNamingNowhereStillSharesALocation() {
        let script = ChatScript(lyrics: DemoContent.lyrics)
        #expect(script.messages.filter { $0.place != nil }.count == 1)
    }

    @Test func aRepeatFarEnoughBackIsAReply() throws {
        let repeats = chat.messages.filter { $0.text.contains("Always on my mind") }
        #expect(repeats.count == 2)
        #expect(repeats[1].replyTo == repeats[0].id)
        #expect(repeats[0].replyTo == nil)
    }

    @Test func wordsChooseTapbacksAndEffects() {
        #expect(message(containing: "up tonight")?.tapback == .question)
        #expect(message(containing: "birthday")?.tapback == .heart)
        #expect(message(containing: "Whisper")?.effect == .gentle)
        #expect(message(containing: "secret")?.effect == .invisibleInk)
        #expect(ChatScript.effect(for: "STOP CALLING ME") == .loud)
        #expect(ChatScript.tapback(for: "haha you're so funny") == .haha)
    }

    @Test func birthdaysBringBalloons() {
        let scenes = SceneDirector.script(for: DemoContent.chatLyrics, track: .init(title: "", artist: ""))
        #expect(scenes.events.contains { $0.kind == .balloons })
    }
}
