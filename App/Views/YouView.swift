import SwiftUI

struct YouView: View {
    @ObservedObject private var store = Store.shared
    var body: some View {
        Screen(title: "You") {
            if let d = store.data {
                StatusPanel(d: d)
                BedPanel(d: d)
                PlacePanel(d: d)
                HealthPanel(d: d)
                SendsPanel()
                SiriPanel()
            }
        }
    }
}

private struct StatusPanel: View {
    let d: AdminState
    @ObservedObject private var store = Store.shared
    @State private var text = ""
    @State private var lasting = Lasting.four
    private let ideas = ["Heads-down, building", "In a meeting", "Out for a run", "At the gym", "Travelling", "With friends", "Off for the day"]

    var body: some View {
        Panel("Status") {
            if let s = d.status {
                HStack {
                    VStack(alignment: .leading, spacing: 2) { Text("“\(s.text)”").type(16, 550); Text("Clears in \(left(until: s.until))").quiet() }
                    Spacer()
                    Act("Clear", .quiet) { await store.act("clearStatus", done: "Status cleared") }
                }
                .padding(.leading, 14).padding(.vertical, 6).background(Color.soft, in: .rect(cornerRadius: 12))
            }
            TextField("What are you up to?", text: $text, prompt: Text("What are you up to?").foregroundStyle(Color.quiet)).submitLabel(.done).field()
                .onChange(of: text) { if text.count > 80 { text = String(text.prefix(80)) } }
            Wrap { ForEach(ideas, id: \.self) { i in Chip(i, on: text == i) { text = i } } }
            if !text.trimmed.isEmpty {
                HStack {
                    Text("For how long").type(15)
                    Spacer()
                    Picker("For how long", selection: $lasting) { ForEach(Lasting.allCases) { Text($0.rawValue).tag($0) } }.tint(Color.ink)
                }
                Act("Set status", .primary, full: true) { if await store.act("status", ["text": text.trimmed, "minutes": lasting.minutes], done: "Status set") { text = "" } }
            }
        }
        .animation(.snappy(duration: 0.2), value: text.isEmpty)
    }
}

private struct BedPanel: View {
    let d: AdminState
    @ObservedObject private var store = Store.shared
    var body: some View {
        Panel("Sleep") {
            HStack(alignment: .center) {
                if let b = d.bedtime.shown {
                    VStack(alignment: .leading, spacing: 2) { Text("In bed since \(clock(b.at, in: d.place.tz))").type(16, 550); Text("The site says so for \(left(until: b.until)) more").quiet() }
                    Spacer()
                    Act("I'm up", icon: "sun.max", .plain) { await store.act("wake", done: "Good morning") }
                } else {
                    Text("Awake, as far as the site knows.").type(15).foregroundStyle(Color.quiet)
                    Spacer()
                    Act("Good night", icon: "moon", .plain) { await store.act("bed", done: "Good night") }
                }
            }
            if !d.bedtime.nights.isEmpty {
                Rows(Array(d.bedtime.nights.prefix(5)), id: \.at) { n in
                    HStack {
                        Text(day(n.at))
                        Spacer()
                        Text(clock(n.at, in: d.place.tz) + (n.endedAt.map { " to \(clock($0, in: d.place.tz))" } ?? "")).foregroundStyle(Color.quiet).monospacedDigit()
                    }.type(15)
                }
            }
        }
    }
    private func day(_ at: Date) -> String { at.formatted(Date.FormatStyle(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: d.place.tz) ?? india).weekday(.wide).day().month(.abbreviated)) }
}

private struct PlacePanel: View {
    let d: AdminState
    @ObservedObject private var store = Store.shared
    @State private var search = ""
    @State private var found: [Town]?
    @State private var picked: Town?
    @State private var keep = false

    private var recent: [Town] {
        d.place.recent.map { Town(city: $0.city, cc: $0.country, lat: $0.lat, lon: $0.lon, tz: $0.tz) }.filter { $0.city != d.place.city }
    }

