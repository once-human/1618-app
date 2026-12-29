import Foundation

/// The same wording the web admin uses.
let india = TimeZone(identifier: "Asia/Kolkata")!

func ago(_ d: Date?, now: Date = .now) -> String {
    guard let d else { return "never" }
    let s = max(0, now.timeIntervalSince(d))
    if s < 45 { return "just now" }
    let m = Int((s / 60).rounded())
    if m < 60 { return "\(m) min ago" }
    let h = Int((Double(m) / 60).rounded())
    return h < 36 ? "\(h) h ago" : "\(Int((Double(h) / 24).rounded())) days ago"
}

func left(until d: Date, now: Date = .now) -> String {
    let m = Int((d.timeIntervalSince(now) / 60).rounded())
    if m <= 0 { return "a moment" }
    if m < 60 { return "\(m) min" }
    if m >= 48 * 60 { return "\(Int((Double(m) / 1440).rounded())) days" }
    return "\(m / 60) h" + (m % 60 == 0 ? "" : " \(m % 60) min")
}

func clock(_ d: Date = .now, in tz: String? = nil) -> String {
    var f = Date.FormatStyle(timeZone: tz.flatMap(TimeZone.init(identifier:)) ?? india).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
    f.locale = Locale(identifier: "en_GB")
    return d.formatted(f)
}

func when(_ d: Date) -> String {
    var f = Date.FormatStyle(timeZone: india).day().month(.abbreviated).hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
    f.locale = Locale(identifier: "en_GB")
    return d.formatted(f)
}

func number(_ n: Double?, _ digits: Int = 0) -> String {
    n.map { $0.formatted(.number.precision(.fractionLength(0...digits)).locale(Locale(identifier: "en_IN"))) } ?? "–"
}
func number(_ n: Int?) -> String { number(n.map(Double.init)) }
func count(_ n: Int, _ one: String, _ many: String? = nil) -> String { "\(number(n)) \(n == 1 ? one : many ?? one + "s")" }

func flag(_ cc: String?) -> String {
    guard let cc = cc?.uppercased(), cc.count == 2, cc.allSatisfy({ ("A"..."Z").contains($0) }) else { return "" }
    return String(String.UnicodeScalarView(cc.unicodeScalars.compactMap { UnicodeScalar(0x1F1A5 + $0.value) }))
}

func town(_ city: String?, _ cc: String?) -> String {
    let country = cc.flatMap { Locale(identifier: "en").localizedString(forRegionCode: $0) }
    return [city, country].compactMap { $0 }.joined(separator: ", ").nonEmpty ?? "Somewhere unknown"
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// "2026-12-29" in India, which is how the site counts days.
func dayName(_ d: Date) -> String {
    var c = Calendar(identifier: .gregorian); c.timeZone = india
    let p = c.dateComponents([.year, .month, .day], from: d)
    return String(format: "%04d-%02d-%02d", p.year!, p.month!, p.day!)
}

/// How long a status lasts.
enum Lasting: String, CaseIterable, Identifiable, Sendable {
    case half = "30 min", one = "1 hour", two = "2 hours", four = "4 hours", tonight = "Until tonight", tomorrow = "Until tomorrow"
    var id: Self { self }
    var minutes: Int {
        switch self {
        case .half: 30
        case .one: 60
        case .two: 120
        case .four: 240
        case .tonight: Self.minutes(to: 23, 59, tomorrow: false)
        case .tomorrow: Self.minutes(to: 9, 0, tomorrow: true)
        }
    }
    private static func minutes(to h: Int, _ m: Int, tomorrow: Bool) -> Int {
        var c = Calendar(identifier: .gregorian); c.timeZone = india
        let day = c.date(byAdding: .day, value: tomorrow ? 1 : 0, to: .now)!
        return max(10, Int(c.date(bySettingHour: h, minute: m, second: 0, of: day)!.timeIntervalSinceNow / 60))
    }
}
