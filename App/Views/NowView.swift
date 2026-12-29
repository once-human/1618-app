import SwiftUI

struct NowView: View {
    @Binding var tab: Tab
    @Binding var chat: [Thread]
    @ObservedObject private var store = Store.shared
    @EnvironmentObject private var people: People

    var body: some View {
        Screen(title: "Right now") {
            if let d = store.data {
                sentence(d)
                if !d.waiting.isEmpty {
                    Panel("Waiting on you") {
                        Rows(Array(d.waiting.prefix(3))) { t in
                            Button { chat = [t]; tab = .talk } label: { ThreadRow(t: t) }.buttonStyle(Press())
                        }
                    }
                }
                Panel("How the site shows you") { Button("Change") { tab = .you } } content: { shown(d) }
                Panel("On the site", people.here?.isEmpty == false ? "Live. You're not counted." : "") { here }
                Panel("Visitors this month", "\(number(d.visitors.total)) all time") { visitors(d.visitors) }
                Panel("Sources") { Button("Details") { tab = .site } } content: {
                    let broken = d.sources.checks.filter { $0.ok == false }
                    if broken.isEmpty {
                        HStack(spacing: 8) { Dot(tone: .good); Text("Everything is answering.") }.type(15)
                    } else {
                        ForEach(broken, id: \.name) { c in
                            HStack(alignment: .firstTextBaseline, spacing: 8) { Dot(tone: .bad); Text("\(c.name) isn't answering.") + Text(c.detail.map { " \($0)" } ?? "").foregroundColor(.quiet) }.type(15)
                        }
                    }
                }
            }
        }
    }

    private func sentence(_ d: AdminState) -> some View {
        let n = people.here?.count
        let here = n.map { $0 == 0 ? "Nobody's on the site." : "\(count($0, "person is", "people are")) on the site." } ?? "Checking who's here."
        let w = d.waiting.count
        return (Text(here + " ") + (w > 0 ? Text("\(count(w, "chat is", "chats are")) waiting on you.").foregroundColor(.signal) : Text("Nobody's waiting on you.").foregroundColor(.quiet)))
            .type(25, 600, wide: true).lineSpacing(1).padding(.bottom, 6)
            .contentTransition(.numericText())
            .animation(.snappy, value: n)
    }

    private func shown(_ d: AdminState) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            row("Status", d.bedtime.shown.map { ("Went to bed at \(clock($0.at, in: d.place.tz))", "for \(left(until: $0.until)) more") } ?? d.status.map { ("“\($0.text)”", "for \(left(until: $0.until)) more") }, none: "None. The site works it out.")
            row("Place", (d.place.city, [d.weather.map { "\(Int($0.tempC))°, \($0.label.lowercased())" }, d.place.held != nil ? "held" : nil].compactMap { $0 }.joined(separator: ", ")))
            row("Music", d.music?.first.map { ($0.track, "\($0.artist)\($0.nowPlaying == true ? ", playing" : ", \(ago($0.at))")") }, none: "Nothing from Last.fm")
            row("Code", d.github.map { ($0.repo, ago($0.at)) }, none: "No public pushes lately")
            row("Steps", d.today.flatMap { t in t.steps.map { (number($0), "sent \(ago(t.at))") } }, none: "Nothing from this phone today")
        }
    }

    private func row(_ k: String, _ v: (String, String)?, none: String = "") -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(k).foregroundStyle(Color.quiet).frame(width: 58, alignment: .leading)
            if let v { Text(v.0) + Text(v.1.isEmpty ? "" : "  \(v.1)").foregroundColor(.quiet) } else { Text(none).foregroundStyle(Color.quiet) }
        }
        .type(15).accessibilityElement(children: .combine)
    }

    @ViewBuilder private var here: some View {
        if let all = people.here {
            if all.isEmpty { Nothing("Nobody right now.") } else {
                Rows(all) { p in
                    HStack(spacing: 11) {
                        Dot(tone: .good)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(flag(p.country)) \(town(p.city, p.country))").type(15, 500)
                            Text((p.pages.isEmpty ? "Page not known yet" : p.pages.map { $0 == "/" ? "home" : $0 }.joined(separator: ", ")) + (p.tabs > 1 ? ", \(p.tabs) tabs" : "")).quiet()
                        }
                    }
                }
            }
        } else { Nothing("Connecting…") }
    }

    @ViewBuilder private func visitors(_ v: AdminState.Visitors) -> some View {
        WorldMap(spots: v.places)
        if v.places.isEmpty { Nothing("No visitors yet this month.") } else {
            Rows(Array(v.places.prefix(8).enumerated()), id: \.offset) { _, p in
                HStack {
                    Text("\(flag(p.country)) \(p.city == nil ? "Town not known" : town(p.city, p.country))").lineLimit(1)
                    Spacer()
                    Text(number(p.n)).foregroundStyle(Color.quiet).monospacedDigit()
                }.type(15)
            }
            if v.places.count > 8 { Text("and \(count(v.places.count - 8, "more place"))").quiet() }
        }
    }
}

/// Dots of land from the site's own map, with this month's towns on top.
struct WorldMap: View {
    let spots: [AdminState.Visitors.Spot]
    private static let step = 2.0, top = 74.0
    private static let rows: [[Bool]] = {
        let a = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        return land.map { row in row.flatMap { c -> [Bool] in let n = a.firstIndex(of: c)!; return (0..<6).map { n >> (5 - $0) & 1 == 1 } } }
    }()
    var body: some View {
        Canvas { g, size in
            let cell = size.width / 180
            var dots = Path()
            for (y, row) in Self.rows.enumerated() { for x in 0..<180 where row[x] {
                dots.addEllipse(in: CGRect(x: (Double(x) + 0.28) * cell, y: (Double(y) + 0.28) * cell, width: cell * 0.44, height: cell * 0.44))
            } }
            g.fill(dots, with: .color(.quiet.opacity(0.55)))
            let most = Double(spots.map(\.n).max() ?? 1)
            for s in spots {
                guard let lat = s.lat, let lon = s.lon else { continue }
                let r = (1.1 + Double(s.n) / most * 1.7) * cell
                let c = CGPoint(x: (lon + 180) / Self.step * cell, y: (Self.top - lat) / Self.step * cell)
                g.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(.ink))
            }
        }
        .aspectRatio(180.0 / Double(Self.rows.count), contentMode: .fit)
        .accessibilityLabel("Map of where this month's visitors came from")
    }
}
