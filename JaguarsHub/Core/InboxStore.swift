import Foundation
import UserNotifications

/// Team chat: group threads and direct messages, stored in the hub_* message tables.
@MainActor
final class InboxStore: ObservableObject {
    struct Person: Identifiable, Hashable { let id: String; let name: String; let role: String }
    struct Thread: Identifiable, Hashable {
        let id: String; let kind: String; let title: String; let readonly: Bool; let createdBy: String
    }
    struct Member: Hashable { let threadID: String; let userID: String; let muted: Bool; let lastRead: Date }
    struct Message: Identifiable, Hashable {
        let id: String; let threadID: String; let sender: String; let body: String; let deleted: Bool; let created: Date
    }

    @Published private(set) var people: [String: Person] = [:]
    @Published private(set) var threads: [Thread] = []
    @Published private(set) var members: [Member] = []
    @Published private(set) var latest: [String: Message] = [:]          // thread id -> newest message
    @Published private(set) var unread: [String: Int] = [:]
    @Published private(set) var messages: [Message] = []                  // open thread
    @Published var openThread: String? { didSet { if openThread != oldValue { Task { await loadOpen() } } } }
    @Published var errorText: String?
    @Published private(set) var loaded = false
    /// People this user has blocked. Kept on this device, separately for each account.
    @Published private(set) var blocked: Set<String> = []

    var me = ""
    var isCoach = false
    private var timer: Timer?
    private var seenIDs = Set<String>()
    private var primed = false

    var totalUnread: Int { unread.values.reduce(0, +) }

