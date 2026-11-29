import Foundation

/// Epoch milliseconds now.
public func nowMs() -> Int { Int((Date().timeIntervalSince1970 * 1000).rounded()) }

public func uid() -> String { UUID().uuidString.lowercased() }

public let DAY_MS = 86_400_000

// MARK: - Lenient decoding (the JSON comes from the web app, Android or an old backup)

extension KeyedDecodingContainer {
    func int(_ k: Key) -> Int? {
        if let v = try? decodeIfPresent(Int.self, forKey: k) { return v }
        if let d = try? decodeIfPresent(Double.self, forKey: k), d.isFinite { return Int(d.rounded()) }
        if let s = try? decodeIfPresent(String.self, forKey: k) { return Int(s) ?? Double(s).map { Int($0.rounded()) } }
        return nil
    }
    func intOpt(_ k: Key) -> Int? { int(k) }
    func intReq(_ k: Key) throws -> Int {
        guard let v = int(k) else { throw DecodingError.keyNotFound(k, .init(codingPath: codingPath, debugDescription: "missing")) }
        return v
    }
    func dbl(_ k: Key) -> Double? {
        if let d = try? decodeIfPresent(Double.self, forKey: k), d.isFinite { return d }
        if let s = try? decodeIfPresent(String.self, forKey: k) { return Double(s) }
        return nil
    }
    func dblOpt(_ k: Key) -> Double? { dbl(k) }
    func dblReq(_ k: Key) throws -> Double {
        guard let v = dbl(k) else { throw DecodingError.keyNotFound(k, .init(codingPath: codingPath, debugDescription: "missing")) }
        return v
    }
    func bool(_ k: Key) -> Bool? {
        if let b = try? decodeIfPresent(Bool.self, forKey: k) { return b }
        if let i = try? decodeIfPresent(Int.self, forKey: k) { return i != 0 }
        if let s = try? decodeIfPresent(String.self, forKey: k) { return s == "true" ? true : s == "false" ? false : nil }
        return nil
    }
    func boolOpt(_ k: Key) -> Bool? { bool(k) }
    func boolReq(_ k: Key) throws -> Bool {
        guard let v = bool(k) else { throw DecodingError.keyNotFound(k, .init(codingPath: codingPath, debugDescription: "missing")) }
        return v
    }
    func str(_ k: Key) -> String? {
        if let s = try? decodeIfPresent(String.self, forKey: k) { return s }
        if let i = try? decodeIfPresent(Int.self, forKey: k) { return String(i) }
        if let d = try? decodeIfPresent(Double.self, forKey: k) { return String(d) }
        return nil
    }
    func strOpt(_ k: Key) -> String? { try? decodeIfPresent(String.self, forKey: k) }
    func strReq(_ k: Key) throws -> String {
        guard let v = str(k) else { throw DecodingError.keyNotFound(k, .init(codingPath: codingPath, debugDescription: "missing")) }
        return v
    }
    func obj<T: Decodable>(_ k: Key, _ t: T.Type) -> T? { (try? decodeIfPresent(T.self, forKey: k)) ?? nil }
    /// A list where a broken item is dropped instead of losing the whole list.
    func list<T: Decodable>(_ k: Key, _ t: [T].Type) -> [T]? {
        guard var arr = try? nestedUnkeyedContainer(forKey: k) else { return nil }
        var out: [T] = []
        while !arr.isAtEnd {
            if let v = try? arr.decode(T.self) { out.append(v) } else { _ = try? arr.decode(Skip.self) }
        }
        return out
    }
}

private struct Skip: Decodable { init(from decoder: Decoder) throws {} }

// MARK: - Calendar days, like java.time.LocalDate

/// A day on the calendar in a time zone: what Kotlin's LocalDate gave the Android core.
public struct LocalDay: Hashable, Comparable, Sendable {
    public let year: Int, month: Int, day: Int
    public init(year: Int, month: Int, day: Int) { self.year = year; self.month = month; self.day = day }

