import CoreLocation

/// Where the driver's route starts.
///
/// For now this is a fixed preset address so routes can be planned and tested
/// from a known spot. Later, set `usePresetAddress = false` to start from the
/// phone's live location instead.
enum RouteStart {
    static let usePresetAddress = true
    static let presetAddress = "111 S Michigan Ave, Chicago, IL 60603"

    /// Looked up once per app launch, then reused.
    private static var cachedCoordinate: CLLocationCoordinate2D?

    static func presetCoordinate() async -> CLLocationCoordinate2D? {
        if let cachedCoordinate { return cachedCoordinate }
        let found = await AddressGeocoder.coordinate(for: presetAddress)
        cachedCoordinate = found
        return found
    }
}
