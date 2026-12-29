import SafariServices
import SwiftUI

struct SiteView: View {
    @ObservedObject private var store = Store.shared
    @State private var desk: Desk?
    @State private var web: URL?
    @State private var asking = false
    @State private var allSources = false

    var body: some View {
        Screen(title: "The site") {
            if let d = store.data {
                HStack(spacing: 8) {
                    Act("Open the site", icon: "arrow.up.right", .plain, full: true) { web = Site.home }
                    Act("Visitor log", icon: "arrow.up.right", .plain, full: true) { web = URL(string: "\(Site.home)/admin#privacy") }
                }
                Panel("Computer", desk.map { d in d.online ? "Online" : d.lastSeen.map { "Last seen \(ago($0))" } ?? "" } ?? "") {
                    Text(desk.map { $0.online ? $0.doing?.label ?? "At the computer" : "Not reporting right now." } ?? "Checking…").type(15)
                }
                .task { desk = try? await Site.get(Desk.self, "api/desk") }
                Panel("Live sources", "Checked \(ago(d.sources.checkedAt))") {
                    let down = d.sources.checks.filter { $0.ok == false }, up = d.sources.checks.filter { $0.ok == true }.count
                    Button { withAnimation(.snappy(duration: 0.25)) { allSources.toggle() } } label: {
                        HStack(spacing: 9) {
                            Dot(tone: down.isEmpty ? .good : .bad)
                            Text(down.isEmpty ? "All \(up) are answering" : "\(down.map(\.name).joined(separator: ", ")) \(down.count == 1 ? "isn't" : "aren't") answering").type(15, 500).multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.quiet).rotationEffect(.degrees(allSources ? 180 : 0))
                        }.frame(minHeight: 32).contentShape(.rect)
                    }.buttonStyle(Press()).accessibilityHint(allSources ? "Hides the list" : "Shows every source")
                    if allSources { Rule() }
                    if allSources { Rows(d.sources.checks, id: \.name) { c in
                        HStack(alignment: .firstTextBaseline, spacing: 9) {
                            Dot(tone: c.ok == true ? .good : c.ok == false ? .bad : .off)
                            VStack(alignment: .leading, spacing: 1) { Text(c.name).type(15, 500); if let x = c.detail { Text(x).quiet().lineLimit(2) } }
                        }.accessibilityElement(children: .combine).accessibilityValue(c.ok == true ? "Answering" : c.ok == false ? "Not answering" : "Off")
                    } }
                }
                if let s = d.store {
                    Panel("History", "Synced \(ago(s.lastSync))") {
                        Text("\(count(s.plays, "play"))\(s.first.map { " since \($0)" } ?? ""), \(count(s.pins, "pin")), \(count(s.events, "push or workout", "pushes and workouts")).").type(15)
                        Act("Sync now", icon: "arrow.clockwise", .plain) { await store.act("sync", done: "Synced") }
                    }
                }
                Panel("Telegram") {
                    if let o = d.talk.telegram.owner {
                        Text("Connected\(o.name.map { " to \($0)" } ?? ""). New chats arrive there.").type(15)
                        Act("Send a test", icon: "paperplane", .plain) { await store.act("telegramTest", done: "Sent. Check Telegram") }
                    } else { Text("Not connected. Set it up in the web admin.").type(15).foregroundStyle(Color.quiet) }
                }
                Panel("Logins") {
                    if let phones = d.phones, !phones.isEmpty {
                        Rows(phones) { p in VStack(alignment: .leading, spacing: 2) { Text(p.name).type(15, 500); Text("Connected \(when(p.at)), last seen \(ago(p.seenAt))").quiet() } }
                    }
                    if !d.logins.isEmpty {
                        Rule()
                        Rows(Array(d.logins.prefix(4)), id: \.at) { l in HStack { Text("\(l.device), \(flag(l.country)) \(l.city ?? "somewhere")").lineLimit(1); Spacer(); Text(when(l.at)).foregroundStyle(Color.quiet) }.type(14) }
                    }
                }
                Panel("This app") {
                    HStack {
                        Text("Appearance").type(16)
                        Spacer()
                        Picker("Appearance", selection: .init(get: { store.theme }, set: { t in store.theme = t; Task { await store.act("theme", ["theme": t]) } })) { Text("Dark").tag("dark"); Text("Light").tag("light") }.pickerStyle(.segmented).frame(width: 150)
                    }
                    if let e = expires {
                        Rule()
                        HStack { Text("Works until").type(16); Spacer(); Text(when(e)).type(16).foregroundStyle(e.timeIntervalSinceNow < 2 * 86400 ? Color.signal : .quiet) }
                        Text("Your Mac renews it by itself when both are on the same Wi-Fi.").quiet()
                    }
                    Rule()
                    Act("Log out on this phone", .danger, full: true) { asking = true }
                }
            }
        }
        .sheet(item: $web) { Safari(url: $0).ignoresSafeArea() }
        .alert("Log out on this phone?", isPresented: $asking) {
            Button("Log out", role: .destructive) { Task { await store.logOut() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It stops sending health and your town. You'll need the site key to log in again.") }
    }
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

private struct Safari: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
    func updateUIViewController(_: SFSafariViewController, context: Context) {}
}
