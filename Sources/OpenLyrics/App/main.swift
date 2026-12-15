import AppKit

// `--lookup` prints what the lyrics sources find for a track and exits (see Diagnostics).
Diagnostics.runLookupIfRequested()
Diagnostics.runColorsIfRequested()
Diagnostics.runFeaturesIfRequested()
Diagnostics.runSnapshotIfRequested()
Diagnostics.runFramesIfRequested()
Diagnostics.runLiveBenchmarkIfRequested()
Diagnostics.runWindowShotIfRequested()
Diagnostics.runPosterShotIfRequested()
Diagnostics.runSongChangeIfRequested()
Diagnostics.runPowerIfRequested()
Diagnostics.runBenchmarkIfRequested()

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
