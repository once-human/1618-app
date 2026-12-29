import AVFoundation
import SwiftUI

struct PostsView: View {
    @ObservedObject private var store = Store.shared
    @StateObject private var player = Player()
    @State private var songs = true
    @State private var hidden = false
    @State private var deleting: Post?

    var body: some View {
        Screen(title: "Posts") {
            if let d = store.data {
                let all = d.posts.filter { $0.isSong == songs }, list = all.filter { $0.hidden == hidden }
                HStack(spacing: 8) {
                    Chip("Songs \(d.posts.filter { $0.isSong && !$0.hidden }.count)", on: songs) { songs = true }
                    Chip("Guestbook \(d.posts.filter { !$0.isSong && !$0.hidden }.count)", on: !songs) { songs = false }
                    Spacer()
                    let n = all.filter(\.hidden).count
                    if n > 0 || hidden { Chip("Hidden \(n)", on: hidden) { hidden.toggle() } }
                }
                Panel(nil) {
                    if list.isEmpty { Nothing(hidden ? "Nothing hidden." : all.isEmpty ? (songs ? "Nobody's sent a song yet." : "The guestbook is empty.") : "Everything here is hidden from the site.") } else { Rows(list) { row($0) } }
                }
                if songs, !all.isEmpty { Text("You've played \(all.filter { ($0.played?.count ?? 0) > 0 }.count) of \(count(all.count, "song")) people sent.").quiet(14) }
            }
        }
        .onDisappear { player.stop() }
        .alert("Delete this for good?", isPresented: .init(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { p in
            Button("Delete", role: .destructive) { Task { await store.act("post", ["id": p.id.value, "op": "delete"], done: "Deleted") } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Hiding takes it off the site but lets you bring it back.") }
    }

    private func row(_ p: Post) -> some View {
        HStack(alignment: .top, spacing: 12) {
            if p.isSong { art(p) }
            VStack(alignment: .leading, spacing: 3) {
                if p.isSong { (Text(p.song?.track ?? "A song").fontWeight(.semibold) + Text(p.song?.artist.map { "  \($0)" } ?? "").foregroundColor(.quiet)).type(16, 550) }
                if let m = p.message { Text(p.isSong ? "“\(m)”" : m).type(16) }
                Text("\(p.name ?? "No name"), \(ago(p.at))" + (p.isSong ? (p.played.map { $0.count > 0 ? ", played \($0.count)×" : ", not played yet" } ?? ", not played yet") : "")).quiet()
            }
            Spacer(minLength: 0)
            Menu {
                if let l = p.song?.link.flatMap(URL.init(string:)), l.scheme == "https" { Link(destination: l) { Label("Open in Apple Music", systemImage: "arrow.up.right") } }
                if p.hidden { Button("Show on the site", systemImage: "eye") { Task { await store.act("post", ["id": p.id.value, "op": "show"], done: "Back on the site") } } }
                else { Button("Hide from the site", systemImage: "eye.slash") { Task { await store.act("post", ["id": p.id.value, "op": "hide"], done: "Hidden from the site") } } }
                Button("Delete", systemImage: "trash", role: .destructive) { deleting = p }
            } label: { Image(systemName: "ellipsis").foregroundStyle(Color.quiet).frame(width: 40, height: 40).contentShape(.rect) }
            .accessibilityLabel("Actions for \(p.song?.track ?? p.message ?? "this")")
        }
    }

    private func art(_ p: Post) -> some View {
        let clip = p.song?.preview.flatMap(URL.init(string:))
        return Button { if let clip { player.toggle(clip) } } label: {
            AsyncImage(url: p.song?.art.flatMap { URL(string: $0.replacingOccurrences(of: "96x96", with: "160x160")) }) { $0.resizable().scaledToFill() } placeholder: { Color.soft.overlay { Image(systemName: "music.note").foregroundStyle(Color.quiet) } }
                .frame(width: 56, height: 56)
                .overlay { if let clip { ZStack { Color.black.opacity(0.35); Image(systemName: player.on == clip ? "pause.fill" : "play.fill").foregroundStyle(.white) } } }
                .clipShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(Press()).disabled(clip == nil)
        .accessibilityLabel(player.on == clip && clip != nil ? "Pause preview" : "Play preview")
    }
}

/// One 30-second preview at a time.
@MainActor
final class Player: ObservableObject {
    @Published private(set) var on: URL?
    private var player: AVPlayer?
    private var end: NSObjectProtocol?
    func toggle(_ url: URL) {
        if on == url { return stop() }
        stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        let p = AVPlayer(url: url)
        end = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: p.currentItem, queue: .main) { [weak self] _ in Task { @MainActor in self?.stop() } }
        p.play()
        player = p
        on = url
    }
    func stop() {
        guard on != nil else { return }
        player?.pause()
        player = nil
        if let end { NotificationCenter.default.removeObserver(end) }
        on = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) // my own music carries on
    }
}
