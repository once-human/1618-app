import SwiftUI
import WidgetKit

/// The admin's data: one fetch, repeated every 15 seconds while the app is on screen.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()
    @Published private(set) var loggedIn = Login.value != nil
    @Published private(set) var data: AdminState?
    @Published private(set) var fetchedAt: Date?
    @Published private(set) var failed: String?
    @Published var toast: Toast?
    @AppStorage("theme") var theme = "dark"

    struct Toast: Equatable { let id = UUID(); let text: String; let bad: Bool }
    func say(_ text: String, bad: Bool = false) { toast = Toast(text: text, bad: bad) }

    func logIn(key: String) async throws {
        struct Got: Decodable { let login: String }
        let raw = try await Site.send("POST", "api/admin/phone", body: ["key": key, "name": UIDevice.current.model + ", " + UIDevice.current.systemName + " " + UIDevice.current.systemVersion], as: nil)
        guard Login.save(try JSONDecoder().decode(Got.self, from: raw).login) else { throw Site.Failure(status: 0, text: "Couldn't save the login on this phone.") }
        Health.shared.forget()
        Place.shared.forget()
        loggedIn = true
        await refresh()
        WidgetCenter.shared.reloadAllTimelines()
        Place.shared.start()
        await Health.shared.sync(why: "logged in")
    }

    func logOut() async {
        // Out on the phone either way; if the site can't be told, its list still shows the phone.
        _ = try? await Site.send("DELETE", "api/admin/phone")
        dropLogin()
    }

    private func dropLogin() {
        Login.save(nil)
        data = nil
        loggedIn = false
        theme = "dark"
        Health.shared.forget()
        Place.shared.forget()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func refresh() async {
        guard loggedIn else { return }
        do {
            let new = try await Site.get(AdminState.self, "api/admin/state")
            data = new
            fetchedAt = .now
            failed = nil
            if let t = new.theme, t != theme { theme = t }
        } catch let e as Site.Failure where e.loggedOut {
            dropLogin()
            say("This phone was disconnected. Log in again.", bad: true)
        } catch is CancellationError {
        } catch {
            failed = (error as? Site.Failure)?.text ?? "The site sent something this version doesn't understand."
            #if DEBUG
            print("refresh:", error)
            #endif
        }
    }

    /// Do something, say so, and show the result. False if it didn't work.
    @discardableResult
    func act(_ action: String, _ payload: [String: Any] = [:], done: String? = nil) async -> Bool {
        do {
            try await Site.act(action, payload)
            if let done { say(done) }
            await refresh()
            if ["status", "clearStatus", "bed", "wake", "place"].contains(action) { WidgetCenter.shared.reloadAllTimelines() }
            return true
        } catch let e as Site.Failure where e.loggedOut {
            await refresh()
            return false
        } catch {
            say(error.localizedDescription, bad: true)
            return false
        }
    }
}
