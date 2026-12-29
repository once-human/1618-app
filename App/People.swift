import Foundation

/// Who's on the site this second. It listens to the same live channel the site's
/// pages join, without joining it, so I'm never counted.
@MainActor
final class People: ObservableObject {
    struct Person: Identifiable { let id: String, city: String?, country: String?, pages: [String], tabs: Int }
    @Published private(set) var here: [Person]?

    // Public by design: every visitor's browser gets these.
    private static let feed = URL(string: "wss://dceiyqtvejyxzpvmcnuj.supabase.co/realtime/v1/websocket?apikey=sb_publishable_LHJMR1AVPMeQe6U9SeJqug_4ZYHUWsz&vsn=1.0.0")!
    private var metas: [String: [String: [String: Any]]] = [:] // person -> tab -> what it said

    /// Runs until cancelled, reconnecting as needed.
    func watch() async {
        var wait = 1.0
        while !Task.isCancelled {
            let socket = URLSession.shared.webSocketTask(with: Self.feed)
            socket.resume()
            let beat = Task {
                while !Task.isCancelled { try await Task.sleep(for: .seconds(25)); try await Self.send(socket, "phoenix", "heartbeat", [:]) }
            }
            do {
                try await Self.send(socket, "realtime:here", "phx_join", ["config": ["broadcast": ["self": false], "presence": ["key": "", "enabled": true], "postgres_changes": []] as [String: Any]])
                try await withTaskCancellationHandler {
                    while true { if case .string(let s) = try await socket.receive() { take(s); wait = 1 } }
                } onCancel: { socket.cancel(with: .goingAway, reason: nil) }
            } catch {}
            beat.cancel()
            socket.cancel()
            here = nil // no connection, no number
            metas = [:]
            try? await Task.sleep(for: .seconds(wait))
            wait = min(wait * 2, 30)
        }
    }

    private static func send(_ s: URLSessionWebSocketTask, _ topic: String, _ event: String, _ payload: [String: Any]) async throws {
        let d = try JSONSerialization.data(withJSONObject: ["topic": topic, "event": event, "payload": payload, "ref": "1", "join_ref": "1"])
        try await s.send(.string(String(decoding: d, as: UTF8.self)))
    }

    private func take(_ s: String) {
        guard let m = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any], let payload = m["payload"] as? [String: Any] else { return }
        func tabs(_ v: Any?) -> [(String, [String: Any])] {
            ((v as? [String: Any])?["metas"] as? [[String: Any]] ?? []).compactMap { t in (t["phx_ref"] as? String).map { ($0, t) } }
        }
        switch m["event"] as? String {
        case "presence_state":
            metas = payload.mapValues { Dictionary(tabs($0)) { $1 } }
        case "presence_diff":
            for (who, v) in payload["joins"] as? [String: Any] ?? [:] { for (ref, t) in tabs(v) { metas[who, default: [:]][ref] = t } }
            for (who, v) in payload["leaves"] as? [String: Any] ?? [:] { for (ref, _) in tabs(v) { metas[who]?[ref] = nil } }
        default: return
        }
        metas = metas.filter { !$0.value.isEmpty }
        here = metas.map { who, t in
            Person(id: who, city: t.values.compactMap { $0["c"] as? String }.first, country: t.values.compactMap { $0["cc"] as? String }.first,
                   pages: Set(t.values.compactMap { $0["p"] as? String }).sorted(), tabs: t.count)
        }.sorted { ($0.city ?? "~", $0.id) < ($1.city ?? "~", $1.id) }
    }
}
