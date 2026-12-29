import SwiftUI

struct TalkView: View {
    @Binding var path: [Thread]
    @ObservedObject private var store = Store.shared
    enum Show: String, CaseIterable { case all = "All", new = "New", blocked = "Blocked" }
    @State private var show = Show.all
    @State private var search = ""

    private var threads: [Thread] {
        (store.data?.talk.threads ?? []).filter { show == .all || (show == .new ? $0.isNew : $0.blocked) }
            .filter { t in search.isEmpty || [t.name, t.city, t.last?.text].compactMap { $0 }.contains { $0.localizedCaseInsensitiveContains(search) } }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Screen(title: "Talk") {
                if let d = store.data {
                    HStack(spacing: 8) { ForEach(Show.allCases, id: \.self) { s in Chip(s == .new && !d.waiting.isEmpty ? "New \(d.waiting.count)" : s.rawValue, on: show == s) { show = s } } }
                    if d.talk.threads.count > 5 { TextField("Search", text: $search, prompt: Text("Search").foregroundStyle(Color.quiet)).field() }
                    Panel(nil) {
                        if threads.isEmpty { Nothing(d.talk.threads.isEmpty ? "No chats yet." : "Nothing matches.") } else {
                            Rows(threads) { t in NavigationLink(value: t) { ThreadRow(t: t) }.buttonStyle(Press()) }
                        }
                    }
                }
            }
            .navigationDestination(for: Thread.self) { ChatView(id: $0.id, first: $0, path: $path) }
        }
    }
}

struct ThreadRow: View {
    let t: Thread
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                if t.isNew { Dot(tone: .signal) }
                Text(t.who).type(16, t.isNew ? 650 : 500).lineLimit(1)
                if t.blocked { Text("blocked").type(13).foregroundStyle(Color.bad) }
                Spacer()
                Text(ago(t.lastAt)).quiet()
            }
            if let l = t.last { Text((l.side == "me" ? "You: " : "") + l.text.replacing(/\s+/, with: " ")).type(15).lineLimit(2) }
            Text("\(flag(t.country)) \(t.city ?? "Somewhere"), \(count(t.count, "message"))").quiet()
        }
        .frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading).contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityHint(t.isNew ? "Waiting on you" : "")
    }
}

