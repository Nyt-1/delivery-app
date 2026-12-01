import SwiftUI
import MapKit

/// How the driver is getting around. Changes route lines, travel times,
/// and the directions mode used when opening Apple Maps.
enum TravelMode: String, CaseIterable, Identifiable {
    case driving, cycling, walking

    var id: String { rawValue }

    var label: String {
        switch self {
        case .driving: "Car"
        case .cycling: "Bike"
        case .walking: "Walk"
        }
    }

    /// Used in phrases like "about 20 min by bike".
    var byPhrase: String {
        switch self {
        case .driving: "by car"
        case .cycling: "by bike"
        case .walking: "on foot"
        }
    }

    var systemImage: String {
        switch self {
        case .driving: "car.fill"
        case .cycling: "bicycle"
        case .walking: "figure.walk"
        }
    }

    var routeColor: Color {
        switch self {
        case .driving: .blue
        case .cycling: .green
        case .walking: .purple
        }
    }

    /// For route lines and travel times calculated inside the app.
    var transportType: MKDirectionsTransportType {
        switch self {
        case .driving: .automobile
        case .cycling: .cycling
        case .walking: .walking
        }
    }

    /// For handing off to Apple Maps.
    var mapsLaunchMode: String {
        switch self {
        case .driving: MKLaunchOptionsDirectionsModeDriving
        case .cycling: MKLaunchOptionsDirectionsModeCycling
        case .walking: MKLaunchOptionsDirectionsModeWalking
        }
    }
}
