import Foundation
import SwiftUI

enum Role: String, Codable {
    case unknown, signedOut, pending, player, coach
    var isCoach: Bool { self == .coach }
    var isMember: Bool { self == .coach || self == .player }
}

/// Team data (anyone can read the public part, only the coach can read the rest or change it), the playbook (coach and approved players) and the sign-in state.
@MainActor
final class HubStore: ObservableObject {
    @Published private(set) var role: Role = .unknown
    @Published private(set) var docs: [String: JSON] = [:]
    @Published private(set) var plays: [String: JSON] = [:]
    @Published private(set) var syncText = ""
    @Published private(set) var lastSync: Date?
    @Published var errorText: String?
    @Published private(set) var email = ""
    @Published private(set) var userID = ""

    private var pending: [String: JSON] = [:]          // path -> data (.null = delete), not yet on the server
    private var timer: Timer?
    private let docsURL = AppPaths.dir.appendingPathComponent("team-data.json")
    private let playsURL = AppPaths.dir.appendingPathComponent("playbook.json")
    private let roleURL = AppPaths.dir.appendingPathComponent("role.txt")

    init() {
        MediaStore.importLegacy()
        loadCache()
    }

    // MARK: Cache on disk

    private struct Cache: Codable { var docs: [String: JSON]; var pending: [String: JSON] }

    private func loadCache() {
        let dec = JSONDecoder()
        if let d = try? Data(contentsOf: docsURL), let c = try? dec.decode(Cache.self, from: d) {
            docs = c.docs; pending = c.pending
        } else if let d = try? Data(contentsOf: AppPaths.legacy.appendingPathComponent("team-data.json")),
                  let o = try? dec.decode([String: JSON].self, from: d) {
            docs = o["docs"]?.object ?? [:]            // carried over from the previous app
        }
        if let d = try? Data(contentsOf: playsURL), let p = try? dec.decode([String: JSON].self, from: d) { plays = p }
        if let r = try? String(contentsOf: roleURL, encoding: .utf8), let v = Role(rawValue: r) { role = (v == .unknown ? .signedOut : v) }
    }

    private func saveDocs() {
        let c = Cache(docs: docs, pending: pending), url = docsURL
        Task.detached { if let d = try? JSONEncoder().encode(c) { try? d.write(to: url, options: .atomic) } }
    }
    private func savePlays() {
        let p = plays, url = playsURL
        Task.detached { if let d = try? JSONEncoder().encode(p) { try? d.write(to: url, options: .atomic) } }
    }
    private func setRole(_ r: Role) {
        role = r
        try? r.rawValue.write(to: roleURL, atomically: true, encoding: .utf8)
    }

    // MARK: Session

    func start() async {
        #if DEBUG
        // Test aid for the simulator: open from the saved copy without signing in. Debug builds only.
        if CommandLine.arguments.contains("-offlinePreview") {
            syncText = "Preview (offline)"
            let a = CommandLine.arguments
            if let i = a.firstIndex(of: "-section"), i + 1 < a.count, let s = Section(rawValue: a[i + 1]) { Navigator.shared.section = s }
            return
        }
        #endif
        if await Supabase.shared.hasSession {
            await determineRole()
        } else {
            setRole(.signedOut)
            await sync()
            startTimer()
        }
    }

    func determineRole() async {
        do {
            try await Supabase.shared.refresh()
            let r = try await Supabase.shared.rpc("my_role").string ?? "pending"
            email = await Supabase.shared.session?.email ?? ""
            userID = await Supabase.shared.userID ?? ""
            setRole(Role(rawValue: r) ?? .pending)
            if role.isMember { _ = try? await Supabase.shared.rpc("hub_register") }
            await sync()
            startTimer()
        } catch {
            // Offline: keep the last known role and the saved copy.
            if !(await Supabase.shared.hasSession) { setRole(.signedOut); await sync(); startTimer(); return }
            email = await Supabase.shared.session?.email ?? ""
            userID = await Supabase.shared.userID ?? ""
            if role == .unknown || role == .signedOut { setRole(.pending) }
            syncText = "Offline. Showing the saved copy."
            startTimer()
        }
    }

