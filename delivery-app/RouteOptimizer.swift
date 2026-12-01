import Foundation
import CoreLocation

extension Order {
    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// Puts stops in an efficient order, starting from the driver's start point.
///
/// "Efficient" = shortest total straight-line distance from the start through
/// every stop (the driver doesn't need to come back). Straight-line distance is
/// a good, instant stand-in for real travel time inside a city grid and needs no
/// network calls.
///
/// - Up to 12 stops: checks every possible order (exact best answer).
/// - More than 12: nearest-stop-first, then improved by untangling crossings
///   (2-opt). Very close to best and still instant.
enum RouteOptimizer {

    static let exactLimit = 12

    // MARK: - Applying to orders

    /// Re-orders every stop for the shortest route. Stops without a map location
    /// go at the end in their current order.
    static func optimize(_ route: [Order], from start: CLLocationCoordinate2D) {
        let located = route.filter { $0.coordinate != nil }
        let unlocated = route.filter { $0.coordinate == nil }
        let order = bestOrder(from: start, through: located.map { $0.coordinate! })
        for (index, stop) in (order.map { located[$0] } + unlocated).enumerated() {
            stop.routeIndex = index
        }
    }

    /// Adds stops that aren't in the route yet (new orders) at the spot where they
    /// add the least distance, without disturbing the order the driver already has.
    /// If no stop has been placed yet, optimizes the whole route instead.
    static func placeNewStops(_ route: [Order], from start: CLLocationCoordinate2D) {
        let placed = route.filter { $0.routeIndex != nil }
        let new = route.filter { $0.routeIndex == nil && $0.coordinate != nil }
        guard !new.isEmpty else { return }
        guard placed.contains(where: { $0.coordinate != nil }) else {
            optimize(route, from: start)
            return
        }

        var result = placed
        for stop in new {
            let position = cheapestInsertion(of: stop.coordinate!, into: result.map(\.coordinate), from: start)
            result.insert(stop, at: position)
        }
        let unlocatedNew = route.filter { $0.routeIndex == nil && $0.coordinate == nil }
        for (index, stop) in (result + unlocatedNew).enumerated() {
            stop.routeIndex = index
        }
    }

    // MARK: - Pure math (testable without the app)

    /// Total straight-line meters for visiting `points` in `order`, starting at `start`.
    static func pathLength(from start: CLLocationCoordinate2D, through points: [CLLocationCoordinate2D],
                           order: [Int]) -> CLLocationDistance {
        var total = 0.0
        var previous = start
        for index in order {
            total += meters(previous, points[index])
            previous = points[index]
        }
        return total
    }

    /// The visiting order (indices into `points`) with the shortest total distance.
    static func bestOrder(from start: CLLocationCoordinate2D,
                          through points: [CLLocationCoordinate2D]) -> [Int] {
        let n = points.count
        guard n > 1 else { return Array(0..<n) }

        let fromStart = points.map { meters(start, $0) }
        let between = points.map { a in points.map { b in meters(a, b) } }

        return n <= exactLimit
            ? exactOrder(fromStart: fromStart, between: between)
            : improvedGreedyOrder(fromStart: fromStart, between: between)
    }

    /// Where to insert a new point so it adds the least distance. `route` may contain
    /// nils (stops with no location); those are skipped when measuring.
    static func cheapestInsertion(of point: CLLocationCoordinate2D,
                                  into route: [CLLocationCoordinate2D?],
                                  from start: CLLocationCoordinate2D) -> Int {
        var bestPosition = route.count
        var bestAdded = CLLocationDistance.infinity

        for position in 0...route.count {
            let previous = route[..<position].last(where: { $0 != nil }).flatMap { $0 } ?? start
            let next = route[position...].first(where: { $0 != nil }).flatMap { $0 }
            let added: CLLocationDistance
            if let next {
                added = meters(previous, point) + meters(point, next) - meters(previous, next)
            } else {
                added = meters(previous, point)
            }
            if added < bestAdded {
                bestAdded = added
                bestPosition = position
            }
        }
        return bestPosition
    }

    // MARK: - Algorithms

    /// Exact shortest open path from the start through every point (Held–Karp).
    private static func exactOrder(fromStart: [Double], between: [[Double]]) -> [Int] {
        let n = fromStart.count
        let full = 1 << n
        // cost[mask * n + j]: shortest path from start visiting `mask`, ending at j.
        var cost = [Double](repeating: .infinity, count: full * n)
        var parent = [Int](repeating: -1, count: full * n)
        for j in 0..<n { cost[(1 << j) * n + j] = fromStart[j] }

        for mask in 1..<full {
            for j in 0..<n where mask & (1 << j) != 0 {
                let current = cost[mask * n + j]
                guard current < .infinity else { continue }
                for k in 0..<n where mask & (1 << k) == 0 {
                    let nextMask = mask | (1 << k)
                    let candidate = current + between[j][k]
                    if candidate < cost[nextMask * n + k] {
                        cost[nextMask * n + k] = candidate
                        parent[nextMask * n + k] = j
                    }
                }
            }
        }

        var end = 0
        for j in 1..<n where cost[(full - 1) * n + j] < cost[(full - 1) * n + end] { end = j }

        var order: [Int] = []
        var mask = full - 1
        var j = end
        while j != -1 {
            order.append(j)
            let previous = parent[mask * n + j]
            mask ^= (1 << j)
            j = previous
        }
        return order.reversed()
    }

    /// Nearest-stop-first, then 2-opt: keep reversing stretches of the route while
    /// that makes it shorter.
    private static func improvedGreedyOrder(fromStart: [Double], between: [[Double]]) -> [Int] {
        let n = fromStart.count
        var remaining = Set(0..<n)
        var order: [Int] = []
        var current: Int? = nil
        while !remaining.isEmpty {
            let next = remaining.min { a, b in
                (current.map { between[$0][a] } ?? fromStart[a]) < (current.map { between[$0][b] } ?? fromStart[b])
            }!
            order.append(next)
            remaining.remove(next)
            current = next
        }

        func d(_ a: Int?, _ b: Int) -> Double { a.map { between[$0][b] } ?? fromStart[b] }

        var improved = true
        while improved {
            improved = false
            for i in 0..<(n - 1) {
                for k in (i + 1)..<n {
                    let before = i == 0 ? nil : order[i - 1]
                    let after = k == n - 1 ? nil : order[k + 1]
                    let oldCost = d(before, order[i]) + (after.map { between[order[k]][$0] } ?? 0)
                    let newCost = d(before, order[k]) + (after.map { between[order[i]][$0] } ?? 0)
                    if newCost < oldCost - 0.01 {
                        order[i...k].reverse()
                        improved = true
                    }
                }
            }
        }
        return order
    }

    static func meters(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> CLLocationDistance {
        CLLocation(latitude: a.latitude, longitude: a.longitude)
            .distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude))
    }
}
