import Foundation

/// A loss-free JSON value. Team records are stored as free-form JSON in Supabase,
/// so editing one field must keep every other field the web version wrote.
enum JSON: Codable, Equatable, Hashable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSON])
    case object([String: JSON])

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let n = try? c.decode(Double.self) { self = .number(n) }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let a = try? c.decode([JSON].self) { self = .array(a) }
        else { self = .object(try c.decode([String: JSON].self)) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let b): try c.encode(b)
        case .number(let n):
            if n.rounded() == n, abs(n) < 9e15 { try c.encode(Int64(n)) } else { try c.encode(n) }
        case .string(let s): try c.encode(s)
        case .array(let a): try c.encode(a)
        case .object(let o): try c.encode(o)
        }
    }

    subscript(key: String) -> JSON? {
        get { if case .object(let o) = self { return o[key] }; return nil }
        set {
            var o: [String: JSON] = { if case .object(let o) = self { return o }; return [:] }()
            o[key] = newValue
            self = .object(o)
        }
    }

    var string: String? {
        switch self {
        case .string(let s): return s
        case .number(let n): return n.rounded() == n ? String(Int64(n)) : String(n)
        default: return nil
        }
    }
    var str: String { string ?? "" }
    var double: Double? {
        switch self {
        case .number(let n): return n
        case .string(let s): return Double(s.trimmingCharacters(in: .whitespaces))
        case .bool(let b): return b ? 1 : 0
        default: return nil
        }
    }
    var int: Int { Int(double ?? 0) }
    var bool: Bool { if case .bool(let b) = self { return b }; return false }
    var array: [JSON] { if case .array(let a) = self { return a }; return [] }
    var object: [String: JSON] { if case .object(let o) = self { return o }; return [:] }
    var isNull: Bool { self == .null }
}

extension JSON: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByBooleanLiteral,
                ExpressibleByDictionaryLiteral, ExpressibleByArrayLiteral, ExpressibleByFloatLiteral {
    init(stringLiteral v: String) { self = .string(v) }
    init(integerLiteral v: Int) { self = .number(Double(v)) }
    init(floatLiteral v: Double) { self = .number(v) }
    init(booleanLiteral v: Bool) { self = .bool(v) }
    init(dictionaryLiteral els: (String, JSON)...) { self = .object(Dictionary(els, uniquingKeysWith: { $1 })) }
    init(arrayLiteral els: JSON...) { self = .array(els) }
    static func s(_ v: String) -> JSON { .string(v) }
    static func n(_ v: Int) -> JSON { .number(Double(v)) }
    static var now: JSON { .number((Date().timeIntervalSince1970 * 1000).rounded()) }
}

/// One record in a collection, e.g. path "players/abc123".
struct Doc: Identifiable, Hashable {
    let path: String
    var data: JSON
    var id: String { path }
    var collection: String { String(path[..<(path.lastIndex(of: "/") ?? path.endIndex)]) }
    var key: String { path.lastIndex(of: "/").map { String(path[path.index(after: $0)...]) } ?? path }
    subscript(_ k: String) -> JSON { data[k] ?? .null }
}

enum IDs {
    static func record() -> String {
        let a = Array("abcdefghijklmnopqrstuvwxyz0123456789")
        return String((0..<20).map { _ in a.randomElement()! })
    }
    static func media(prefix: String = "") -> String {
        let u = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        return prefix.isEmpty ? u : prefix + "_" + u
    }
}

enum Dates {
    static let iso: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f }()
    static func day(_ s: String) -> Date? { iso.date(from: String(s.prefix(10))) }
    static func pretty(_ s: String) -> String {
        guard let d = day(s) else { return s }
        return d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
    }
    static func short(_ s: String) -> String {
        guard let d = day(s) else { return s }
        return d.formatted(.dateTime.month(.abbreviated).day())
    }
    static func time(_ s: String) -> String {
        let p = s.split(separator: ":"); guard p.count >= 2, let h = Int(p[0]), let m = Int(p[1]) else { return s }
        return String(format: "%d:%02d %@", h % 12 == 0 ? 12 : h % 12, m, h < 12 ? "AM" : "PM")
    }
    static var today: String { iso.string(from: Date()) }
    static func ms(_ v: JSON?) -> Date? { guard let n = v?.double, n > 0 else { return nil }; return Date(timeIntervalSince1970: n / 1000) }
    static func parseISO(_ s: String) -> Date? {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]; return f.date(from: s)
    }
}
