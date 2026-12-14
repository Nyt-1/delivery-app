import Foundation
import SwiftData

enum PaymentMethod: String, Codable, CaseIterable, Identifiable {
    case cash = "Cash"
    case card = "Card"
    var id: String { rawValue }
}

enum OrderStatus: String, Codable, CaseIterable, Identifiable {
    case pending = "Pending"
    case delivered = "Delivered"
    case failed = "Couldn't deliver"
    var id: String { rawValue }
}

@Model
final class Order {
    var restaurantName: String
    var customerName: String
    var address: String
    var phone: String
    var items: String
    var notes: String
    var total: Double
    var tip: Double
    var paymentMethod: PaymentMethod
    var status: OrderStatus
    var createdAt: Date

    // Map & route (step 3). Optional so existing saved orders migrate automatically.
    var latitude: Double? = nil
    var longitude: Double? = nil
    /// The address that was last geocoded. If it matches `address`, we don't look it
    /// up again (even if that lookup failed); editing the address triggers a new lookup.
    var geocodedAddress: String? = nil
    /// Position in the driver's route. nil = not placed yet (goes after placed stops).
    var routeIndex: Int? = nil

    init(restaurantName: String = "",
         customerName: String = "",
         address: String = "",
         phone: String = "",
         items: String = "",
         notes: String = "",
         total: Double = 0,
         tip: Double = 0,
         paymentMethod: PaymentMethod = .cash,
         status: OrderStatus = .pending,
         createdAt: Date = .now) {
        self.restaurantName = restaurantName
        self.customerName = customerName
        self.address = address
        self.phone = phone
        self.items = items
        self.notes = notes
        self.total = total
        self.tip = tip
        self.paymentMethod = paymentMethod
        self.status = status
        self.createdAt = createdAt
    }
}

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