    var body: some View {
        Panel("Place") {
            VStack(alignment: .leading, spacing: 3) {
                Text(d.place.city).type(28, 700, wide: true)
                Text([d.weather.map { "\(Int($0.tempC))°, \($0.label.lowercased())" }, d.place.setAt.map { "set \(ago($0))" }].compactMap { $0 }.joined(separator: ", ")).quiet(14)
            }
            if let h = d.place.held {
                HStack {
                    Text(h.until.map { "Held for \(left(until: Date(timeIntervalSince1970: $0 / 1000))) more." } ?? "Held until you let go.").type(15)
                    Spacer()
                    Act("Let go", .quiet) { if await store.act("letGo", done: "Following your phone again") { await Place.shared.flush() } }
                }
                .padding(.leading, 14).padding(.vertical, 4).background(Color.signalSoft, in: .rect(cornerRadius: 12))
            }
            if let p = picked {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(flag(p.cc)) \(p.city)").type(17, 600)
                    Toggle(isOn: $keep) { Text("Keep it, even if my phone moves").type(15) }.tint(Color.good)
                    HStack {
                        Act("Set to \(p.city)", .primary) {
                            var body: [String: Any] = ["city": p.city, "lat": p.lat, "lon": p.lon, "tz": p.tz, "hold": keep]
                            body["country"] = p.cc
                            if await store.act("place", body, done: "You're in \(p.city) now") { picked = nil; search = ""; found = nil; keep = false }
                        }
                        Act("Cancel", .quiet) { picked = nil }
                    }
                }
                .padding(14).overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.quiet) }
            } else {
                TextField("Search any town", text: $search, prompt: Text("Search any town").foregroundStyle(Color.quiet)).autocorrectionDisabled().field()
                    .task(id: search) {
                        guard search.trimmed.count > 1 else { found = nil; return }
                        try? await Task.sleep(for: .milliseconds(300))
                        guard !Task.isCancelled else { return }
                        await look(["q": search.trimmed])
                    }
                if let found {
                    if found.isEmpty { Nothing("No town called that.") } else {
                        Rows(found) { t in
                            Button { picked = t } label: {
                                HStack { (Text("\(flag(t.cc)) \(t.city)") + Text(t.around.isEmpty ? "" : "  \(t.around)").foregroundColor(.quiet)).type(15).lineLimit(1); Spacer(); Text(clock(in: t.tz)).quiet() }.contentShape(.rect)
                            }.buttonStyle(Press())
                        }
                    }
                } else if !recent.isEmpty { Wrap { ForEach(recent.prefix(5)) { t in Chip("\(flag(t.cc)) \(t.city)") { picked = t } } } }
                Act("Use where I am now", icon: "location", .plain, full: true) {
                    guard let here = await Place.shared.now() else { return store.say("Couldn't get your location. Check it's allowed below.", bad: true) }
                    // Rounded before it leaves the phone: the town is all the site needs.
                    await look(["lat": String((here.coordinate.latitude * 10).rounded() / 10), "lon": String((here.coordinate.longitude * 10).rounded() / 10)])
                    if let t = found?.first { picked = t; found = nil } else { store.say("Couldn't name the town you're in. Search for it instead.", bad: true) }
                }
            }
        }
    }

    private func look(_ q: [String: String]) async {
        struct Got: Decodable { let results: [Town] }
        do { found = try await Site.get(Got.self, "api/admin/places", query: q).results } catch is CancellationError {} catch { if !Task.isCancelled { found = nil; store.say(error.localizedDescription, bad: true) } }
    }
}

private struct HealthPanel: View {
    let d: AdminState
    private struct Bar: Identifiable { let id: String, date: Date, steps: Double? }
    private var bars: [Bar] {
        let known = Dictionary(d.health.map { ($0.day, $0.steps) }) { a, _ in a }
        return (0..<14).reversed().map { b in let at = Date.now.addingTimeInterval(Double(-b) * 86400); let n = dayName(at); return Bar(id: n, date: at, steps: known[n] ?? nil) }
    }
    var body: some View {
        Panel("Health", d.today.map { "Sent \(ago($0.at))" } ?? "Nothing sent today") {
            HStack(alignment: .top) {
                stat("Steps", number(d.today?.steps))
                stat("Kilometres", number(d.today?.distanceKm, 1))
                stat("Active kcal", number(d.today?.activeKcal))
            }
            let most = max(1, bars.compactMap(\.steps).max() ?? 1), known = bars.compactMap(\.steps)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(bars) { b in
                    UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                        .fill(b.steps == nil ? Color.line : b.id == bars.last?.id ? .ink : .quiet.opacity(0.45))
                        .frame(height: b.steps.map { max(4, 92 * $0 / most) } ?? 2)
                }
            }
            .frame(height: 92, alignment: .bottom)
            .accessibilityElement().accessibilityLabel("Steps over the last 14 days").accessibilityValue(known.isEmpty ? "None" : "\(number(known.reduce(0, +) / Double(known.count))) a day on average")
            HStack { Text("Two weeks ago"); Spacer(); if !known.isEmpty { Text("\(number(known.reduce(0, +) / Double(known.count))) steps a day") }; Spacer(); Text("Today") }.quiet()
        }
    }
    private func stat(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 1) { Text(v).type(25, 700, wide: true).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6); Text(k).quiet() }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

