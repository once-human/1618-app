import BackgroundTasks
import HealthKit
import UIKit

/// Sends each day's totals to the site whenever Health changes.
///
/// It keeps no queue. Each time iOS wakes the app it reads the days since the
/// last one that arrived and sends those that differ, so a missed update, a
/// locked phone or no signal is made up for next time.
@MainActor
final class Health: ObservableObject {
    static let shared = Health()
    private let store = HKHealthStore()
    private let saved = UserDefaults.standard
    private var watching: Set<HKSampleType> = []
    private var running: Task<Void, Never>?

    struct Day: Equatable {
        var steps, km, kcal, sleep: Double?
        var json: [String: Any] {
            [("steps", steps), ("distanceKm", km), ("activeKcal", kcal), ("sleepHours", sleep)].reduce(into: [:]) { if let v = $1.1 { $0[$1.0] = v } }
        }
        var mark: String { [steps, km, kcal, sleep].map { $0.map { "\($0)" } ?? "" }.joined(separator: "|") }
    }

    @Published private(set) var today = Day()
    @Published private(set) var problem: String?
    @Published private(set) var sentAt: Date?
    @Published private(set) var asked: Bool
    /// What may go to the site. Sleep and workouts are off until I turn them on: the site is public.
    @Published private(set) var activity: Bool
    @Published private(set) var sleep: Bool
    @Published private(set) var workouts: Bool

    private init() {
        saved.register(defaults: ["sendActivity": true])
        asked = saved.bool(forKey: "healthAsked")
        activity = saved.bool(forKey: "sendActivity")
        sleep = saved.bool(forKey: "sendSleep")
        workouts = saved.bool(forKey: "sendWorkouts")
        sentAt = saved.object(forKey: "healthSentAt") as? Date
    }

    private let numbers: [(key: WritableKeyPath<Day, Double?>, type: HKQuantityType, unit: HKUnit, digits: Double)] = [
        (\.steps, HKQuantityType(.stepCount), .count(), 1),
        (\.km, HKQuantityType(.distanceWalkingRunning), .meterUnit(with: .kilo), 100),
        (\.kcal, HKQuantityType(.activeEnergyBurned), .kilocalorie(), 1),
    ]
    private var sleepType: HKCategoryType { HKCategoryType(.sleepAnalysis) }
    private var wanted: [HKSampleType] {
        (activity ? numbers.map(\.type) : []) + (sleep ? [sleepType] : []) + (workouts ? [HKWorkoutType.workoutType()] : [])
    }

    enum Kind: String { case activity = "sendActivity", sleep = "sendSleep", workouts = "sendWorkouts" }
    func set(_ kind: Kind, _ on: Bool) async {
        saved.set(on, forKey: kind.rawValue)
        switch kind {
        case .activity: activity = on
        case .sleep: sleep = on
        case .workouts: workouts = on
        }
        if on { await ask() } else { watch() }
    }

    func ask() async {
        guard HKHealthStore.isHealthDataAvailable(), !wanted.isEmpty else { return }
        do {
            try await store.requestAuthorization(toShare: [], read: Set(wanted))
            saved.set(true, forKey: "healthAsked")
            asked = true
            watch()
            await sync(why: "asked")
        } catch { problem = "Health didn't open: \(error.localizedDescription)" }
    }

    /// Has to run on every launch, including the ones iOS does in the background.
    func watch() {
        guard asked else { return }
        let want = Set(wanted)
        for old in watching.subtracting(want) { store.disableBackgroundDelivery(for: old) { _, _ in } }
        for type in want.subtracting(watching) {
            store.execute(HKObserverQuery(sampleType: type, predicate: nil) { _, done, error in
                Task { @MainActor in
                    if error == nil { await self.sync(why: "Health changed") }
                    done() // iOS stops waking apps that don't say they've finished
                }
            })
            store.enableBackgroundDelivery(for: type, frequency: .immediate) { ok, error in
                if !ok { Task { @MainActor in Log.shared.add("Health won't wake the app: \(error?.localizedDescription ?? "no reason given")") } }
            }
        }
        watching.formUnion(want) // a query for something since turned off just finds nothing to send
    }

    /// Several kinds of data change at once; they share one trip.
    func sync(why: String) async {
        if let running { return await running.value }
        let t = Task { await send(why: why) }
        running = t
        await t.value
        running = nil
    }

