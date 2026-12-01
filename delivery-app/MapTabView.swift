import SwiftUI
import SwiftData
import MapKit

extension Order {
    /// Pending orders in the driver's saved route order. Stops that haven't been
    /// placed yet go at the end, oldest first.
    static func route(from orders: [Order]) -> [Order] {
        orders
            .filter { $0.status == .pending }
            .sorted {
                switch ($0.routeIndex, $1.routeIndex) {
                case let (a?, b?) where a != b: return a < b
                case (_?, nil): return true
                case (nil, _?): return false
                default: return $0.createdAt < $1.createdAt
                }
            }
    }
}

/// Turns an address into map coordinates using Apple's geocoder.
enum AddressGeocoder {
    static func coordinate(for address: String) async -> CLLocationCoordinate2D? {
        if #available(iOS 26, *) {
            guard let request = MKGeocodingRequest(addressString: address) else { return nil }
            return try? await request.mapItems.first?.location.coordinate
        } else {
            return try? await CLGeocoder().geocodeAddressString(address).first?.location?.coordinate
        }
    }
}

struct MapTabView: View {
    @Query private var orders: [Order]
    @Environment(\.openURL) private var openURL

    @State private var position: MapCameraPosition = .automatic
    @State private var showingRoute = false
    @State private var geocoding = false

    /// Remembered between launches.
    @AppStorage("travelMode") private var travelMode: TravelMode = .driving
    /// Where the route starts (see RouteStart).
    @State private var start: CLLocationCoordinate2D?
    /// One route per leg: start → 1, 1 → 2, 2 → 3, and so on.
    @State private var legs: [MKRoute] = []
    @State private var missingLegs = 0
    @State private var routing = false
    /// Set to open the in-app directions screen for that stop.
    @State private var directionsOrder: Order?

    private var stops: [Order] { Order.route(from: orders) }

    /// A pin on the map: its stop number in the route plus where it goes.
    private struct Pin: Identifiable {
        let id: PersistentIdentifier
        let number: Int
        let name: String
        let coordinate: CLLocationCoordinate2D
    }

    private var pins: [Pin] {
        stops.enumerated().compactMap { index, order in
            order.coordinate.map {
                Pin(id: order.persistentModelID, number: index + 1,
                    name: order.customerName, coordinate: $0)
            }
        }
    }

    /// Stops whose address was looked up but couldn't be found.
    private var unlocatedCount: Int {
        stops.filter { $0.coordinate == nil && $0.geocodedAddress == $0.address }.count
    }

    /// Changes whenever a pending order is added, removed, or has its address edited.
    private var geocodeKey: [String] {
        stops.map { "\($0.persistentModelID.hashValue)|\($0.address)" }
    }

    /// Changes when the travel mode or any located stop changes, so legs are recalculated.
    private var routeKey: [String] {
        [travelMode.rawValue, start.map { "\($0.latitude),\($0.longitude)" } ?? "no start"]
            + pins.map { "\($0.coordinate.latitude),\($0.coordinate.longitude)" }
    }

    var body: some View {
        NavigationStack {
            Map(position: $position) {
                ForEach(Array(legs.enumerated()), id: \.offset) { _, leg in
                    MapPolyline(leg)
                        .stroke(travelMode.routeColor.opacity(0.8),
                                style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round,
                                                   dash: travelMode == .walking ? [2, 8] : []))
                }
                if let start {
                    Annotation("Start", coordinate: start) {
                        StartBadge()
                    }
                }
                ForEach(pins) { pin in
                    Annotation(pin.name, coordinate: pin.coordinate) {
                        StopNumberBadge(number: pin.number)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { bottomPanel }
            .navigationTitle("Map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showingRoute = true } label: {
                        Label("Route order", systemImage: "list.number")
                    }
                }
            }
            .sheet(isPresented: $showingRoute) {
                RouteOrderView()
            }
            .fullScreenCover(item: $directionsOrder) { order in
                DirectionsView(order: order, mode: travelMode)
            }
            .task(id: geocodeKey) {
                if start == nil { start = await RouteStart.presetCoordinate() }
                await geocodeMissing()
                if let start { RouteOptimizer.placeNewStops(stops, from: start) }
                withAnimation { position = .automatic }
            }
            .task(id: routeKey) {
                await calculateLegs()
            }
        }
    }

