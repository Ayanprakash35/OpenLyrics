import Foundation
import Testing
@testable import OpenLyrics

@MainActor
@Suite("Saved mixes and style sizes")
struct SavedMixTests {
    private func freshDefaults() -> UserDefaults {
        let name = "openlyrics-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func theOldSingleMixBecomesTheFirstSavedOne() {
        let defaults = freshDefaults()
        defaults.set(["globe", "wave"], forKey: "mixStyles")
        defaults.set("verse", forKey: "mixEvery")
        defaults.set(true, forKey: "mixShuffle")
        let settings = Settings(defaults: defaults)
        #expect(settings.mixes.count == 1)
        #expect(settings.mixStyles == [.globe, .wave])
        #expect(settings.mixEvery == .verse && settings.mixShuffle)
    }

    @Test func mixesAreKeptApartAndRemembered() {
        let defaults = freshDefaults()
        let settings = Settings(defaults: defaults)
        let first = settings.activeMixID
        settings.mixStyles = [.stack, .marker]
        let second = settings.addMix()
        #expect(settings.activeMixID == second.id)
        #expect(settings.mixStyles.isEmpty)
        settings.mixStyles = [.billboard, .ticker]
        settings.mixEvery = .line
        settings.activeMix.name = "Loud"

        let reloaded = Settings(defaults: defaults)
        #expect(reloaded.mixes.map(\.name) == ["Mix 1", "Loud"])
        #expect(reloaded.activeMixID == second.id)
        #expect(reloaded.mixStyles == [.billboard, .ticker] && reloaded.mixEvery == .line)
        reloaded.activeMixID = first
        #expect(reloaded.mixStyles == [.stack, .marker])
    }

    @Test func removingTheChosenMixFallsBackAndNeverLeavesNone() {
        let settings = Settings(defaults: freshDefaults())
        let only = settings.activeMixID
        let added = settings.addMix()
        settings.removeMix(added.id)
        #expect(settings.activeMixID == only)
        settings.removeMix(only)
        #expect(settings.mixes.count == 1)
        #expect(settings.mixes[0].id == settings.activeMixID)
    }

    @Test func eachStyleKeepsItsOwnSize() {
        let defaults = freshDefaults()
        let settings = Settings(defaults: defaults)
        #expect(settings.scale(for: .marker) == 1)
        settings.setScale(1.4, for: .marker)
        settings.setScale(0.7, for: .stack)
        let reloaded = Settings(defaults: defaults)
        #expect(reloaded.scale(for: .marker) == 1.4)
        #expect(reloaded.scale(for: .stack) == 0.7)
        #expect(reloaded.scale(for: .lens) == 1)
        reloaded.setScale(1, for: .marker)
        #expect(reloaded.styleScales[Settings.Style.marker.rawValue] == nil)
    }
}

@MainActor
@Suite("Posters fill the screen")
struct PosterFillTests {
    @Test func oldPosterSizesAreClearedOnceButOthersKept() {
        let name = "openlyrics-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        defaults.set(["ticker": 1.36, "billboard": 1.3, "stack": 0.8], forKey: "styleScales")
        let settings = Settings(defaults: defaults)
        #expect(settings.scale(for: .ticker) == 1)
        #expect(settings.scale(for: .billboard) == 1)
        #expect(settings.scale(for: .stack) == 0.8)
        // A size picked afterwards stays.
        settings.setScale(1.2, for: .ticker)
        #expect(Settings(defaults: defaults).scale(for: .ticker) == 1.2)
    }
}
