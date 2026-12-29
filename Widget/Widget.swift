import AppIntents
import SwiftUI
import WidgetKit

struct Moment: TimelineEntry { let date: Date; let live: Live?; let loggedIn: Bool }

struct Feed: TimelineProvider {
    func placeholder(in: Context) -> Moment { Moment(date: .now, live: nil, loggedIn: true) }
    func getSnapshot(in: Context, completion: @escaping (Moment) -> Void) { Task { completion(await now()) } }
    func getTimeline(in: Context, completion: @escaping (Timeline<Moment>) -> Void) {
        Task {
            let m = await now()
            // Look again in 20 minutes, sooner if a status runs out or nothing loaded.
            let soon = [m.live?.presence.status?.until, m.live?.presence.bedtime?.until].compactMap { $0 }.filter { $0 > .now }.min()
            completion(Timeline(entries: [m], policy: .after(min(soon ?? .distantFuture, .now.addingTimeInterval(m.live == nil ? 300 : 1200)))))
        }
    }
    private func now() async -> Moment { Moment(date: .now, live: try? await Site.get(Live.self, "api/live"), loggedIn: Login.value != nil) }
}

struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "now", provider: Feed()) { WidgetView(m: $0) }
            .configurationDisplayName("Right now")
            .description("What your site says about you, with a button to change it.")
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct WidgetView: View {
    let m: Moment
    @Environment(\.widgetFamily) private var family

    private var p: Live.Presence? { m.live?.presence }
    private var bed: Bed? { p?.bedtime.flatMap { $0.until > m.date ? $0 : nil } }
    private var status: Status? { p?.status.flatMap { $0.until > m.date ? $0 : nil } }
    private var song: Live.Music.Track? { m.live?.music.tracks?.first { $0.nowPlaying } }
    private var headline: String {
        guard let p else { return "No connection" }
        return bed.map { "In bed since \(clock($0.at, in: p.place.tz))" } ?? status?.text ?? song.map { "Listening to \($0.track)" } ?? "No status"
    }
    private var steps: String? { p?.health?.steps.map { "\(number($0)) steps" } }

    var body: some View {
        Group {
            switch family {
            case .accessoryInline: Text(headline)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) { Text(headline).font(.headline).lineLimit(2); Text([p?.place.city, steps].compactMap { $0 }.joined(separator: ", ")).font(.caption) }.frame(maxWidth: .infinity, alignment: .leading)
            case .systemSmall: words(size: 19)
            default:
                HStack(spacing: 14) {
                    words(size: 21)
                    if m.loggedIn {
                        VStack(spacing: 8) {
                            if bed != nil { button("I'm up", "sun.max", GoodMorning()) } else { button("Good night", "moon", GoodNight()) }
                            if status != nil { button("Clear", "xmark", ClearStatus()) } else { button("Building", "hammer", SetStatus("Heads-down, building", .two)) }
                        }.frame(width: 118)
                    }
                }
            }
        }
        .containerBackground(for: .widget) { Color.panel }
    }

    private func words(size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("1618").type(12, 700, wide: true).foregroundStyle(Color.quiet)
            Text(headline).type(size, 650, wide: true).foregroundStyle(Color.ink).lineLimit(3).minimumScaleFactor(0.75).padding(.top, 5)
            Spacer(minLength: 4)
            if let p { Text([p.place.city, p.weather.map { "\(Int($0.tempC))°" }].compactMap { $0 }.joined(separator: ", ")) }
            if let steps { Text(steps) }
        }
        .type(13).foregroundStyle(Color.quiet).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func button(_ label: String, _ icon: String, _ intent: some AppIntent) -> some View {
        Button(intent: intent) {
            Label(label, systemImage: icon).type(14, 550).foregroundStyle(Color.ink).lineLimit(1)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.soft, in: .rect(cornerRadius: 12))
        }.buttonStyle(.plain)
    }
}

@main
struct Widgets: WidgetBundle { var body: some Widget { NowWidget() } }
