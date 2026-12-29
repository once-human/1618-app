import Foundation
import UIKit

/// What happened and when, kept on the phone. It never holds health numbers or
/// places, only whether each step worked, so it's safe to copy to the Mac.
@MainActor
final class Log: ObservableObject {
    static let shared = Log()

    struct Entry: Codable, Identifiable {
        var id = UUID()
        let at: Date
        let what: String
        /// The app wasn't on screen: iOS woke it by itself.
        var background: Bool
        let locked: Bool
    }

    @Published private(set) var entries: [Entry] = []
    private let launched = Date.now
    private var settled = false
    private let file = URL.documentsDirectory.appending(path: "log.json")

    private init() {
        if let data = try? Data(contentsOf: file), let old = try? JSONDecoder().decode([Entry].self, from: data) { entries = old }
    }

    func add(_ what: String) {
        let app = UIApplication.shared
        entries.insert(Entry(at: .now, what: what, background: app.applicationState == .background, locked: !app.isProtectedDataAvailable), at: 0)
        entries = Array(entries.prefix(500))
        save()
    }

    /// iOS says "background" for the first moment of every launch, even when you
    /// tapped the icon. If the app comes on screen right away, you opened it.
    func cameOnScreen() {
        if !settled, Date.now.timeIntervalSince(launched) < 10 {
            for i in entries.indices where entries[i].at >= launched { entries[i].background = false }
        }
        settled = true
        add("On screen")
    }

    private func save() {
        // Writable while the phone is locked, once it's been unlocked since starting up.
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}
