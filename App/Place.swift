import CoreLocation
import UIKit

/// Tells the site when I change town. Uses phone masts rather than GPS, and
/// only ever sends the town's name and a point rounded to about 10 km.
@MainActor
final class Place: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
    static let shared = Place()
    private let manager = CLLocationManager()
    private let saved = UserDefaults.standard

    @Published private(set) var city: String?
    @Published private(set) var allowed: CLAuthorizationStatus
    @Published private(set) var on: Bool
    @Published private(set) var sentAt: Date?
    @Published private(set) var problem: String?
    /// The site is holding a town I picked, so it ignored the phone.
    @Published private(set) var held = false

    override private init() {
        saved.register(defaults: ["sendPlace": true])
        on = saved.bool(forKey: "sendPlace")
        city = saved.string(forKey: "city")
        sentAt = saved.object(forKey: "placeSentAt") as? Date
        allowed = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers
    }

    /// iOS asks for "While Using" first; "Always" can only be asked after that.
    func ask() {
        switch allowed {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: manager.requestAlwaysAuthorization()
        default: break
        }
    }

    func set(_ yes: Bool) {
        on = yes
        saved.set(yes, forKey: "sendPlace")
        if yes { ask() }
        watch()
    }

    func watch() {
        if on, allowed == .authorizedAlways || allowed == .authorizedWhenInUse { manager.startMonitoringSignificantLocationChanges() } else { manager.stopMonitoringSignificantLocationChanges() }
    }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let was = allowed
        allowed = m.authorizationStatus
        if was == .notDetermined, allowed == .authorizedWhenInUse { m.requestAlwaysAuthorization() }
        watch()
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations all: [CLLocation]) {
        guard on, let here = all.last, here.timestamp.timeIntervalSinceNow > -3600 else { return }
        Task { await found(here) }
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) { Log.shared.add("Place failed: \(error.localizedDescription)") }

    private func found(_ here: CLLocation) async {
        let time = UIApplication.shared.beginBackgroundTask(withName: "Place")
        defer { UIApplication.shared.endBackgroundTask(time) }
        guard let p = try? await CLGeocoder().reverseGeocodeLocation(here, preferredLocale: Locale(identifier: "en")).first, let name = p.locality ?? p.subAdministrativeArea else {
            return Log.shared.add("Moved, but couldn't name the town")
        }
        var next: [String: Any] = ["city": name, "lat": (here.coordinate.latitude * 10).rounded() / 10, "lon": (here.coordinate.longitude * 10).rounded() / 10]
        next["country"] = p.isoCountryCode
        next["tz"] = (p.timeZone ?? .current).identifier // for towns the site can't look up
        let same = city == name && saved.string(forKey: "placeSent") == name
        city = name
        saved.set(name, forKey: "city")
        guard !same else { return Log.shared.add("Moved, still in the same town") }
        saved.set(next, forKey: "placeWaiting")
        await flush()
    }

    private var sending = false

    /// Send the town if it hasn't arrived yet. Safe to call any time.
    func flush() async {
        guard on, !sending, Login.value != nil, let next = saved.dictionary(forKey: "placeWaiting") else { return }
        sending = true
        defer { sending = false }
        do {
            let data = try await Site.send("POST", "api/location", body: next)
            struct Said: Decodable { let held: Bool? }
            held = (try? JSONDecoder().decode(Said.self, from: data))?.held ?? false
            problem = nil
            if held { return Log.shared.add("Town not changed: you're holding one on the site") } // still waiting, for when I let go
            saved.removeObject(forKey: "placeWaiting")
            saved.set(city, forKey: "placeSent")
            sentAt = .now
            saved.set(sentAt, forKey: "placeSentAt")
            Log.shared.add("Town sent")
        } catch {
            problem = error.localizedDescription
            Log.shared.add("Town not sent: \(error.localizedDescription)")
        }
    }

    /// "Use where I am now" in You.
    func now() async -> CLLocation? {
        guard allowed == .authorizedAlways || allowed == .authorizedWhenInUse else { ask(); return nil }
        do { for try await u in CLLocationUpdate.liveUpdates().prefix(8) { if let l = u.location { return l } } } catch {}
        return nil
    }

    func forget() { ["placeSent", "placeSentAt", "placeWaiting"].forEach(saved.removeObject); sentAt = nil; problem = nil; held = false }

    /// After logging in: send the town we already know about.
    func start() {
        watch()
        if on, allowed == .authorizedAlways || allowed == .authorizedWhenInUse { manager.requestLocation() }
    }
}

extension CLAuthorizationStatus {
    var words: String {
        switch self {
        case .authorizedAlways: "Always"
        case .authorizedWhenInUse: "Only while the app is open"
        case .denied, .restricted: "Not allowed"
        default: "Not asked yet"
        }
    }
}
