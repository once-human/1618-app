import HealthKit

/// Reads today's numbers, and asks iOS to wake the app when they change.
@MainActor
final class Health: ObservableObject {
    static let shared = Health()
    private let store = HKHealthStore()
    private var watching = false

    @Published private(set) var today: [String: String] = [:]

    private let numbers: [(name: String, type: HKQuantityType, unit: HKUnit)] = [
        ("Steps", HKQuantityType(.stepCount), .count()),
        ("Kilometres", HKQuantityType(.distanceWalkingRunning), .meterUnit(with: .kilo)),
        ("Active kcal", HKQuantityType(.activeEnergyBurned), .kilocalorie()),
    ]

    func ask() async {
        do {
            try await store.requestAuthorization(toShare: [], read: Set(numbers.map(\.type)))
            Log.shared.add("Health: you answered the permission screen")
            UserDefaults.standard.set(true, forKey: "healthAsked")
            watch()
            await read()
        } catch { Log.shared.add("Health: asking failed. \(error.localizedDescription)") }
    }

    /// Has to run on every launch, including the ones iOS does in the background.
    func watch() {
        guard UserDefaults.standard.bool(forKey: "healthAsked"), !watching else { return }
        watching = true
        for n in numbers {
            let query = HKObserverQuery(sampleType: n.type, predicate: nil) { _, done, error in
                Task { @MainActor in
                    if let error { Log.shared.add("Health: \(n.name) watch failed. \(error.localizedDescription)") }
                    else { await self.read(n.name) }
                    done() // iOS stops waking apps that don't say they've finished
                }
            }
            store.execute(query)
            store.enableBackgroundDelivery(for: n.type, frequency: .immediate) { ok, error in
                Task { @MainActor in
                    Log.shared.add(ok ? "Health: background updates on for \(n.name)" : "Health: background updates REFUSED for \(n.name). \(error?.localizedDescription ?? "")")
                }
            }
        }
    }

    func read(_ only: String? = nil) async {
        let day = HKQuery.predicateForSamples(withStart: Calendar.current.startOfDay(for: .now), end: nil)
        for n in numbers where only == nil || n.name == only {
            let q = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: n.type, predicate: day), options: .cumulativeSum)
            do {
                let sum = try await q.result(for: store)?.sumQuantity()?.doubleValue(for: n.unit)
                today[n.name] = sum.map { $0.formatted(.number.precision(.fractionLength(n.name == "Kilometres" ? 1 : 0))) }
                Log.shared.add("Health: \(n.name) \(sum == nil ? "has nothing for today" : "read")")
            } catch { Log.shared.add("Health: \(n.name) couldn't be read. \(error.localizedDescription)") }
        }
    }
}
