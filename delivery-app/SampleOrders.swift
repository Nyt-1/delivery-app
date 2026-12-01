import Foundation

/// Fake Chicago-area orders for testing. Everything here is made up:
/// names and restaurants are fictional, and phone numbers use the 555-01xx
/// range reserved for fiction. Addresses use real street names with city and
/// ZIP so they show up in the right place on the map.
enum SampleOrders {

    private struct Sample {
        let restaurant: String
        let customer: String
        let address: String
        let phone: String
        let items: String
        let notes: String
        let total: Double
        let tip: Double
        let payment: PaymentMethod
    }

    private static let pool: [Sample] = [
        Sample(restaurant: "Nonna Rosa's Kitchen", customer: "Dolores Whitfield",
               address: "2150 N Clark St, Chicago, IL 60614", phone: "312-555-0103",
               items: "Large sausage & peppers pizza\nGarlic bread", notes: "",
               total: 27.50, tip: 5, payment: .cash),
        Sample(restaurant: "Golden Lotus", customer: "Kenji Arakawa",
               address: "3401 N Broadway, Chicago, IL 60657", phone: "773-555-0104",
               items: "Kung pao chicken\n2 egg rolls\nHot & sour soup", notes: "Extra spicy, please",
               total: 31.20, tip: 6, payment: .card),
        Sample(restaurant: "Taqueria El Sol", customer: "Priya Raman",
               address: "1550 N Milwaukee Ave, Chicago, IL 60622", phone: "773-555-0105",
               items: "3 al pastor tacos\nChips & guacamole\nHorchata", notes: "Buzz unit 2R",
               total: 18.75, tip: 3, payment: .card),
        Sample(restaurant: "Pierogi Corner", customer: "Aleksandra Nowak",
               address: "4800 N Lincoln Ave, Chicago, IL 60625", phone: "773-555-0106",
               items: "Dozen potato & cheese pierogi\nKielbasa plate", notes: "",
               total: 24.00, tip: 0, payment: .cash),
        Sample(restaurant: "Big Shoulders Grill", customer: "Marcus Bellamy",
               address: "2700 W Division St, Chicago, IL 60622", phone: "773-555-0107",
               items: "2 Italian beef, hot giardiniera\nLarge fries", notes: "Side door, ring bell",
               total: 29.40, tip: 4, payment: .card),
        Sample(restaurant: "Mama Lin's Dumplings", customer: "Mei-Ling Chou",
               address: "1200 W Taylor St, Chicago, IL 60607", phone: "312-555-0108",
               items: "Pork soup dumplings (8)\nScallion pancake", notes: "Leave at front desk",
               total: 22.60, tip: 4, payment: .card),
        Sample(restaurant: "Saffron House", customer: "Fatima Haddad",
               address: "5300 S Hyde Park Blvd, Chicago, IL 60615", phone: "773-555-0109",
               items: "Chicken shawarma platter\nHummus & pita\nBaklava", notes: "Allergic to peanuts",
               total: 34.90, tip: 7, payment: .card),
        Sample(restaurant: "Bridgeport Diner", customer: "Declan Murphy",
               address: "3300 S Halsted St, Chicago, IL 60608", phone: "773-555-0110",
               items: "Patty melt\nChocolate shake", notes: "",
               total: 16.25, tip: 3, payment: .cash),
        Sample(restaurant: "Lake Effect Pizza", customer: "Grace Okafor",
               address: "800 Davis St, Evanston, IL 60201", phone: "847-555-0111",
               items: "Medium deep dish, spinach & mushroom\nCaesar salad", notes: "Gate code 2280",
               total: 38.00, tip: 8, payment: .card),
        Sample(restaurant: "Hearth & Honey Bakery Cafe", customer: "Henry Lindqvist",
               address: "1100 Lake St, Oak Park, IL 60301", phone: "708-555-0112",
               items: "Turkey club\nTomato bisque\n2 cinnamon rolls", notes: "",
               total: 25.80, tip: 0, payment: .cash),
        Sample(restaurant: "Mama Teresa's Trattoria", customer: "Tomás Ibarra",
               address: "6400 N Sheridan Rd, Chicago, IL 60626", phone: "773-555-0113",
               items: "Chicken parmesan\nPenne vodka\nTiramisu", notes: "Call when outside",
               total: 42.15, tip: 9, payment: .card),
        Sample(restaurant: "Pilsen Pozole Co.", customer: "Jerome Washington",
               address: "1800 S Blue Island Ave, Chicago, IL 60608", phone: "312-555-0114",
               items: "Large red pozole\n4 tostadas", notes: "",
               total: 19.50, tip: 2, payment: .cash),
    ]

    /// One random sample order, preferring customers whose names aren't already in use.
    static func random(excludingNames used: Set<String>) -> Order {
        let unused = pool.filter { !used.contains($0.customer) }
        let sample = (unused.isEmpty ? pool : unused).randomElement()!
        return Order(restaurantName: sample.restaurant,
                     customerName: sample.customer,
                     address: sample.address,
                     phone: sample.phone,
                     items: sample.items,
                     notes: sample.notes,
                     total: sample.total,
                     tip: sample.tip,
                     paymentMethod: sample.payment)
    }
}
