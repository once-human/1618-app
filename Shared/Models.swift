import Foundation

/// What /api/admin/state sends. Anything the site might leave out is optional.
struct AdminState: Decodable {
    struct Place: Decodable {
        let city: String, tz: String
        let setAt: Date?
        let held: Hold?
        let recent: [Recent]
        struct Hold: Decodable { let until: Double? }
        struct Recent: Decodable { let city: String, country: String?, lat: Double, lon: Double, tz: String }
    }
    struct Bedtime: Decodable {
        let shown: Bed?, window: Bed?
        let nights: [Night]
        struct Night: Decodable { let at: Date, via: String?, endedAt: Date? }
    }
    struct HealthDay: Decodable { let day: String, steps: Double?, distanceKm: Double?, activeKcal: Double?, sleepHours: Double?, at: Date }
    struct Visitors: Decodable {
        let day: String, people: Int, total: Int?
        let places: [Spot]
        struct Spot: Decodable { let city: String?, country: String?, lat: Double?, lon: Double?, n: Int }
    }
    struct Talk: Decodable {
        let telegram: Telegram, threads: [Thread]
        struct Telegram: Decodable { let configured: Bool, owner: Owner?; struct Owner: Decodable { let name: String? } }
    }
    struct Sources: Decodable {
        let checks: [Check], checkedAt: Date
        struct Check: Decodable { let name: String, ok: Bool?, detail: String?, ms: Double? }
    }
    struct Store: Decodable { let plays: Int, first: String?, pins: Int, events: Int, plays_today: Int, lastSync: Date?, backfillDone: Bool }
    struct Heard: Decodable { let track: String, artist: String, at: Date?, nowPlaying: Bool? }
    struct Phone: Decodable, Identifiable { let id: String, name: String, at: Date, seenAt: Date }
    struct Visit: Decodable { let at: Date, city: String?, country: String?, device: String }

    let at: Date
    let theme: String?
    let place: Place
    let weather: Weather?
    let status: Status?
    let bedtime: Bedtime
    let github: Push?
    let music: [Heard]?
    let health: [HealthDay]
    let visitors: Visitors
    let talk: Talk
    let posts: [Post]
    let sources: Sources
    let store: Store?
    let logins: [Visit]
    let phones: [Phone]?

    var waiting: [Thread] { talk.threads.filter(\.isNew) }
    var today: HealthDay? { health.first { $0.day == visitors.day } }
}

struct Weather: Decodable { let tempC: Double, label: String }
struct Status: Decodable { let text: String, setAt: Date, until: Date }
struct Bed: Decodable { let at: Date, until: Date }
struct Push: Decodable { let repo: String, at: Date }

struct Thread: Decodable, Identifiable, Hashable {
    struct Last: Decodable, Hashable { let side: String, text: String, at: Date }
    let id: String
    let name: String?, city: String?, country: String?, page: String?, via: String?
    let blocked: Bool, anon: Bool
    let createdAt: Date, lastAt: Date, readAt: Date?
    let count: Int, siblings: Int
    let device: String?, network: String?
    let last: Last?

    var who: String { name ?? (anon ? "Anonymous" : "No name yet") }
    /// They wrote last, and I haven't looked since.
    var isNew: Bool { last?.side == "visitor" && !blocked && (readAt.map { $0 < last!.at } ?? true) }
}

struct Message: Decodable, Identifiable, Equatable {
    let id: Int, side: String, text: String, at: Date
    var mine: Bool { side == "me" }
}

struct Post: Decodable, Identifiable {
    struct Song: Decodable { let track: String?, artist: String?, art: String?, link: String?, preview: String? }
    /// How often I've played it since it was sent.
    struct Played: Decodable { let n: Int }
    let id: ID, kind: String, name: String?, message: String?, song: Song?, hidden: Bool, at: Date, played: Played?
    var isSong: Bool { kind == "song" }

    /// The database sends its long ids as text; either form is fine.
    struct ID: Decodable, Hashable {
        let value: String
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            value = try (try? c.decode(String.self)) ?? String(c.decode(Int.self))
        }
    }
}

struct Town: Decodable, Identifiable, Equatable {
    let city: String
    var region: String?, country: String?, cc: String?
    let lat: Double, lon: Double, tz: String
    var id: String { "\(city)\(lat)\(lon)" }
    var around: String { [region, country].compactMap { $0 }.joined(separator: ", ") }
}

/// Lists where one entry the app can't read is left out, instead of losing the whole screen.
protocol Skippable: Decodable {}
extension Post: Skippable {}
extension Thread: Skippable {}
extension AdminState.HealthDay: Skippable {}
extension AdminState.Heard: Skippable {}
extension AdminState.Visit: Skippable {}
extension AdminState.Phone: Skippable {}
extension AdminState.Bedtime.Night: Skippable {}
extension AdminState.Visitors.Spot: Skippable {}
extension AdminState.Sources.Check: Skippable {}
extension AdminState.Place.Recent: Skippable {}

private struct Try<T: Decodable>: Decodable {
    let value: T?
    init(from d: Decoder) throws { value = try? T(from: d) }
}

extension KeyedDecodingContainer {
    func decode<T: Skippable>(_: [T].Type, forKey k: Key) throws -> [T] { try decode([Try<T>].self, forKey: k).compactMap(\.value) }
    func decodeIfPresent<T: Skippable>(_: [T].Type, forKey k: Key) throws -> [T]? { try decodeIfPresent([Try<T>].self, forKey: k)?.compactMap(\.value) }
}

/// What the site tells everyone, from /api/live. The widget only needs this.
struct Live: Decodable {
    struct Presence: Decodable {
        struct Place: Decodable { let city: String, tz: String }
        struct Health: Decodable { let steps: Double? }
        let place: Place, weather: Weather?, status: Status?, bedtime: Bed?, health: Health?
    }
    struct Music: Decodable {
        let tracks: [Track]?
        struct Track: Decodable { let track: String, artist: String, nowPlaying: Bool }
    }
    let presence: Presence
    let music: Music
}

struct Desk: Decodable {
    struct Doing: Decodable { let label: String }
    let online: Bool, lastSeen: Date?, doing: Doing?
}
