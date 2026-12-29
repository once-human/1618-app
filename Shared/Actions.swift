import AppIntents
import WidgetKit

/// Things Siri, Shortcuts, the Action button and the widget can do.
/// A failure is spoken or shown, never swallowed: a good night that didn't arrive should say so.
struct SetStatus: AppIntent {
    static let title: LocalizedStringResource = "Set My Status"
    static let description = IntentDescription("Shows what you're up to at the top of your site.")

    @Parameter(title: "Status", requestValueDialog: "What are you up to?") var text: String
    @Parameter(title: "For", default: .four) var lasting: LastingChoice

    static var parameterSummary: some ParameterSummary { Summary("Say \(\.$text) for \(\.$lasting)") }
    init() {}
    init(_ text: String, _ lasting: LastingChoice) { self.text = text; self.lasting = lasting }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await change("status", ["text": text, "minutes": lasting.lasting.minutes])
        return .result(dialog: "Your site says “\(text)”.")
    }
}

enum LastingChoice: String, AppEnum {
    case half, one, two, four, tonight, tomorrow
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "How Long"
    static let caseDisplayRepresentations: [LastingChoice: DisplayRepresentation] = [
        .half: "30 minutes", .one: "1 hour", .two: "2 hours", .four: "4 hours", .tonight: "until tonight", .tomorrow: "until tomorrow",
    ]
    var lasting: Lasting {
        switch self {
        case .half: .half
        case .one: .one
        case .two: .two
        case .four: .four
        case .tonight: .tonight
        case .tomorrow: .tomorrow
        }
    }
}

struct ClearStatus: AppIntent {
    static let title: LocalizedStringResource = "Clear My Status"
    static let description = IntentDescription("Takes your status off your site.")
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await change("clearStatus")
        return .result(dialog: "Status cleared.")
    }
}

struct GoodNight: AppIntent {
    static let title: LocalizedStringResource = "Good Night"
    static let description = IntentDescription("Tells your site you've gone to bed.")
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await signedIn()
        try await Site.send("POST", "api/bedtime")
        WidgetCenter.shared.reloadAllTimelines()
        let line = ["Good night, Onkar.", "Good night. Sleep well.", "Sweet dreams.", "Sleep well, Onkar.", "Good night."].randomElement()!
        return .result(dialog: "\(line)")
    }
}

struct GoodMorning: AppIntent {
    static let title: LocalizedStringResource = "Good Morning"
    static let description = IntentDescription("Tells your site you're up.")
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await signedIn()
        try await Site.send("DELETE", "api/bedtime")
        WidgetCenter.shared.reloadAllTimelines()
        let line = ["Good morning, Onkar.", "Good morning. Let's go.", "Morning, Onkar.", "Good morning. Hope you slept well.", "Rise and shine."].randomElement()!
        return .result(dialog: "\(line)")
    }
}

private func signedIn() async throws {
    if Login.value == nil { throw Site.Failure(status: 401, text: "Open 1618 and log in first.") }
}

private func change(_ action: String, _ payload: [String: Any] = [:]) async throws {
    try await signedIn()
    try await Site.act(action, payload)
    WidgetCenter.shared.reloadAllTimelines()
}

extension Site.Failure: CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "\(text)" }
}
