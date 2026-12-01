import SwiftUI
import MapKit

/// In-app directions from the driver's current location to one stop: route on the
/// map, live position, time/distance/arrival, and a list of turns with the next one
/// highlighted. Re-plans the route if the driver goes well off it.
///
/// This is not full navigation (no voice, no lane guidance) — the "Open in Apple
/// Maps" button is there for that.
struct DirectionsView: View {
    let order: Order
    let mode: TravelMode

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var location = LocationProvider()
    @State private var route: MKRoute?
    @State private var routeError: String?
    @State private var calculating = false
    @State private var lastRouted: Date?
    @State private var position: MapCameraPosition = RouteStart.usePresetAddress
        ? .automatic : .userLocation(fallback: .automatic)
    /// The preset start point, when RouteStart.usePresetAddress is on.
    @State private var presetStart: CLLocation?

    /// How far off the route (meters) before we plan a new one.
    private let offRouteDistance: CLLocationDistance = 75

    private var usingPreset: Bool { RouteStart.usePresetAddress }

    /// Where directions start from: the preset address for now, or live GPS.
    private var origin: CLLocation? {
        usingPreset ? presetStart : location.location
    }

    private var title: String {
        order.customerName.isEmpty ? "Directions" : order.customerName
    }

    var body: some View {
        NavigationStack {
            Group {
                if !usingPreset && location.isDenied {
                    locationOffView
                } else {
                    directions
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if let here = origin { Task { await calculate(from: here, force: true) } }
                    } label: {
                        Label("Recalculate", systemImage: "arrow.clockwise")
                    }
                    .disabled(origin == nil || calculating)
                }
            }
        }
        .onAppear { if !usingPreset { location.start() } }
        .onDisappear { location.stop() }
        .task {
            guard usingPreset, let start = await RouteStart.presetCoordinate() else { return }
            let here = CLLocation(latitude: start.latitude, longitude: start.longitude)
            presetStart = here
            await calculate(from: here)
        }
        .onChange(of: location.location) { _, here in
            guard !usingPreset, let here, !calculating else { return }
            if route == nil && routeError == nil {
                Task { await calculate(from: here) }          // first fix
            } else if let route, isOffRoute(here, route: route) {
                Task { await calculate(from: here) }          // re-plan
            }
        }
    }

    // MARK: - Views

    private var directions: some View {
        VStack(spacing: 0) {
            Map(position: $position) {
                if usingPreset {
                    if let presetStart {
                        Annotation("Start", coordinate: presetStart.coordinate) { StartBadge() }
                    }
                } else {
                    UserAnnotation()
                }
                if let route {
                    MapPolyline(route)
                        .stroke(mode.routeColor,
                                style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round,
                                                   dash: mode == .walking ? [2, 9] : []))
                }
                if let destination = order.coordinate {
                    Marker(title, systemImage: "shippingbox.fill", coordinate: destination)
                        .tint(.red)
                }
            }
            .mapControls {
                MapUserLocationButton()
                MapCompass()
            }

            summary
                .padding()
                .frame(maxWidth: .infinity)
                .background(.regularMaterial)

            stepsList
                .frame(maxHeight: 300)
        }
    }

    @ViewBuilder
    private var summary: some View {
        if let route {
            HStack {
                Image(systemName: mode.systemImage)
                    .font(.title2)
                    .foregroundStyle(mode.routeColor)
                VStack(alignment: .leading) {
                    Text("\(Self.durationText(route.expectedTravelTime)) · \(Self.distanceText(route.distance))")
                        .font(.headline)
                    Text(order.address)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("Arrive")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(Date.now.addingTimeInterval(route.expectedTravelTime),
                         format: .dateTime.hour().minute())
                        .font(.headline)
                }
            }
        } else if let routeError {
            Label(routeError, systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
        } else if origin == nil {
            ProgressView(usingPreset ? "Finding the start point…" : "Finding your location…")
        } else {
            ProgressView("Planning route \(mode.byPhrase)…")
        }
    }

    private var stepsList: some View {
        let next = nextStepIndex
        return ScrollViewReader { proxy in
            List {
                if let route {
                    ForEach(Array(route.steps.enumerated()), id: \.offset) { index, step in
                        if !step.instructions.isEmpty {
                            HStack(spacing: 12) {
                                Image(systemName: Self.icon(for: step.instructions))
                                    .font(.title3)
                                    .frame(width: 28)
                                    .foregroundStyle(index == next ? mode.routeColor : .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    if index == next {
                                        Text("NEXT")
                                            .font(.caption2.bold())
                                            .foregroundStyle(mode.routeColor)
                                    }
                                    Text(step.instructions)
                                        .font(index == next ? .headline : .body)
                                    if step.distance > 0 {
                                        Text(Self.distanceText(step.distance))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .id(index)
                        }
                    }
                }
                Section {
                    Button {
                        openInAppleMaps()
                    } label: {
                        Label("Open in Apple Maps for voice guidance", systemImage: "map")
                    }
                }
            }
            .listStyle(.plain)
            .onChange(of: next) { _, newValue in
                if let newValue { withAnimation { proxy.scrollTo(newValue, anchor: .top) } }
            }
        }
    }

    private var locationOffView: some View {
        ContentUnavailableView {
            Label("Location is off", systemImage: "location.slash")
        } description: {
            Text("Allow location for this app in Settings to get directions from where you are. You can still use Apple Maps.")
        } actions: {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(.borderedProminent)
            Button("Open in Apple Maps", action: openInAppleMaps)
        }
    }

    // MARK: - Routing

    /// `force` skips the 15 s wait (used by the ↻ button).
    private func calculate(from here: CLLocation, force: Bool = false) async {
        guard let destination = order.coordinate, !calculating else { return }
        // Automatic re-plans wait at least 15 s (Apple limits how often apps can ask).
        if !force, let lastRouted, route != nil, Date.now.timeIntervalSince(lastRouted) < 15 { return }

        calculating = true
        defer { calculating = false }

        let request = MKDirections.Request()
        request.source = MKMapItem.at(here.coordinate)
        request.destination = MKMapItem.at(destination)
        request.transportType = mode.transportType

        do {
            let isFirstRoute = route == nil
            let found = try await MKDirections(request: request).calculate().routes.first
            route = found
            routeError = found == nil ? "No route found \(mode.byPhrase)." : nil
            lastRouted = .now
            if isFirstRoute && found != nil {
                withAnimation { position = .automatic }   // show the whole trip first
            }
        } catch {
            if route == nil {
                routeError = "Couldn't get directions \(mode.byPhrase). Check your connection and tap ↻."
            }
        }
    }

    private func isOffRoute(_ here: CLLocation, route: MKRoute) -> Bool {
        Self.distance(from: MKMapPoint(here.coordinate), to: route.polyline) > offRouteDistance
    }

    /// The step whose maneuver comes next: the one after the stretch of road the
    /// driver is currently on.
    private var nextStepIndex: Int? {
        guard let route, let here = origin else { return nil }
        let point = MKMapPoint(here.coordinate)
        let steps = route.steps
        guard !steps.isEmpty else { return nil }
        let current = steps.indices.min {
            Self.distance(from: point, to: steps[$0].polyline) < Self.distance(from: point, to: steps[$1].polyline)
        } ?? 0
        return steps.indices.first { $0 > current && !steps[$0].instructions.isEmpty }
            ?? steps.indices.last
    }

    private func openInAppleMaps() {
        guard let destination = order.coordinate else { return }
        let item = MKMapItem.at(destination)
        item.name = title
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: mode.mapsLaunchMode])
    }

    // MARK: - Helpers

    /// Shortest distance in meters from a point to any part of a line on the map.
    static func distance(from point: MKMapPoint, to polyline: MKPolyline) -> CLLocationDistance {
        let points = polyline.points()
        let count = polyline.pointCount
        guard count > 0 else { return .infinity }
        guard count > 1 else { return point.distance(to: points[0]) }

        var best = CLLocationDistance.infinity
        for i in 0..<(count - 1) {
            let a = points[i], b = points[i + 1]
            let dx = b.x - a.x, dy = b.y - a.y
            let lengthSquared = dx * dx + dy * dy
            let t = lengthSquared > 0
                ? min(1, max(0, ((point.x - a.x) * dx + (point.y - a.y) * dy) / lengthSquared))
                : 0
            best = min(best, point.distance(to: MKMapPoint(x: a.x + t * dx, y: a.y + t * dy)))
        }
        return best
    }

    static func icon(for instructions: String) -> String {
        let text = instructions.lowercased()
        if text.contains("destination") || text.contains("arrive") { return "mappin.circle.fill" }
        if text.contains("u-turn") { return "arrow.uturn.down" }
        if text.contains("slight left") || text.contains("keep left") { return "arrow.up.left" }
        if text.contains("slight right") || text.contains("keep right") { return "arrow.up.right" }
        if text.contains("left") { return "arrow.turn.up.left" }
        if text.contains("right") { return "arrow.turn.up.right" }
        return "arrow.up"
    }

    static func durationText(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int((seconds / 60).rounded()))
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) hr \(minutes % 60) min"
    }

    static func distanceText(_ meters: CLLocationDistance) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }
}

extension MKMapItem {
    /// A map item at a coordinate, using the newer API on iOS 26+.
    static func at(_ coordinate: CLLocationCoordinate2D) -> MKMapItem {
        if #available(iOS 26, *) {
            return MKMapItem(location: CLLocation(latitude: coordinate.latitude,
                                                  longitude: coordinate.longitude),
                             address: nil)
        } else {
            return MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        }
    }
}
