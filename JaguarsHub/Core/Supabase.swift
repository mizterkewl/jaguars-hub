import Foundation

struct SupabaseError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

/// Someone tried to create an account with an email that already has one.
struct AccountExistsError: LocalizedError {
    var errorDescription: String? { "This email already has an account. Sign in with its password, or ask Coach Steve for help." }
}

struct Session: Codable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Double
    var userID: String
    var email: String
}

/// Small Supabase client: password auth, PostgREST tables, RPC functions and Storage.
/// Same project and public (anon) key the previous Mac app used.
actor Supabase {
    static let url = URL(string: "https://jvbttyrrtjshejpdjjtl.supabase.co")!
    static let anonKey = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imp2YnR0eXJydGpzaGVqcGRqanRsIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY2ODY5MTIsImV4cCI6MjExMjI2MjkxMn0.SJ1mrcb7nhDfSJYUC0KasyaREKeIjl42Hnc85--CK_s"
    static let bucket = "hub-media"
    static let shared = Supabase()

    private(set) var session: Session?
    private let sessionURL = AppPaths.dir.appendingPathComponent("session.json")
    private let http: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 30
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    init() {
        if let d = try? Data(contentsOf: AppPaths.dir.appendingPathComponent("session.json")) {
            session = try? JSONDecoder().decode(Session.self, from: d)
        } else if let s = Self.legacySession() {
            // Carry the sign-in over from the previous Mac app so nobody has to sign in again.
            session = s
            if let d = try? JSONEncoder().encode(s) {
                let url = AppPaths.dir.appendingPathComponent("session.json")
                try? d.write(to: url, options: .atomic)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            }
        }
    }

    private static func legacySession() -> Session? {
        guard let d = try? Data(contentsOf: AppPaths.legacy.appendingPathComponent("session.json")),
              let kv = try? JSONSerialization.jsonObject(with: d) as? [String: String],
              let raw = kv["sb-jvbttyrrtjshejpdjjtl-auth-token"]?.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let at = o["access_token"] as? String, let rt = o["refresh_token"] as? String,
              let user = o["user"] as? [String: Any], let uid = user["id"] as? String else { return nil }
        return Session(accessToken: at, refreshToken: rt, expiresAt: (o["expires_at"] as? Double) ?? 0,
                       userID: uid, email: user["email"] as? String ?? "")
    }

    var userID: String? { session?.userID }
    var hasSession: Bool { session != nil }
    var accessToken: String? { session?.accessToken }

    private func persist() {
        if let s = session, let d = try? JSONEncoder().encode(s) {
            try? d.write(to: sessionURL, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: sessionURL.path)
        } else {
            try? FileManager.default.removeItem(at: sessionURL)
        }
    }

    // MARK: Auth

    private func storeAuth(_ obj: [String: Any]) throws {
        guard let at = obj["access_token"] as? String, let rt = obj["refresh_token"] as? String,
              let user = obj["user"] as? [String: Any], let uid = user["id"] as? String else {
            throw SupabaseError(message: "Unexpected sign-in response.")
        }
        let exp = (obj["expires_at"] as? Double) ?? (Date().timeIntervalSince1970 + ((obj["expires_in"] as? Double) ?? 3600))
        session = Session(accessToken: at, refreshToken: rt, expiresAt: exp, userID: uid, email: user["email"] as? String ?? "")
        persist()
    }

    func signIn(email: String, password: String) async throws {
        let obj = try await authCall("token?grant_type=password", ["email": email, "password": password])
        try storeAuth(obj)
    }

    /// Returns true when the account was signed in straight away. Throws `AccountExistsError` when the email is taken.
    func signUp(name: String, email: String, password: String) async throws -> Bool {
        let obj: [String: Any]
        do {
            obj = try await authCall("signup", ["email": email, "password": password, "data": ["full_name": name]])
        } catch let e as SupabaseError where e.message.localizedCaseInsensitiveContains("already registered") {
            throw AccountExistsError()
        }
        if obj["access_token"] != nil { try storeAuth(obj); return true }
        // For a taken email the server still answers OK, with a made-up user that has no identities.
        if let ids = obj["identities"] as? [Any], ids.isEmpty { throw AccountExistsError() }
        return false
    }

    func signOut() async {
        if let t = session?.accessToken {
            var r = URLRequest(url: Self.url.appendingPathComponent("auth/v1/logout"))
            r.httpMethod = "POST"; r.setValue(Self.anonKey, forHTTPHeaderField: "apikey")
            r.setValue("Bearer \(t)", forHTTPHeaderField: "Authorization")
            _ = try? await http.data(for: r)
        }
        session = nil; persist()
    }

    func refresh(force: Bool = false) async throws {
        guard let s = session else { throw SupabaseError(message: "Not signed in.") }
        if !force && s.expiresAt - Date().timeIntervalSince1970 > 90 { return }
        do {
            let obj = try await authCall("token?grant_type=refresh_token", ["refresh_token": s.refreshToken])
            try storeAuth(obj)
        } catch let e as SupabaseError where e.message.localizedCaseInsensitiveContains("refresh") || e.message.localizedCaseInsensitiveContains("invalid") {
            session = nil; persist(); throw e
        }
    }

    private func authCall(_ path: String, _ body: [String: Any]) async throws -> [String: Any] {
        var r = URLRequest(url: URL(string: Self.url.absoluteString + "/auth/v1/" + path)!)
        r.httpMethod = "POST"
        r.setValue(Self.anonKey, forHTTPHeaderField: "apikey")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (d, resp) = try await http.data(for: r)
        let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:]
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code / 100 == 2 else {
            let msg = (obj["error_description"] ?? obj["msg"] ?? obj["message"] ?? obj["error"]) as? String
            throw SupabaseError(message: msg ?? "Sign-in failed (\(code)).")
        }
        return obj
    }

    // MARK: REST

    private func request(_ path: String, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil,
                         headers: [String: String] = [:]) async throws -> (Data, HTTPURLResponse) {
        if session != nil { try? await refresh() }
        var c = URLComponents(url: Self.url.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { c.queryItems = query }
        var r = URLRequest(url: c.url!)
        r.httpMethod = method
        r.httpBody = body
        r.setValue(Self.anonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer \(session?.accessToken ?? Self.anonKey)", forHTTPHeaderField: "Authorization")
        if body != nil { r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        headers.forEach { r.setValue($1, forHTTPHeaderField: $0) }
        let (d, resp) = try await http.data(for: r)
        guard let h = resp as? HTTPURLResponse else { throw SupabaseError(message: "No response from the server.") }
        if h.statusCode == 401, session != nil, headers["x-retried"] == nil {
            try await refresh(force: true)
            var h2 = headers; h2["x-retried"] = "1"
            return try await request(path, method: method, query: query, body: body, headers: h2)
        }
        guard h.statusCode / 100 == 2 else {
            let obj = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
            let msg = (obj?["message"] ?? obj?["error"] ?? obj?["msg"]) as? String
            throw SupabaseError(message: msg ?? "Server error \(h.statusCode).")
        }
        return (d, h)
    }

    /// Reads every row of a table, 1000 at a time.
    func selectAll(_ table: String, columns: String, filters: [URLQueryItem] = []) async throws -> [[String: JSON]] {
        var out: [[String: JSON]] = []
        var from = 0
        while true {
            let (d, _) = try await request("rest/v1/\(table)", query: [URLQueryItem(name: "select", value: columns)] + filters,
                                           headers: ["Range-Unit": "items", "Range": "\(from)-\(from + 999)"])
            let rows = try JSONDecoder().decode([[String: JSON]].self, from: d)
            out += rows
            if rows.count < 1000 { break }
            from += 1000
        }
        return out
    }

    func select(_ table: String, columns: String, filters: [URLQueryItem]) async throws -> [[String: JSON]] {
        let (d, _) = try await request("rest/v1/\(table)", query: [URLQueryItem(name: "select", value: columns)] + filters)
        return try JSONDecoder().decode([[String: JSON]].self, from: d)
    }

    func upsert(_ table: String, _ rows: [[String: JSON]]) async throws {
        _ = try await request("rest/v1/\(table)", method: "POST", body: try JSONEncoder().encode(rows),
                              headers: ["Prefer": "resolution=merge-duplicates,return=minimal"])
    }

    func insert(_ table: String, _ row: [String: JSON]) async throws {
        _ = try await request("rest/v1/\(table)", method: "POST", body: try JSONEncoder().encode([row]),
                              headers: ["Prefer": "return=minimal"])
    }

    func delete(_ table: String, column: String, equals value: String) async throws {
        _ = try await request("rest/v1/\(table)", method: "DELETE", query: [URLQueryItem(name: column, value: "eq.\(value)")])
    }

    @discardableResult
    func rpc(_ fn: String, _ args: [String: JSON] = [:]) async throws -> JSON {
        let (d, _) = try await request("rest/v1/rpc/\(fn)", method: "POST", body: try JSONEncoder().encode(args))
        if d.isEmpty { return .null }
        return (try? JSONDecoder().decode(JSON.self, from: d)) ?? .null
    }

    // MARK: Storage

    static func remotePath(_ id: String) -> String { id.hasPrefix("pb_") ? "playbook/\(id)" : id }

    func download(_ id: String) async throws -> (Data, String) {
        let (d, h) = try await request("storage/v1/object/authenticated/\(Self.bucket)/\(Self.remotePath(id))")
        return (d, h.mimeType ?? "application/octet-stream")
    }

    func upload(_ id: String, data: Data, type: String) async throws {
        if session != nil { try? await refresh() }
        var r = URLRequest(url: Self.url.appendingPathComponent("storage/v1/object/\(Self.bucket)/\(Self.remotePath(id))"))
        r.httpMethod = "POST"
        r.setValue(Self.anonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer \(session?.accessToken ?? "")", forHTTPHeaderField: "Authorization")
        r.setValue(type, forHTTPHeaderField: "Content-Type")
        r.setValue("true", forHTTPHeaderField: "x-upsert")
        let (_, resp) = try await http.upload(for: r, from: data)
        guard ((resp as? HTTPURLResponse)?.statusCode ?? 0) / 100 == 2 else { throw SupabaseError(message: "Upload failed.") }
    }

    func removeObject(_ id: String) async {
        let body = try? JSONSerialization.data(withJSONObject: ["prefixes": [Self.remotePath(id)]])
        _ = try? await request("storage/v1/object/\(Self.bucket)", method: "DELETE", body: body)
    }
}

enum AppPaths {
    static let dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let d = base.appendingPathComponent("Jaguars Hub", isDirectory: true)
        try? FileManager.default.createDirectory(at: d.appendingPathComponent("media"), withIntermediateDirectories: true)
        return d
    }()
    static var media: URL { dir.appendingPathComponent("media", isDirectory: true) }
    /// Where the previous (web-wrapper) Mac app kept its copy.
    static let legacy: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("JAE Team Hub", isDirectory: true)
}
