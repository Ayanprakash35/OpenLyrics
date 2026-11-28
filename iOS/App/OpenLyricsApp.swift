import SwiftUI

@main
struct OpenLyricsApp: App {
    @StateObject private var settings: PadSettings
    @StateObject private var model: PadModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let settings = PadSettings()
        _settings = StateObject(wrappedValue: settings)
        _model = StateObject(wrappedValue: PadModel(settings: settings))
    }

    var body: some Scene {
        WindowGroup {
            LyricsScreen(model: model, settings: settings)
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .task { await model.start() }
                .onChange(of: scenePhase) {
                    if scenePhase == .active { model.becameActive() }
                }
        }
    }
}
