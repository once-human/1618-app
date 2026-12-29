import CoreLocation

/// Knows roughly which town the phone is in. Uses phone masts rather than GPS,
/// and iOS wakes the app when it has moved a good distance.
@MainActor
final class Place: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    static let shared = Place()
    private let manager = CLLocationManager()
    @Published private(set) var city: String?
    @Published private(set) var allowed: CLAuthorizationStatus = .notDetermined

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
        allowed = manager.authorizationStatus
        city = UserDefaults.standard.string(forKey: "city")
    }

    /// iOS asks for "While Using" first; "Always" can only be asked after that.
    func ask() {
        if allowed == .notDetermined { manager.requestWhenInUseAuthorization() } else { manager.requestAlwaysAuthorization() }
    }

    func watch() {
        guard allowed == .authorizedAlways || allowed == .authorizedWhenInUse else { return }
        manager.startMonitoringSignificantLocationChanges()
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let was = allowed
        allowed = m.authorizationStatus
        if was != allowed { Log.shared.add("Place: permission is now \(allowed.words)") }
        if was == .notDetermined, allowed == .authorizedWhenInUse { m.requestAlwaysAuthorization() }
        watch()
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations all: [CLLocation]) {
        guard let here = all.last else { return }
        Task {
            do {
                let found = try await CLGeocoder().reverseGeocodeLocation(here).first?.locality
                let changed = found != nil && found != city
                if let found { city = found; UserDefaults.standard.set(found, forKey: "city") }
                Log.shared.add(found == nil ? "Place: moved, no town found" : changed ? "Place: town changed" : "Place: moved, same town")
            } catch { Log.shared.add("Place: moved, town lookup failed. \(error.localizedDescription)") }
        }
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        Log.shared.add("Place: failed. \(error.localizedDescription)")
    }
}

extension CLAuthorizationStatus {
    var words: String {
        switch self {
        case .authorizedAlways: "Always"
        case .authorizedWhenInUse: "While Using"
        case .denied, .restricted: "Not allowed"
        default: "Not asked yet"
        }
    }
}
