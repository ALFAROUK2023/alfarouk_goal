import Foundation

enum JSONValue: Codable, Equatable {
    case string(String), number(Double), bool(Bool), array([JSONValue]), object([String: JSONValue]), null
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
    var string: String { if case .string(let v) = self { return v }; return "" }
    var integer: Int { if case .number(let v) = self, v.isFinite, abs(v) < 1e12 { return Int(v) }; return Int(string) ?? 0 }
    var flag: Bool { self == .bool(true) || integer == 1 }
}
struct Record: Identifiable, Equatable {
    var fields: [String: JSONValue]
    var id: String { text("id") }
    func text(_ key: String) -> String { fields[key]?.string ?? "" }
    func number(_ key: String) -> Int { fields[key]?.integer ?? 0 }
    func flag(_ key: String) -> Bool { fields[key]?.flag ?? false }
    var title: String { ["title","titleAr","surahName","reviewName","name","key"].map { text($0) }.first { !$0.isEmpty } ?? "سجل" }
    var complete: Bool { ["completed","submitted"].contains(text("status")) || flag("isCompleted") || flag("isFinished") || number("progressPercentage")>=100 || !text("completedAt").isEmpty }
}
enum Dates {
    static func day(_ date: Date = Date()) -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
    static func parse(_ value: String) -> Date {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(value.prefix(10))) ?? Date()
    }
}
struct ProgressScore {
    let planned: Int; let completed: Int; let percentage: Double
    init(_ tasks: [Record]) {
        let active = tasks.filter { $0.text("status") != "cancelled" }
        planned = active.count; completed = active.filter(\.complete).count
        let total = active.reduce(0) { $0 + max(1,$1.number("weight")) }
        let done = active.filter(\.complete).reduce(0) { $0 + max(1,$1.number("weight")) }
        percentage = total == 0 ? 0 : (Double(done) / Double(total) * 1000).rounded() / 10
    }
}
enum PortError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { if case .invalid(let s) = self { return s }; return nil }
}

extension JSONValue:Hashable {
    func hash(into hasher:inout Hasher) {
        switch self {
        case .string(let v):hasher.combine(0);hasher.combine(v)
        case .number(let v):hasher.combine(1);hasher.combine(v)
        case .bool(let v):hasher.combine(2);hasher.combine(v)
        case .array(let v):hasher.combine(3);for item in v{item.hash(into:&hasher)}
        case .object(let v):hasher.combine(4);for key in v.keys.sorted(){hasher.combine(key);v[key]?.hash(into:&hasher)}
        case .null:hasher.combine(5)
        }
    }
}
