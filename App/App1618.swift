import BackgroundTasks
import SwiftUI

/// Step 1: a bare app that finds out what iOS will let the real one do.
/// Nothing here talks to the website.
@main
struct App1618: App {
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup { TestView() }
            .onChange(of: phase) { _, now in
                if now == .active { Log.shared.cameOnScreen() }
                if now == .background { Delegate.planRefresh() }
            }
    }
}

final class Delegate: NSObject, UIApplicationDelegate {
    static let refresh = "in.onkaryaglewad.app1618.refresh"

    func application(_ app: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        Log.shared.add(options?[.location] != nil ? "Started by iOS because you moved" : "Started")
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refresh, using: .main) { task in
            Self.planRefresh()
            let work = Task { @MainActor in
                Log.shared.add("Regular check-in ran")
                await Health.shared.read()
                task.setTaskCompleted(success: true)
            }
            task.expirationHandler = { work.cancel() }
        }
        Health.shared.watch()
        Place.shared.watch()
        return true
    }

    static func planRefresh() {
        let r = BGAppRefreshTaskRequest(identifier: refresh)
        r.earliestBeginDate = .now.addingTimeInterval(30 * 60)
        do { try BGTaskScheduler.shared.submit(r) } catch { Log.shared.add("Regular check-in refused. \(error.localizedDescription)") }
    }
}

/// When this copy of the app stops opening, read from the pass Apple signed it with.
let expires: Date? = {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
          let raw = try? Data(contentsOf: url),
          let a = raw.range(of: Data("<?xml".utf8)), let b = raw.range(of: Data("</plist>".utf8)),
          let plist = try? PropertyListSerialization.propertyList(from: raw[a.lowerBound..<b.upperBound], format: nil) as? [String: Any]
    else { return nil }
    return plist["ExpirationDate"] as? Date
}()
