import SwiftUI

enum Tab: Hashable { case now, talk, posts, you, site }

struct RootView: View {
    @ObservedObject private var store = Store.shared
    @StateObject private var people = People()
    @Environment(\.scenePhase) private var phase
    @State private var tab = Tab.now
    @State private var chat: [Thread] = []

    var body: some View {
        Group {
            if store.loggedIn {
                TabView(selection: $tab) {
                    SwiftUI.Tab("Now", systemImage: "scope", value: Tab.now) { NowView(tab: $tab, chat: $chat) }
                    SwiftUI.Tab("Talk", systemImage: "bubble.left", value: Tab.talk) { TalkView(path: $chat) }.badge(store.data?.waiting.count ?? 0)
                    SwiftUI.Tab("Posts", systemImage: "music.note", value: Tab.posts) { PostsView() }
                    SwiftUI.Tab("You", systemImage: "person", value: Tab.you) { YouView() }
                    SwiftUI.Tab("Site", systemImage: "macwindow", value: Tab.site) { SiteView() }
                }
                .environmentObject(people)
            } else { LogInView() }
        }
        .tint(Color.ink)
        .overlay(alignment: .top) { ToastView() }
        .preferredColorScheme(store.theme == "light" ? .light : .dark)
        .task(id: "\(phase)\(store.loggedIn)") {
            guard phase == .active, store.loggedIn else { return }
            await withTaskGroup(of: Void.self) { g in
                g.addTask { await people.watch() }
                g.addTask { await Health.shared.sync(why: "opened"); await Place.shared.flush() }
                g.addTask { while !Task.isCancelled { await store.refresh(); try? await Task.sleep(for: .seconds(15)) } }
            }
        }
    }
}

private struct ToastView: View {
    @ObservedObject private var store = Store.shared
    var body: some View {
        ZStack {
            if let t = store.toast {
                Text(t.text).type(15, 500).multilineTextAlignment(.center)
                    .foregroundStyle(t.bad ? .white : Color.paper)
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .background(t.bad ? Color.bad : Color.ink, in: .rect(cornerRadius: 14))
                    .padding(.horizontal, 24).padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .onTapGesture { store.toast = nil }
                    .task(id: t.id) {
                        AccessibilityNotification.Announcement(t.text).post()
                        try? await Task.sleep(for: .seconds(t.bad ? 5 : 2.4))
                        if !Task.isCancelled { store.toast = nil }
                    }
            }
        }
        .animation(.snappy(duration: 0.25), value: store.toast)
    }
}

struct LogInView: View {
    @State private var key = ""
    @State private var wrong: String?
    @FocusState private var typing: Bool
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("1618").type(64, 700, wide: true)
                Text("Your site, from your phone.").type(19).foregroundStyle(Color.quiet).padding(.top, 2)
                VStack(alignment: .leading, spacing: 12) {
                    SecureField("Site key", text: $key, prompt: Text("Site key").foregroundStyle(Color.quiet))
                        .textContentType(.password).submitLabel(.go).focused($typing)
                        .field()
                        .onSubmit { Task { await go() } }
                    if let wrong { Text(wrong).type(15).foregroundStyle(Color.bad) }
                    Act("Log in", .primary, full: true, run: go).disabled(key.trimmed.isEmpty)
                }
                .padding(.top, 44)
                Text("The same key you use at onkaryaglewad.in/admin. It's used once to give this phone its own login, and isn't kept. You can disconnect the phone from the web admin, under Privacy.")
                    .quiet(14).lineSpacing(3).padding(.top, 18)
            }
            .padding(.horizontal, 24).padding(.top, 110)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.paper).foregroundStyle(Color.ink)
        #if DEBUG
        .onAppear { key = ProcessInfo.processInfo.environment["TESTKEY"] ?? "" } // tests against a local copy only
        #endif
    }
    private func go() async {
        guard !key.trimmed.isEmpty else { return }
        wrong = nil
        do { try await Store.shared.logIn(key: key.trimmed); key = "" } catch { wrong = error.localizedDescription }
    }
}