struct ChatView: View {
    let id: String
    let first: Thread
    @Binding var path: [Thread]
    @ObservedObject private var store = Store.shared
    @Environment(\.scenePhase) private var phase
    @State private var messages: [Message]?
    @State private var problem: String?
    @State private var text = ""
    @State private var sending = false
    @State private var asking: Ask?
    private enum Ask { case block, delete }
    private var t: Thread { store.data?.talk.threads.first { $0.id == id } ?? first }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                about
                if let messages { ForEach(messages) { Bubble(m: $0) } } else if let problem { Nothing(problem) } else { ProgressView().tint(Color.quiet).padding(40) }
            }
            .padding(16)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.paper).foregroundStyle(Color.ink)
        .safeAreaInset(edge: .bottom) { reply }
        .navigationTitle(t.who).navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            Menu("More", systemImage: "ellipsis") {
                Button("Mark as unread", systemImage: "circle.fill") { Task { if await store.act("unread", ["thread": id], done: "Marked as unread") { path = [] } } }
                if t.blocked { Button("Unblock", systemImage: "hand.raised.slash") { Task { await store.act("unblock", ["thread": id], done: "Unblocked") } } }
                else { Button("Block", systemImage: "hand.raised", role: .destructive) { asking = .block } }
                Button("Delete chat", systemImage: "trash", role: .destructive) { asking = .delete }
            }
        }
        .alert("Block \(t.who)?", isPresented: .init(get: { asking == .block }, set: { if !$0 { asking = nil } })) {
            Button("Block", role: .destructive) { Task { await store.act("block", ["thread": id], done: "Blocked, with their network") } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Nobody on their network can write to you until you unblock them.") }
        .alert("Delete this chat?", isPresented: .init(get: { asking == .delete }, set: { if !$0 { asking = nil } })) {
            Button("Delete", role: .destructive) { Task { if await store.act("deleteThread", ["thread": id], done: "Chat deleted") { path = [] } } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It's gone from the site for both of you. Your copies on Telegram stay.") }
        .task(id: phase) { while phase == .active, !Task.isCancelled { await load(); try? await Task.sleep(for: .seconds(4)) } }
    }

    private var about: some View {
        VStack(spacing: 2) {
            Text("\(flag(t.country)) \(town(t.city, t.country))")
            Text("Started \(when(t.createdAt))" + (t.via == "terminal" ? " from a terminal" : t.page.map { " on \($0 == "/" ? "the home page" : $0)" } ?? ""))
            if let d = t.device { Text(d + (t.siblings > 0 ? ", \(count(t.siblings, "other chat")) from this network" : "")) }
        }
        .quiet().multilineTextAlignment(.center).padding(.bottom, 14)
    }

    private var reply: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Reply", text: $text, prompt: Text(t.blocked ? "Blocked, but you can reply" : "Reply").foregroundStyle(Color.quiet), axis: .vertical)
                .lineLimit(1...6).field()
                .onChange(of: text) { if text.count > 2000 { text = String(text.prefix(2000)) } }
            Button { Task { await send() } } label: {
                Group { if sending { ProgressView().tint(.white) } else { Image(systemName: "arrow.up").font(.system(size: 18, weight: .semibold)) } }
                    .foregroundStyle(.white).frame(width: 46, height: 46).background(Color.signal, in: .circle)
            }
            .buttonStyle(Press()).disabled(text.trimmed.isEmpty || sending).opacity(text.trimmed.isEmpty ? 0.4 : 1)
            .accessibilityLabel("Send reply")
        }
        .padding(.horizontal, 12).padding(.vertical, 8).background(Color.paper)
    }

    private func load() async {
        struct Got: Decodable { let ok: Bool, messages: [Message]? }
        do {
            let new = try await Site.get(Got.self, "api/admin/thread", query: ["id": id]).messages ?? []
            if new != messages { withAnimation(messages == nil ? nil : .snappy) { messages = new } }
            // Looking at it is reading it.
            if let last = new.last(where: { !$0.mine }), t.readAt.map({ $0 < last.at }) ?? true { await store.act("read", ["thread": id]) }
        } catch is CancellationError {} catch { if messages == nil, !Task.isCancelled { problem = error.localizedDescription } }
    }

    private func send() async {
        let words = text.trimmed
        guard !words.isEmpty, !sending else { return }
        sending = true
        // The text stays in the box until the site has it.
        if await store.act("reply", ["thread": id, "text": words]) { text = ""; await load() }
        sending = false
    }
}

private struct Bubble: View {
    let m: Message
    /// Visitors' words are shown as plain text; only web links become tappable.
    private var words: AttributedString {
        var a = AttributedString(m.text)
        let all = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue).matches(in: m.text, range: NSRange(m.text.startIndex..., in: m.text))
        for hit in all ?? [] {
            guard let url = hit.url, ["http", "https"].contains(url.scheme), let r = Range(hit.range, in: m.text), let ar = Range(r, in: a) else { continue }
            a[ar].link = url
            a[ar].underlineStyle = .single
            a[ar].foregroundColor = m.mine ? .paper : .ink
        }
        return a
    }
    var body: some View {
        VStack(alignment: m.mine ? .trailing : .leading, spacing: 3) {
            Text(words).type(16).textSelection(.enabled)
                .foregroundStyle(m.mine ? Color.paper : Color.ink)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(m.mine ? Color.ink : Color.soft, in: .rect(cornerRadii: .init(topLeading: 18, bottomLeading: m.mine ? 18 : 5, bottomTrailing: m.mine ? 5 : 18, topTrailing: 18)))
            Text(when(m.at)).quiet(12).padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
        .padding(m.mine ? .leading : .trailing, 48)
    }
}