    func signIn(email: String, password: String) async throws {
        try await Supabase.shared.signIn(email: email, password: password)
        await determineRole()
    }

    func signUp(name: String, email: String, password: String) async throws -> Bool {
        let signedIn = try await Supabase.shared.signUp(name: name, email: email, password: password)
        if signedIn { await determineRole() }
        return signedIn
    }

    /// Permanently removes this person's account, name and messages from the server, then signs out here.
    func deleteAccount() async throws {
        guard !role.isCoach else { throw SupabaseError(message: "The coach account can't be deleted in the app.") }
        try await Supabase.shared.rpc("hub_delete_my_account")
        await signOut()
    }

    func signOut() async {
        timer?.invalidate(); timer = nil
        await Supabase.shared.signOut()
        plays = [:]; savePlays()
        docs = Self.publicDocs(docs); saveDocs()
        email = ""; userID = ""
        setRole(.signedOut)
        await sync()
        startTimer()
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.sync(quiet: true) }
        }
    }

    // MARK: Sync

    private var syncing = false
    func sync(quiet: Bool = false) async {
        guard !syncing, role != .unknown else { return }
        syncing = true; defer { syncing = false }
        if !quiet { syncText = "Syncing…" }
        do {
            if role.isCoach { await flushPending() }
            let rows = try await Supabase.shared.selectAll("hub_docs", columns: "path,data")
            var next: [String: JSON] = [:]
            for r in rows { if let p = r["path"]?.string { next[p] = r["data"] ?? .null } }
            if role.isCoach {
                if rows.isEmpty && !docs.isEmpty {
                    // First native sign-in on a fresh project: this Mac seeds the server.
                    for (p, v) in docs { pending[p] = v }
                    await flushPending()
                    next = docs
                }
                for (p, v) in pending { if v.isNull { next[p] = nil } else { next[p] = v } }
            } else if rows.isEmpty && !docs.isEmpty {
                // Visitors: an empty answer means the server isn't sharing yet; keep the saved copy.
                next = docs
            }
            if !role.isCoach { next = Self.publicDocs(next) }
            if next != docs { docs = next }
            saveDocs()
            if role.isCoach { moveBirthDates() }
            if role.isCoach { await postSiteNews() }
            if role.isMember {
                let pb = try await Supabase.shared.selectAll("hub_playbook", columns: "id,data")
                var np: [String: JSON] = [:]
                for r in pb { if let id = r["id"]?.string { np[id] = r["data"] ?? .null } }
                if np != plays { plays = np; savePlays() }
            } else if !plays.isEmpty { plays = [:]; savePlays() }
            lastSync = Date()
            syncText = pending.isEmpty ? "" : "\(pending.count) change(s) waiting to upload"
        } catch {
            syncText = "Offline. Changes are saved on this Mac."
        }
    }

    private func flushPending() async {
        guard !pending.isEmpty else { return }
        let ups = pending.filter { !$0.value.isNull }, dels = pending.filter { $0.value.isNull }.map(\.key)
        do {
            let stamp = JSON.string(ISO8601DateFormatter().string(from: Date()))
            let rows: [[String: JSON]] = ups.sorted { $0.key < $1.key }.map { ["path": .string($0.key), "data": $0.value, "updated_at": stamp] }
            for chunk in stride(from: 0, to: rows.count, by: 200) {
                let part = Array(rows[chunk..<min(chunk + 200, rows.count)])
                try await Supabase.shared.upsert("hub_docs", part)
                for r in part { if let p = r["path"]?.string, pending[p] == ups[p] { pending[p] = nil } }
            }
            for p in dels {
                try await Supabase.shared.delete("hub_docs", column: "path", equals: p)
                if pending[p]?.isNull == true { pending[p] = nil }
            }
        } catch {
            syncText = "Offline. Changes are saved on this Mac."
        }
        saveDocs()
    }

    // MARK: Reading

    func list(_ collection: String) -> [Doc] {
        let prefix = collection + "/"
        return docs.compactMap { p, v in
            guard p.hasPrefix(prefix), !p.dropFirst(prefix.count).contains("/") else { return nil }
            return Doc(path: p, data: v)
        }.sorted { $0.path < $1.path }
    }
    func doc(_ path: String) -> Doc? { docs[path].map { Doc(path: path, data: $0) } }

    var players: [Doc] { list("players").sorted { $0["name"].str.localizedCaseInsensitiveCompare($1["name"].str) == .orderedAscending } }
    func playerName(_ pid: String) -> String { docs["players/" + pid]?["name"]?.string ?? "" }

    // MARK: Teams

    /// Teams that are always there. The ones the coach adds are saved as `teams/<key>`.
    static let builtInTeams = ["16U", "Post Grad"]

    /// "Post Grad", "post-grad" and "PostGrad" are the same team.
    nonisolated static func teamKey(_ name: String) -> String {
        let key = name.lowercased().filter { $0.isLetter || $0.isNumber }
        return key.isEmpty ? name.trimmingCharacters(in: .whitespaces) : key
    }

    /// Built-in teams, then the coach's, then any other team these players are on.
    func teams(of players: [Doc]) -> [String] {
        var seen = Set<String>()
        let added = list("teams").map { $0["name"].str }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        let used = players.map { $0["team"].str }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return (Self.builtInTeams + added + used).filter { !$0.isEmpty && seen.insert(Self.teamKey($0)).inserted }
    }

    /// The listed spelling of a team name, or the name itself when it isn't on the list.
    func teamName(_ name: String) -> String {
        teams(of: players).first { Self.teamKey($0) == Self.teamKey(name) } ?? name
    }

    /// Adds a team and returns its name. A team that already exists is returned instead of added twice.
    func addTeam(_ name: String) -> String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard role.isCoach, !name.isEmpty, Self.teamKey(name) != "all" else { return nil }
        if let known = teams(of: players).first(where: { Self.teamKey($0) == Self.teamKey(name) }) { return known }
        add("teams", ["name": .string(name)])
        return name
    }

    /// The record of a team the coach added, if nobody is on it. Only those can be removed.
    func removableTeam(_ name: String) -> Doc? {
        let key = Self.teamKey(name)
        guard !players.contains(where: { Self.teamKey($0["team"].str) == key }) else { return nil }
        return list("teams").first { Self.teamKey($0["name"].str) == key }
    }

    // MARK: Writing (coach)

    func save(_ path: String, _ data: JSON?) {
        // Visitors and players browse read-only: their edits are simply not kept (the server refuses them too).
        guard role.isCoach else { return }
        docs[path] = data
        pending[path] = data ?? .null
        saveDocs()
        flushTask?.cancel()
        flushTask = Task {
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled else { return }
            await flushPending()
            syncText = pending.isEmpty ? "" : "\(pending.count) change(s) waiting to upload"
        }
    }
    private var flushTask: Task<Void, Never>?

    @discardableResult
    func add(_ collection: String, _ data: JSON) -> String {
        let id = IDs.record()
        var d = data
        if d["created"] == nil { d["created"] = .now }
        save("\(collection)/\(id)", d)
        return id
    }

    func update(_ path: String, _ change: (inout JSON) -> Void) {
        var d = docs[path] ?? [:]
        change(&d)
        save(path, d)
    }

    func delete(_ path: String) { save(path, nil) }

    // MARK: Private records

    /// Collections only the coach may read. supabase/public-read.sql enforces the same thing on the server.
    static let privateCollections: Set<String> = ["orders", "registrations", "playerprivate"]

    /// The part of the team data a visitor or player may keep on their device.
    static func publicDocs(_ all: [String: JSON]) -> [String: JSON] {
        var out: [String: JSON] = [:]
        for (path, data) in all where !privateCollections.contains(String(path.prefix { $0 != "/" })) {
            var d = data
            if path.hasPrefix("players/"), d["dob"] != nil { d["dob"] = nil }
            out[path] = d
        }
        return out
    }

    /// Birth dates live in `playerprivate/<player key>`, not in the public player record.
    /// A date still in the player record was written by an older version, so it is the newest one.
    func birthDate(_ pid: String) -> String {
        let old = docs["players/" + pid]?["dob"]?.str ?? ""
        return old.isEmpty ? (docs["playerprivate/" + pid]?["dob"]?.str ?? "") : old
    }

    private func setBirthDate(_ pid: String, _ dob: String) {
        guard dob != (docs["playerprivate/" + pid]?["dob"]?.str ?? "") else { return }
        update("playerprivate/" + pid) { $0["dob"] = .string(dob) }
    }

    /// Saves a player, keeping the birth date out of the public record.
    func savePlayer(_ path: String?, _ data: JSON) {
        var d = data
        let dob = d["dob"]?.str ?? ""
        d["dob"] = nil
        if let path {
            setBirthDate(Doc(path: path, data: d).key, dob)
            save(path, d)
        } else {
            setBirthDate(add("players", d), dob)
        }
    }

    func deletePlayer(_ p: Doc) {
        if docs["playerprivate/" + p.key] != nil { delete("playerprivate/" + p.key) }
        delete(p.path)
    }

    /// Moves birth dates saved by older versions out of the public player records.
    /// Uploads go in path order, so the private copy is stored before the public one is cleared.
    private func moveBirthDates() {
        for p in list("players") where !p["dob"].str.isEmpty { savePlayer(p.path, p.data) }
    }

    // MARK: Playbook

    func savePlay(_ id: String, _ data: JSON) async throws {
        guard role.isCoach else { throw SupabaseError(message: "Only the coach can edit plays.") }
        try await Supabase.shared.upsert("hub_playbook", [["id": .string(id), "data": data,
                                                            "updated_at": .string(ISO8601DateFormatter().string(from: Date()))]])
        plays[id] = data; savePlays()
    }

    func deletePlay(_ id: String) async throws {
        guard role.isCoach else { throw SupabaseError(message: "Only the coach can edit plays.") }
        let files = Playbook.files(of: plays[id] ?? .null).compactMap { $0["id"]?.string }
        try await Supabase.shared.delete("hub_playbook", column: "id", equals: id)
        plays[id] = nil; savePlays()
        for f in files { await MediaStore.shared.remove(f) }
    }

    // MARK: Player accounts

    struct Signup: Identifiable, Hashable {
        let id: String, name: String, email: String, role: String, created: Date?
    }

    func signups() async throws -> [Signup] {
        let r = try await Supabase.shared.rpc("coach_signups")
        return r.array.map {
            Signup(id: $0["id"]?.str ?? "", name: $0["full_name"]?.string ?? "No name", email: $0["email"]?.str ?? "",
                   role: $0["role"]?.str ?? "", created: Dates.parseISO($0["created_at"]?.str ?? ""))
        }
    }

    struct Report: Identifiable, Hashable {
        let id: String, body: String, sender: String, reporter: String, reason: String, created: Date?
    }

    /// Reported messages, newest first. `id` is the message's id.
    func reports() async throws -> [Report] {
        let r = try await Supabase.shared.rpc("coach_reports")
        return r.array.map {
            Report(id: $0["message_id"]?.str ?? "", body: $0["body"]?.str ?? "", sender: $0["sender"]?.str ?? "",
                   reporter: $0["reporter"]?.str ?? "", reason: $0["reason"]?.str ?? "",
                   created: Dates.parseISO($0["created_at"]?.str ?? ""))
        }
    }

    func resolveReport(_ message: String, deleteMessage: Bool) async throws {
        if deleteMessage { try await Supabase.shared.rpc("hub_delete_message", ["p_id": .string(message)]) }
        try await Supabase.shared.rpc("coach_clear_report", ["p_message": .string(message)])
    }

    func setPlayer(_ uid: String, approve: Bool) async throws {
        try await Supabase.shared.rpc("coach_set_player", ["uid": .string(uid), "approve": .bool(approve)])
    }
}

enum Playbook {
    static let categories = ["Offense", "Defense", "Inbounds", "Press break", "Special"]
    static func files(of p: JSON) -> [JSON] {
        var seen = Set<String>(), out: [JSON] = []
        for f in (p["files"]?.array ?? []) + (p["media"].map { [$0] } ?? []) {
            if let id = f["id"]?.string, !seen.contains(id) { seen.insert(id); out.append(f) }
        }
        return out
    }
}