    public static func of(_ ms: Int, _ zone: TimeZone = .current) -> LocalDay {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        let c = cal.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(ms) / 1000))
        return LocalDay(year: c.year!, month: c.month!, day: c.day!)
    }
    public static func today(_ zone: TimeZone = .current) -> LocalDay { of(nowMs(), zone) }

    func date(_ zone: TimeZone) -> Date {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        return cal.date(from: DateComponents(year: year, month: month, day: day))!
    }
    /// Midnight at the start of this day, epoch ms.
    public func startMs(_ zone: TimeZone = .current) -> Int { Int(date(zone).timeIntervalSince1970 * 1000) }
    /// This day at a clock time, epoch ms.
    public func atMs(_ h: Int, _ m: Int, _ zone: TimeZone = .current) -> Int {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
        return Int(cal.date(from: DateComponents(year: year, month: month, day: day, hour: h, minute: m))!.timeIntervalSince1970 * 1000)
    }
    public func plusDays(_ n: Int) -> LocalDay {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let d = cal.date(byAdding: .day, value: n, to: date(cal.timeZone))!
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return LocalDay(year: c.year!, month: c.month!, day: c.day!)
    }
    public func minusDays(_ n: Int) -> LocalDay { plusDays(-n) }
    public func plusMonths(_ n: Int) -> LocalDay {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let d = cal.date(byAdding: .month, value: n, to: date(cal.timeZone))!
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return LocalDay(year: c.year!, month: c.month!, day: c.day!)
    }
    public func plusYears(_ n: Int) -> LocalDay { plusMonths(12 * n) }
    public func withDay(_ d: Int) -> LocalDay { LocalDay(year: year, month: month, day: d) }
    public func withMonth(_ m: Int) -> LocalDay { LocalDay(year: year, month: m, day: day) }
    /// 1 = Monday … 7 = Sunday, like java.time.DayOfWeek.
    public var dayOfWeek: Int {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let w = cal.component(.weekday, from: date(cal.timeZone)) // 1 = Sunday
        return w == 1 ? 7 : w - 1
    }
    public static func < (a: LocalDay, b: LocalDay) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
    public var iso: String { String(format: "%04d-%02d-%02d", year, month, day) }
}

/// Hour (0–23) and minute of a moment in a zone.
public func clockOf(_ ms: Int, _ zone: TimeZone = .current) -> (hour: Int, minute: Int) {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = zone
    let c = cal.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: Double(ms) / 1000))
    return (c.hour!, c.minute!)
}

// MARK: - Small helpers Kotlin had built in

public extension Comparable {
    func clamped(_ lo: Self, _ hi: Self) -> Self { min(max(self, lo), hi) }
}

public extension Double {
    /// Math.round: half up, like Kotlin's roundToLong.
    var roundL: Int { Int((self + 0.5).rounded(.down)) }
}

public extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var isBlank: Bool { trimmed.isEmpty }
    func ifEmpty(_ s: String) -> String { isEmpty ? s : self }
    func ifBlank(_ s: String) -> String { isBlank ? s : self }
    func take(_ n: Int) -> String { String(prefix(max(0, n))) }
    func substringBefore(_ d: String) -> String { range(of: d).map { String(self[..<$0.lowerBound]) } ?? self }
    func substringAfter(_ d: String, _ missing: String? = nil) -> String { range(of: d).map { String(self[$0.upperBound...]) } ?? (missing ?? self) }
    func substringAfterLast(_ d: String) -> String { range(of: d, options: .backwards).map { String(self[$0.upperBound...]) } ?? self }
    func removePrefix(_ p: String) -> String { hasPrefix(p) ? String(dropFirst(p.count)) : self }
    /// Regex replace (NSRegularExpression syntax).
    func re(_ pattern: String, _ with: String, _ opts: NSRegularExpression.Options = []) -> String {
        guard let r = try? NSRegularExpression(pattern: pattern, options: opts) else { return self }
        return r.stringByReplacingMatches(in: self, range: NSRange(startIndex..., in: self), withTemplate: with)
    }
    func matches(_ pattern: String, _ opts: NSRegularExpression.Options = []) -> Bool {
        guard let r = try? NSRegularExpression(pattern: pattern, options: opts) else { return false }
        return r.firstMatch(in: self, range: NSRange(startIndex..., in: self)) != nil
    }
    /// The whole string matches.
    func fullMatch(_ pattern: String, _ opts: NSRegularExpression.Options = []) -> Bool { matches("^(?:" + pattern + ")$", opts) }
    /// Capture groups of the first match ("" for a group that didn't take part).
    func groups(_ pattern: String, _ opts: NSRegularExpression.Options = []) -> [String]? {
        guard let r = try? NSRegularExpression(pattern: pattern, options: opts),
              let m = r.firstMatch(in: self, range: NSRange(startIndex..., in: self)) else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: self).map { String(self[$0]) } ?? "" }
    }
}

public extension Array {
    func getOrNull(_ i: Int) -> Element? { i >= 0 && i < count ? self[i] : nil }
    func takeLast(_ n: Int) -> [Element] { Array(suffix(Swift.max(0, n))) }
}

public extension Sequence {
    func sumOf(_ f: (Element) -> Double) -> Double { reduce(0) { $0 + f($1) } }
    func sumOfInt(_ f: (Element) -> Int) -> Int { reduce(0) { $0 + f($1) } }
}