    private var bottomPanel: some View {
        VStack(spacing: 8) {
            Picker("Travel mode", selection: $travelMode) {
                ForEach(TravelMode.allCases) { mode in
                    Label(mode.label, systemImage: mode.systemImage).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            routeSummary

            if let next = stops.first {
                let name = next.customerName.isEmpty ? next.address : next.customerName
                if next.coordinate != nil {
                    Button { directionsOrder = next } label: {
                        Label("Directions to stop 1: \(name)", systemImage: travelMode.systemImage)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                Button { openInMaps(next) } label: {
                    Label(next.coordinate != nil ? "Open in Apple Maps" : "Open stop 1 in Apple Maps: \(name)",
                          systemImage: "map")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            } else {
                Text("No pending orders")
                    .foregroundStyle(.secondary)
            }
            if geocoding {
                ProgressView("Finding addresses…")
                    .font(.footnote)
            }
            if unlocatedCount > 0 {
                Text(unlocatedCount == 1
                     ? "1 stop couldn't be found on the map. Check its address."
                     : "\(unlocatedCount) stops couldn't be found on the map. Check their addresses.")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
        .background(.regularMaterial)
    }

    /// Looks up coordinates for any pending order whose address hasn't been geocoded yet.
    /// One at a time, to stay within Apple's geocoding rate limits.
    private func geocodeMissing() async {
        let needed = stops.filter { !$0.address.isEmpty && $0.geocodedAddress != $0.address }
        guard !needed.isEmpty else { return }
        geocoding = true
        defer { geocoding = false }

        for order in needed {
            let address = order.address
            let found = await AddressGeocoder.coordinate(for: address)
            if Task.isCancelled { return }
            guard order.address == address else { continue }   // edited while we waited
            order.latitude = found?.latitude
            order.longitude = found?.longitude
            order.geocodedAddress = address
        }
    }

    /// "Stops 1 → 4: about 38 min · 6.2 mi by bike", or progress / problems.
    @ViewBuilder
    private var routeSummary: some View {
        if routing {
            ProgressView("Planning route \(travelMode.byPhrase)…")
                .font(.footnote)
        } else if !legs.isEmpty {
            let seconds = legs.reduce(0) { $0 + $1.expectedTravelTime }
            let meters = legs.reduce(0) { $0 + $1.distance }
            let distance = Measurement(value: meters, unit: UnitLength.meters)
                .formatted(.measurement(width: .abbreviated, usage: .road))
            VStack(spacing: 2) {
                Text("\(start == nil ? "Stops 1" : "Start") → \(pins.last?.number ?? 1): about \(Self.durationText(seconds)) · \(distance) \(travelMode.byPhrase)")
                    .font(.footnote.weight(.semibold))
                if missingLegs > 0 {
                    Text("\(missingLegs) leg\(missingLegs == 1 ? "" : "s") couldn't be routed \(travelMode.byPhrase).")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
            .multilineTextAlignment(.center)
        }
    }

    private static func durationText(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int((seconds / 60).rounded()))
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) hr \(minutes % 60) min"
    }

    /// Asks Apple for a route between each pair of consecutive stops, using the
    /// chosen travel mode (bike routes prefer bike lanes, walking can use paths).
    private func calculateLegs() async {
        let points = (start.map { [$0] } ?? []) + pins.map(\.coordinate)
        guard points.count >= 2 else {
            legs = []
            missingLegs = 0
            return
        }
        routing = true
        defer { routing = false }

        var found: [MKRoute] = []
        var missing = 0
        for (from, to) in zip(points, points.dropFirst()) {
            let request = MKDirections.Request()
            request.source = MKMapItem.at(from)
            request.destination = MKMapItem.at(to)
            request.transportType = travelMode.transportType
            if let route = try? await MKDirections(request: request).calculate().routes.first {
                found.append(route)
            } else {
                missing += 1
            }
            if Task.isCancelled { return }   // mode or stops changed; a new calculation is running
        }
        legs = found
        missingLegs = missing
    }

    /// Opens Apple Maps with turn-by-turn directions to the stop in the chosen travel mode.
    private func openInMaps(_ order: Order) {
        if let coordinate = order.coordinate {
            let item = MKMapItem.at(coordinate)
            item.name = order.customerName.isEmpty ? order.address : order.customerName
            item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: travelMode.mapsLaunchMode])
            return
        }
        // Address couldn't be placed on the map: let Apple Maps search for it instead.
        var components = URLComponents(string: "https://maps.apple.com/")!
        components.queryItems = [URLQueryItem(name: "daddr", value: order.address)]
        switch travelMode {
        case .driving: components.queryItems?.append(URLQueryItem(name: "dirflg", value: "d"))
        case .walking: components.queryItems?.append(URLQueryItem(name: "dirflg", value: "w"))
        case .cycling: break   // Apple Maps links have no cycling flag; Maps uses its default mode
        }
        if let url = components.url { openURL(url) }
    }
}

/// A round numbered badge used for map pins and the route list.
struct StopNumberBadge: View {
    let number: Int

    var body: some View {
        Text("\(number)")
            .font(.subheadline.bold())
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(number == 1 ? Color.green : Color.blue, in: Circle())
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 2)
    }
}

/// Marks where the route starts.
struct StartBadge: View {
    var body: some View {
        Image(systemName: "flag.fill")
            .font(.subheadline.bold())
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(Color.black, in: Circle())
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 2)
    }
}

#Preview {
    MapTabView()
        .modelContainer(for: Order.self, inMemory: true)
}
