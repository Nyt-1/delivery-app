import SwiftUI
import SwiftData
import CoreLocation

/// Drag pending stops into the order you'll drive them. The order is saved on the
/// orders themselves, so it sticks between app launches.
struct RouteOrderView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var orders: [Order]

    @State private var start: CLLocationCoordinate2D?

    private var stops: [Order] { Order.route(from: orders) }

    /// Straight-line length of the current order vs. the most efficient order.
    private var efficiency: (current: CLLocationDistance, best: CLLocationDistance)? {
        guard let start else { return nil }
        let points = stops.compactMap(\.coordinate)
        guard points.count >= 2 else { return nil }
        let current = RouteOptimizer.pathLength(from: start, through: points, order: Array(points.indices))
        let best = RouteOptimizer.pathLength(from: start, through: points,
                                             order: RouteOptimizer.bestOrder(from: start, through: points))
        return (current, best)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        StartBadge()
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Start").font(.headline)
                            Text(RouteStart.presetAddress)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .moveDisabled(true)
                }
                Section {
                    stopRows
                } footer: {
                    efficiencyNote
                }
            }
            .environment(\.editMode, .constant(.active))
            .overlay {
                if stops.isEmpty {
                    ContentUnavailableView("No pending orders", systemImage: "map")
                }
            }
            .navigationTitle("Route Order")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Optimize", systemImage: "wand.and.stars", action: optimize)
                        .labelStyle(.titleAndIcon)
                        .disabled(start == nil || stops.count < 2)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                start = await RouteStart.presetCoordinate()
            }
        }
    }

    @ViewBuilder
    private var efficiencyNote: some View {
        if let efficiency {
            let extra = efficiency.current - efficiency.best
            if extra < max(50, efficiency.best * 0.01) {
                Label("This is the most efficient order from the start point.", systemImage: "checkmark.seal.fill")
                    .foregroundStyle(.green)
            } else {
                Label("This order is \(Self.miles(extra)) longer than the most efficient one. Tap Optimize to fix it.",
                      systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        }
    }

    private static func miles(_ meters: CLLocationDistance) -> String {
        Measurement(value: meters, unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .road))
    }

    private func optimize() {
        guard let start else { return }
        withAnimation { RouteOptimizer.optimize(stops, from: start) }
    }

    private var stopRows: some View {
                ForEach(Array(stops.enumerated()), id: \.element.persistentModelID) { index, order in
                    HStack(spacing: 12) {
                        StopNumberBadge(number: index + 1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(order.customerName.isEmpty ? "No name" : order.customerName)
                                .font(.headline)
                            Text(order.address)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if order.coordinate == nil && order.geocodedAddress == order.address {
                            Image(systemName: "mappin.slash")
                                .foregroundStyle(.orange)
                                .accessibilityLabel("Not found on map")
                        }
                    }
                }
                .onMove(perform: move)
    }

    /// Applies the drag and renumbers every pending stop so the new order is saved.
    private func move(from source: IndexSet, to destination: Int) {
        var reordered = stops
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, order) in reordered.enumerated() {
            order.routeIndex = index
        }
    }
}