    private func send(why: String) async {
        guard asked, !wanted.isEmpty else { return }
        let time = UIApplication.shared.beginBackgroundTask(withName: "Health")
        defer { UIApplication.shared.endBackgroundTask(time) }

        var c = Calendar(identifier: .gregorian); c.timeZone = india
        let start = c.startOfDay(for: .now)
        var marks = saved.dictionary(forKey: "healthSent") as? [String: String] ?? [:]
        // Yesterday always gets a last look: steps after the evening's final update still count.
        let behind = (1...13).first { marks[dayName(c.date(byAdding: .day, value: -$0, to: start)!)] != nil } ?? 1
        do {
            var sent = 0
            for back in (0...behind).reversed() {
                let from = c.date(byAdding: .day, value: -back, to: start)!, to = c.date(byAdding: .day, value: 1, to: from)!
                let name = dayName(from)
                let day = try await read(from, to)
                if back == 0 { today = day }
                let games = workouts ? try await exercise(from, to) : []
                let mark = day.mark + "#" + games.map { "\($0["start"]!)" }.joined(separator: ",")
                guard Login.value != nil, mark != marks[name], !(day.json.isEmpty && games.isEmpty) else { continue }
                var body = day.json
                body["date"] = name
                if !games.isEmpty { body["workouts"] = games }
                try await Site.send("POST", "api/ingest/health", body: body)
                marks[name] = mark
                sent += 1
            }
            let oldest = dayName(c.date(byAdding: .day, value: -14, to: start)!)
            saved.set(marks.filter { $0.key >= oldest }, forKey: "healthSent")
            problem = nil
            if sent > 0 { sentAt = .now; saved.set(sentAt, forKey: "healthSentAt") }
            Log.shared.add(Login.value == nil ? "Health read. Not sent: not logged in" : sent > 0 ? "Health sent (\(why))" : "Health checked, nothing new (\(why))")
        } catch let e as HKError where e.code == .errorDatabaseInaccessible {
            Log.shared.add("Health is locked with the phone. Will send once it's unlocked")
        } catch {
            saved.set(marks, forKey: "healthSent")
            problem = error.localizedDescription
            Log.shared.add("Health not sent: \(error.localizedDescription)")
        }
    }

    private func read(_ from: Date, _ to: Date) async throws -> Day {
        var day = Day()
        if activity {
            let when = HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate)
            for n in numbers {
                do {
                    let q = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: n.type, predicate: when), options: .cumulativeSum)
                    if let v = try await q.result(for: store)?.sumQuantity()?.doubleValue(for: n.unit) { day[keyPath: n.key] = (v * n.digits).rounded() / n.digits }
                } catch let e as HKError where e.code == .errorNoData { continue }
            }
        }
        if sleep { day.sleep = try await slept(from, to) }
        return day
    }

    /// Hours asleep in the night that ended on this day (noon to noon). The phone
    /// and a watch can both record a night, so overlapping stretches count once.
    private func slept(_ from: Date, _ to: Date) async throws -> Double? {
        let noon = HKQuery.predicateForSamples(withStart: from.addingTimeInterval(-12 * 3600), end: to.addingTimeInterval(-12 * 3600), options: .strictEndDate)
        let samples = try await HKSampleQueryDescriptor(predicates: [.categorySample(type: sleepType, predicate: noon)], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store)
        let asleep = samples.filter { HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue).contains($0.value) }.map { DateInterval(start: $0.startDate, end: $0.endDate) }
        let hours = together(asleep) / 3600
        return hours > 0 ? (hours * 10).rounded() / 10 : nil
    }

    private func exercise(_ from: Date, _ to: Date) async throws -> [[String: Any]] {
        let when = HKQuery.predicateForSamples(withStart: from, end: to, options: .strictStartDate)
        return try await HKSampleQueryDescriptor(predicates: [.workout(when)], sortDescriptors: [SortDescriptor(\.startDate)]).result(for: store).map { w in
            var o: [String: Any] = ["type": w.workoutActivityType.words, "start": w.startDate.ISO8601Format(), "minutes": (w.duration / 60).rounded()]
            if let km = w.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?.doubleValue(for: .meterUnit(with: .kilo)) { o["distanceKm"] = (km * 100).rounded() / 100 }
            if let kcal = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()) { o["kcal"] = kcal.rounded() }
            return o
        }
    }

    /// After logging out or in again, everything counts as new.
    func forget() { saved.removeObject(forKey: "healthSent"); saved.removeObject(forKey: "healthSentAt"); sentAt = nil; problem = nil }
}

/// Seconds covered by these stretches, counting overlaps once. They must be sorted by start.
func together(_ all: [DateInterval]) -> TimeInterval {
    var total: TimeInterval = 0, end = Date.distantPast
    for i in all where i.end > end {
        total += i.end.timeIntervalSince(max(i.start, end))
        end = i.end
    }
    return total
}

private extension HKWorkoutActivityType {
    var words: String {
        switch self {
        case .running: "Running"
        case .walking: "Walking"
        case .cycling: "Cycling"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Strength"
        case .highIntensityIntervalTraining: "HIIT"
        case .yoga: "Yoga"
        case .swimming: "Swimming"
        case .hiking: "Hiking"
        case .badminton: "Badminton"
        case .cricket: "Cricket"
        case .soccer: "Football"
        case .coreTraining: "Core"
        default: "Workout"
        }
    }
}