/// The switch for everything this phone sends by itself.
private struct SendsPanel: View {
    @ObservedObject private var health = Health.shared
    @ObservedObject private var place = Place.shared
    @Environment(\.openURL) private var open
    var body: some View {
        Panel("What this phone sends") {
            VStack(alignment: .leading, spacing: 14) {
                line("Steps, distance and calories", health.sentAt.map { "Last sent \(ago($0))" } ?? "Not sent yet", health.activity) { on in Task { await health.set(.activity, on) } }
                line("Sleep", "Hours asleep. Your site is public.", health.sleep) { on in Task { await health.set(.sleep, on) } }
                line("Workouts", "Kind, time and distance. Your site is public.", health.workouts) { on in Task { await health.set(.workouts, on) } }
                if let p = health.problem { Text(p).type(14).foregroundStyle(Color.bad) }
                Rule()
                line("Town", place.held ? "Waiting: you're holding a place" : place.sentAt.map { "Last sent \(ago($0))" } ?? "The town only, never closer", place.on) { place.set($0) }
                if place.on, place.allowed != .authorizedAlways {
                    HStack {
                        Text("Location: \(place.allowed.words.lowercased()). Choose Always so it works while closed.").type(14).foregroundStyle(Color.quiet)
                        Spacer()
                        Act(place.allowed == .notDetermined ? "Allow" : "Settings", .plain) { if place.allowed == .notDetermined { place.ask() } else { open(URL(string: UIApplication.openSettingsURLString)!) } }
                    }
                }
                if let p = place.problem { Text(p).type(14).foregroundStyle(Color.bad) }
                Rule()
                HStack {
                    NavigationLinkToLog()
                    Spacer()
                    Act("Send now", icon: "arrow.up", .plain) {
                        if !health.asked { await health.ask() }
                        await health.sync(why: "asked"); await place.flush()
                        if let p = health.problem ?? place.problem { Store.shared.say(p, bad: true) } else { Store.shared.say("Up to date"); await Store.shared.refresh() }
                    }
                }
            }
        }
    }
    private func line(_ name: String, _ about: String, _ on: Bool, _ set: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: .init(get: { on }, set: set)) { VStack(alignment: .leading, spacing: 2) { Text(name).type(16); Text(about).quiet() } }.tint(Color.good)
    }
}

private struct NavigationLinkToLog: View {
    @State private var showing = false
    @ObservedObject private var log = Log.shared
    var body: some View {
        Act("Activity", .quiet) { showing = true }
            .sheet(isPresented: $showing) {
                NavigationStack {
                    ScrollView {
                        Panel(nil) {
                            Rows(log.entries) { e in
                                VStack(alignment: .leading, spacing: 2) { Text(e.what).type(15); Text(when(e.at) + (e.background ? ", while closed" : "") + (e.locked ? ", phone locked" : "")).quiet() }
                            }
                        }.padding(16)
                    }
                    .background(Color.paper).foregroundStyle(Color.ink)
                    .navigationTitle("Activity").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("Done") { showing = false } }
                }
            }
    }
}

private struct SiriPanel: View {
    var body: some View {
        Panel("Siri") {
            Text("Works already, with the app's name: “Set my status in 1618”, “Good night 1618”.").type(15).foregroundStyle(Color.quiet)
            Rule()
            Text("For plain “Hey Siri, good night”, add these two once. If you have the old ones, choose Replace.").type(15)
            HStack(spacing: 8) { add("Good Night", "moon"); add("Good Morning", "sun.max") }
        }
    }
    private func add(_ name: String, _ icon: String) -> some View {
        Act(name, icon: icon, .plain, full: true) { if let url = Bundle.main.url(forResource: name, withExtension: "shortcut") { OpenIn.shortcuts(url) } }
    }
}

/// Hands a file to another app.
@MainActor
enum OpenIn {
    private static var sheet: UIDocumentInteractionController?
    static func shortcuts(_ url: URL) {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first, let view = window.rootViewController?.view else { return }
        let c = UIDocumentInteractionController(url: url)
        sheet = c
        if !c.presentOpenInMenu(from: .zero, in: view, animated: true) { Store.shared.say("The Shortcuts app isn't installed.", bad: true) }
    }
}
