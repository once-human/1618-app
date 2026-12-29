import Foundation
import Security

/// Talking to onkaryaglewad.in, as this phone.
enum Site {
    static let home = URL(string: "https://www.onkaryaglewad.in")!
    static var base: URL {
        #if DEBUG
        // Tests point the app at a copy of the site running on the Mac.
        if let other = ProcessInfo.processInfo.environment["SITE"].flatMap(URL.init(string:)) { return other }
        #endif
        return home
    }

    struct Failure: LocalizedError {
        let status: Int
        let text: String
        var errorDescription: String? { text }
        /// The site no longer knows this phone.
        var loggedOut: Bool { status == 401 }
    }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral // nothing about chats or visitors is left in a cache
        c.timeoutIntervalForRequest = 20
        c.httpAdditionalHeaders = ["User-Agent": "1618 iPhone app"]
        return URLSession(configuration: c)
    }()

    @discardableResult
    static func send(_ method: String = "GET", _ path: String, query: [String: String] = [:], body: [String: Any]? = nil, as login: String? = Login.value) async throws -> Data {
        var url = base.appending(path: path)
        if !query.isEmpty { url.append(queryItems: query.map { URLQueryItem(name: $0.key, value: $0.value) }) }
        var r = URLRequest(url: url)
        r.httpMethod = method
        if let login { r.setValue("Bearer \(login)", forHTTPHeaderField: "Authorization") }
        if let body {
            r.httpBody = try JSONSerialization.data(withJSONObject: body)
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: r) } catch let e as URLError where e.code != .cancelled {
            throw Failure(status: 0, text: "Couldn't reach the site. Check your connection.")
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let said = try? JSONDecoder().decode(Reply.self, from: data)
        guard (200..<300).contains(status), said?.ok != false else {
            throw Failure(status: status, text: said?.reason ?? (status == 401 ? "This phone was disconnected." : "The site answered with an error (\(status))."))
        }
        return data
    }

    /// Every change the admin makes is one small call.
    @discardableResult
    static func act(_ action: String, _ payload: [String: Any] = [:]) async throws -> Data {
        try await send("POST", "api/admin/do", body: payload.merging(["action": action]) { $1 })
    }

    static func get<T: Decodable>(_ type: T.Type, _ path: String, query: [String: String] = [:]) async throws -> T {
        try decoder.decode(type, from: await send("GET", path, query: query))
    }

    private struct Reply: Decodable { let ok: Bool?; let reason: String? }

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { d in
            let s = try d.singleValueContainer().decode(String.self)
            guard let date = (try? Date(s, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
                ?? (try? Date(s, strategy: .iso8601)) else {
                throw DecodingError.dataCorrupted(.init(codingPath: d.codingPath, debugDescription: "Not a date: \(s)"))
            }
            return date
        }
        return d
    }()
}

/// This phone's own login. The site key is traded for it once and never stored.
/// It's readable while the phone is locked, so background updates work, and it
/// never leaves this phone in a backup.
enum Login {
    private static var query: [CFString: Any] {
        var q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "1618", kSecAttrAccount: "login"]
        // Shared with the widget, so its buttons work.
        if let group = Bundle.main.object(forInfoDictionaryKey: "KeychainGroup") as? String, !group.hasPrefix(".") { q[kSecAttrAccessGroup] = group }
        return q
    }

    static var value: String? {
        var out: CFTypeRef?
        guard SecItemCopyMatching(query.merging([kSecReturnData: true]) { $1 } as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    @discardableResult
    static func save(_ new: String?) -> Bool {
        SecItemDelete(query as CFDictionary)
        guard let new else { return true }
        return SecItemAdd(query.merging([kSecValueData: Data(new.utf8), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]) { $1 } as CFDictionary, nil) == errSecSuccess
    }
}