    func start(me: String, coach: Bool) {
        self.me = me; isCoach = coach
        blocked = Set(UserDefaults.standard.stringArray(forKey: blockedKey) ?? [])
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        Task { await load() }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 8, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.load(quiet: true) }
        }
    }

    func stop() {
        timer?.invalidate(); timer = nil
        people = [:]; threads = []; members = []; latest = [:]; unread = [:]; messages = []; openThread = nil
        seenIDs = []; primed = false; loaded = false; blocked = []
        Platform.setBadge(0)
    }

    func name(_ id: String) -> String { id == me ? "You" : (people[id]?.name ?? "Former member") }

    func title(_ t: Thread) -> String {
        if t.kind == "group" { return t.title.isEmpty ? "Group" : t.title }
        let other = members.first { $0.threadID == t.id && $0.userID != me }?.userID
        return other.map { name($0) } ?? "Direct message"
    }

    func memberIDs(_ thread: String) -> [String] { members.filter { $0.threadID == thread }.map(\.userID) }
    func myMembership(_ thread: String) -> Member? { members.first { $0.threadID == thread && $0.userID == me } }

    var sortedThreads: [Thread] {
        threads.filter { !isBlockedDM($0) }.sorted { (latest[$0.id]?.created ?? .distantPast) > (latest[$1.id]?.created ?? .distantPast) }
    }

    private func msg(_ r: [String: JSON]) -> Message? {
        guard let id = r["id"]?.string, let t = r["thread_id"]?.string else { return nil }
        return Message(id: id, threadID: t, sender: r["sender_id"]?.str ?? "", body: r["body"]?.str ?? "",
                       deleted: r["deleted"]?.bool ?? false, created: Dates.parseISO(r["created_at"]?.str ?? "") ?? Date())
    }

    func load(quiet: Bool = false) async {
        let sb = Supabase.shared
        do {
            async let pr = sb.selectAll("hub_people", columns: "id,name,role")
            async let tr = sb.selectAll("hub_threads", columns: "*")
            async let mr = sb.selectAll("hub_members", columns: "thread_id,user_id,muted,last_read_at")
            async let lr = sb.select("hub_messages", columns: "id,thread_id,sender_id,body,created_at,deleted",
                                     filters: [URLQueryItem(name: "order", value: "created_at.desc"), URLQueryItem(name: "limit", value: "600")])
            let (p, t, m, l) = try await (pr, tr, mr, lr)
            var ppl: [String: Person] = [:]
            for r in p { if let id = r["id"]?.string { ppl[id] = Person(id: id, name: r["name"]?.str ?? "", role: r["role"]?.str ?? "") } }
            people = ppl
            threads = t.compactMap { r in
                guard let id = r["id"]?.string else { return nil }
                return Thread(id: id, kind: r["kind"]?.str ?? "group", title: r["title"]?.string ?? "",
                              readonly: r["readonly"]?.bool ?? false, createdBy: r["created_by"]?.str ?? "")
            }
            members = m.compactMap { r in
                guard let t = r["thread_id"]?.string, let u = r["user_id"]?.string else { return nil }
                return Member(threadID: t, userID: u, muted: r["muted"]?.bool ?? false,
                              lastRead: Dates.parseISO(r["last_read_at"]?.str ?? "") ?? .distantPast)
            }
            let recent = l.compactMap(msg).filter { !blocked.contains($0.sender) }
            var lat: [String: Message] = [:], un: [String: Int] = [:]
            for x in recent where lat[x.threadID] == nil { lat[x.threadID] = x }
            for x in recent where x.sender != me && !x.deleted {
                if let mine = myMembership(x.threadID), !mine.muted, x.created > mine.lastRead, x.threadID != openThread || !Platform.isActive {
                    un[x.threadID, default: 0] += 1
                }
            }
            latest = lat; unread = un
            notifyNew(recent)
            Platform.setBadge(totalUnread)
            if let o = openThread { await loadOpen(markRead: Platform.isActive, thread: o) }
            loaded = true
        } catch {
            if !quiet { errorText = error.localizedDescription }
        }
    }

    private func notifyNew(_ recent: [Message]) {
        defer { primed = true; seenIDs.formUnion(recent.map(\.id)) }
        guard primed else { return }
        for x in recent.reversed() where !seenIDs.contains(x.id) && x.sender != me && !x.deleted {
            guard myMembership(x.threadID)?.muted != true else { continue }
            if Platform.isActive && x.threadID == openThread { continue }
            let c = UNMutableNotificationContent()
            let t = threads.first { $0.id == x.threadID }
            c.title = t.map { $0.kind == "group" ? "\(name(x.sender)) in \(title($0))" : name(x.sender) } ?? name(x.sender)
            c.body = x.body
            c.sound = .default
            c.userInfo = ["thread": x.threadID]
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: x.id, content: c, trigger: nil))
        }
    }

    private func loadOpen(markRead: Bool = true, thread: String? = nil) async {
        guard let id = thread ?? openThread else { messages = []; return }
        do {
            let rows = try await Supabase.shared.select("hub_messages", columns: "id,thread_id,sender_id,body,created_at,deleted",
                filters: [URLQueryItem(name: "thread_id", value: "eq.\(id)"),
                          URLQueryItem(name: "order", value: "created_at.asc"), URLQueryItem(name: "limit", value: "500")])
            guard id == openThread else { return }
            let next = rows.compactMap(msg).filter { !blocked.contains($0.sender) }
            if next != messages { messages = next }
            if markRead, unread[id] != nil || myMembership(id) != nil {
                _ = try? await Supabase.shared.rpc("hub_mark_read", ["p_thread": .string(id)])
                unread[id] = nil
                Platform.setBadge(totalUnread)
            }
        } catch { errorText = error.localizedDescription }
    }

    // MARK: Blocking

    private var blockedKey: String { "inbox.blocked." + me }

    private func isBlockedDM(_ t: Thread) -> Bool {
        t.kind != "group" && members.contains { $0.threadID == t.id && $0.userID != me && blocked.contains($0.userID) }
    }

    func setBlocked(_ person: String, _ on: Bool) {
        if on { blocked.insert(person) } else { blocked.remove(person) }
        UserDefaults.standard.set(Array(blocked), forKey: blockedKey)
        messages.removeAll { blocked.contains($0.sender) }
        if let o = openThread, let t = threads.first(where: { $0.id == o }), isBlockedDM(t) { openThread = nil }
        Task { await load(quiet: true) }
    }

    // MARK: Actions

    func send(_ text: String) async {
        let body = WordFilter.clean(text.trimmingCharacters(in: .whitespacesAndNewlines))
        guard let t = openThread, !body.isEmpty else { return }
        do {
            try await Supabase.shared.insert("hub_messages", ["thread_id": .string(t), "sender_id": .string(me), "body": .string(String(body.prefix(1200)))])
            await loadOpen()
            await load(quiet: true)
        } catch { errorText = error.localizedDescription }
    }

    func startDM(with other: String) async {
        do {
            let r = try await Supabase.shared.rpc("hub_start_dm", ["other": .string(other)])
            await load(quiet: true)
            if let id = r.string { openThread = id }
        } catch { errorText = error.localizedDescription }
    }

    func createGroup(title: String, members: [String], readonly: Bool) async {
        do {
            let r = try await Supabase.shared.rpc("hub_create_group", ["p_title": .string(title), "p_members": .array(members.map { .string($0) }), "p_readonly": .bool(readonly)])
            await load(quiet: true)
            if let id = r.string { openThread = id }
        } catch { errorText = error.localizedDescription }
    }

    func setMembers(_ ids: [String]) async {
        guard let t = openThread else { return }
        do { try await Supabase.shared.rpc("hub_set_members", ["p_thread": .string(t), "p_members": .array(ids.map { .string($0) })]); await load(quiet: true) }
        catch { errorText = error.localizedDescription }
    }

    func toggleMute() async {
        guard let t = openThread, let m = myMembership(t) else { return }
        do { try await Supabase.shared.rpc("hub_set_mute", ["p_thread": .string(t), "p_muted": .bool(!m.muted)]); await load(quiet: true) }
        catch { errorText = error.localizedDescription }
    }

    func deleteMessage(_ id: String) async {
        do { try await Supabase.shared.rpc("hub_delete_message", ["p_id": .string(id)]); await loadOpen() }
        catch { errorText = error.localizedDescription }
    }

    func deleteThread() async {
        guard let t = openThread else { return }
        do { try await Supabase.shared.rpc("hub_delete_thread", ["p_thread": .string(t)]); openThread = nil; await load(quiet: true) }
        catch { errorText = error.localizedDescription }
    }

    func report(_ id: String, reason: String) async {
        do { try await Supabase.shared.insert("hub_reports", ["message_id": .string(id), "reporter_id": .string(me), "reason": .string(reason)]) }
        catch { errorText = error.localizedDescription }
    }
}

/// Masks swear words before a chat message is sent.
enum WordFilter {
    private static let pattern = try? NSRegularExpression(
        pattern: "\\b(fuck\\w*|motherfuck\\w*|shit\\w*|bullshit|bitch\\w*|asshole\\w*|dickhead\\w*|cunt\\w*|slut\\w*|whore\\w*|bastard\\w*|kys)\\b",
        options: .caseInsensitive)

    static func clean(_ text: String) -> String {
        guard let pattern else { return text }
        var out = text
        for m in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let r = Range(m.range, in: out) else { continue }
            out.replaceSubrange(r, with: String(repeating: "*", count: out[r].count))
        }
        return out
    }
}
