import MapKit
import SwiftUI
import os

/// Real map pictures for the phone-screen styles, from MapKit: one per place for Maps cards, and
/// one of San Francisco for the walk in Native Design Map. Loaded once each and kept in memory.
@MainActor
final class MapSnapshots: ObservableObject {
    static let shared = MapSnapshots()

    /// San Francisco, and where each stop of the walk is on it, in the picture's pixels.
    struct City {
        var image: CGImage
        var stops: [CGPoint]
    }

    /// The walk, in order: famous corners of San Francisco.
    static let walk: [(name: String, latitude: Double, longitude: Double)] = [
        ("Golden Gate Bridge, San Francisco", 37.8199, -122.4783),
        ("Palace of Fine Arts, San Francisco", 37.8029, -122.4484),
        ("Lombard Street, San Francisco", 37.8021, -122.4187),
        ("Fisherman's Wharf, San Francisco", 37.8080, -122.4177),
        ("Pier 39, San Francisco", 37.8087, -122.4098),
        ("Coit Tower, San Francisco", 37.8024, -122.4058),
        ("Ferry Building, San Francisco", 37.7955, -122.3937),
        ("Chinatown, San Francisco", 37.7941, -122.4078),
        ("Union Square, San Francisco", 37.7880, -122.4075),
        ("Oracle Park, San Francisco", 37.7786, -122.3893),
        ("Mission Dolores, San Francisco", 37.7642, -122.4271),
        ("Dolores Park, San Francisco", 37.7596, -122.4269),
        ("Twin Peaks, San Francisco", 37.7544, -122.4477),
        ("Haight-Ashbury, San Francisco", 37.7692, -122.4481),
        ("Alamo Square, San Francisco", 37.7764, -122.4346),
        ("Golden Gate Park, San Francisco", 37.7694, -122.4862),
        ("Ocean Beach, San Francisco", 37.7594, -122.5107),
    ]

    @Published private(set) var cards: [String: CGImage] = [:]
    @Published private(set) var city: City?

    private let logger = Logger(subsystem: "com.openlyrics.app", category: "Maps")
    private var pending: Set<String> = []
    private var cityPending = false

    /// The map for a Maps card; nil until it has loaded (it starts loading on the first ask).
    func card(for place: String) -> CGImage? {
        if let image = cards[place] { return image }
        if pending.insert(place).inserted { Task { await loadCard(place) } }
        return nil
    }

    func loadCity() {
        guard city == nil, !cityPending else { return }
        cityPending = true
        Task { await loadCityMap() }
    }

    private func loadCard(_ place: String) async {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = place
        let item: MKMapItem
        do {
            guard let found = try await MKLocalSearch(request: request).start().mapItems.first else { return }
            item = found
        } catch {
            logger.error("No map for \(place, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return
        }
        let center = item.placemark.coordinate
        let options = Self.options(region: MKCoordinateRegion(center: center, latitudinalMeters: 1300, longitudinalMeters: 2600),
                                   size: CGSize(width: 520, height: 260))
        guard let snapshot = try? await MKMapSnapshotter(options: options).start(), let image = Self.cgImage(snapshot) else { return }
        cards[place] = image
    }

    private func loadCityMap() async {
        let region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 37.79, longitude: -122.448),
                                        span: MKCoordinateSpan(latitudeDelta: 0.13, longitudeDelta: 0.19))
        let options = Self.options(region: region, size: CGSize(width: 2000, height: 1700))
        let snapshot: MKMapSnapshotter.Snapshot
        do {
            snapshot = try await MKMapSnapshotter(options: options).start()
        } catch {
            logger.error("No city map: \(error.localizedDescription, privacy: .public)")
            print("city map error: \(error)")
            cityPending = false
            return
        }
        guard let image = Self.cgImage(snapshot) else { cityPending = false; return }
        let scale = Double(image.width) / options.size.width
        let stops = Self.walk.map { stop in
            let point = snapshot.point(for: CLLocationCoordinate2D(latitude: stop.latitude, longitude: stop.longitude))
            #if canImport(AppKit)
            // AppKit measures from the bottom; the picture is drawn from the top.
            return CGPoint(x: point.x * scale, y: (options.size.height - point.y) * scale)
            #else
            return CGPoint(x: point.x * scale, y: point.y * scale)
            #endif
        }
        city = City(image: image, stops: stops)
    }

    private static func options(region: MKCoordinateRegion, size: CGSize) -> MKMapSnapshotter.Options {
        let options = MKMapSnapshotter.Options()
        options.region = region
        options.size = size
        options.showsBuildings = true
        #if canImport(AppKit)
        options.appearance = NSAppearance(named: .darkAqua)
        #else
        options.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
        #endif
        return options
    }

    private static func cgImage(_ snapshot: MKMapSnapshotter.Snapshot) -> CGImage? {
        #if canImport(AppKit)
        snapshot.image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #else
        snapshot.image.cgImage
        #endif
    }
}
