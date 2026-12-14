import AppIntents
import SwiftData

/// Siri: "Call my next customer". Dials the phone number of the next pending stop
/// (stop 1 in the route). The driver confirms the call in the iOS call prompt.
struct CallNextCustomerIntent: AppIntent {
    static let title: LocalizedStringResource = "Call Next Customer"
    static let description = IntentDescription("Calls the customer for your next pending delivery.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & OpensIntent {
        let container = try ModelContainer(for: Order.self)
        let orders = try container.mainContext.fetch(FetchDescriptor<Order>())
        guard let next = Order.route(from: orders).first else {
            throw CallError.noPendingOrders
        }
        let digits = next.phone.filter { $0.isNumber || $0 == "+" }
        guard !digits.isEmpty, let url = URL(string: "tel:\(digits)") else {
            throw CallError.noPhoneNumber(next.customerName)
        }
        let name = next.customerName.isEmpty ? "your next customer" : next.customerName
        return .result(opensIntent: OpenURLIntent(url), dialog: "Calling \(name).")
    }
}

enum CallError: Error, CustomLocalizedStringResourceConvertible {
    case noPendingOrders
    case noPhoneNumber(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noPendingOrders: "You have no pending orders."
        case .noPhoneNumber(let name):
            name.isEmpty ? "Your next order has no phone number." : "\(name) has no phone number."
        }
    }
}

/// Makes the phrase work in Siri with no setup.
struct DeliveryShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CallNextCustomerIntent(),
            phrases: [
                "Call my next customer in \(.applicationName)",
                "Call next customer in \(.applicationName)",
                "Call the customer in \(.applicationName)"
            ],
            shortTitle: "Call Next Customer",
            systemImageName: "phone.fill"
        )
    }
}
