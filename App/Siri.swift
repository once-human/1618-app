import AppIntents

/// Phrases Siri knows without any setup. iOS insists the app's name is in each one.
struct Phrases: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SetStatus(), phrases: ["Set my status in \(.applicationName)", "Update my status in \(.applicationName)"], shortTitle: "Set Status", systemImageName: "text.bubble")
        AppShortcut(intent: ClearStatus(), phrases: ["Clear my status in \(.applicationName)"], shortTitle: "Clear Status", systemImageName: "xmark.circle")
        AppShortcut(intent: GoodNight(), phrases: ["Good night \(.applicationName)", "Tell \(.applicationName) good night"], shortTitle: "Good Night", systemImageName: "moon")
        AppShortcut(intent: GoodMorning(), phrases: ["Good morning \(.applicationName)", "Tell \(.applicationName) good morning"], shortTitle: "Good Morning", systemImageName: "sun.max")
        AppShortcut(intent: SendNow(), phrases: ["Update \(.applicationName) now"], shortTitle: "Send Now", systemImageName: "arrow.up.circle")
    }
}

struct SendNow: AppIntent {
    static let title: LocalizedStringResource = "Send Health and Place Now"
    static let description = IntentDescription("Sends anything new from this phone to your site.")
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        guard Login.value != nil else { throw Site.Failure(status: 401, text: "Open 1618 and log in first.") }
        await Health.shared.sync(why: "asked")
        await Place.shared.flush()
        if let problem = Health.shared.problem ?? Place.shared.problem { throw Site.Failure(status: 0, text: problem) }
        return .result(dialog: "Your site is up to date.")
    }
}
