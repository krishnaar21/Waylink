import Foundation

/// Number and time wording, matching web-v0/js/views.js (num, short, big, tripv, ago).
/// Indian locales group as 12,34,567 like the browser does for en-IN.
public struct Fmt: Sendable {
    let indian: Bool
    public init(_ locale: String = "en-IN") { indian = locale.hasSuffix("IN") }

    /// Grouped number with exactly `d` decimals, or an em dash for missing values.
    public func num(_ n: Double?, _ d: Int = 0) -> String {
        guard let n, !n.isNaN, n.isFinite else { return "—" }
        let dec = NSDecimalNumber(value: n).rounding(accordingToBehavior: NSDecimalNumberHandler(roundingMode: .plain, scale: Int16(d), raiseOnExactness: false, raiseOnOverflow: false, raiseOnUnderflow: false, raiseOnDivideByZero: false))
        let neg = dec.compare(NSDecimalNumber.zero) == .orderedAscending
        let absv = neg ? dec.multiplying(by: NSDecimalNumber(value: -1)) : dec
        let plain = Fmt.plain(absv, d)
        let int = plain.substringBefore(".")
        let frac = d > 0 ? "." + plain.substringAfter(".", "") : ""
        let nonZero = int != "0" || frac.contains { ("1"..."9").contains($0) }
        return (neg && nonZero ? "-" : "") + group(int) + frac
    }
    public func num(_ n: Int, _ d: Int = 0) -> String { num(Double(n), d) }

    /// A decimal as plain digits with exactly `d` decimals (no exponent).
    static func plain(_ v: NSDecimalNumber, _ d: Int) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.numberStyle = .decimal; f.usesGroupingSeparator = false
        f.minimumFractionDigits = d; f.maximumFractionDigits = d; f.minimumIntegerDigits = 1
        f.roundingMode = .halfUp
        return f.string(from: v) ?? "0"
    }

    private func group(_ digits: String) -> String {
        if digits.count <= 3 { return digits }
        let last3 = String(digits.suffix(3))
        var rest = String(digits.dropLast(3))
        let size = indian ? 2 : 3
        var parts: [String] = []
        while rest.count > size { parts.insert(String(rest.suffix(size)), at: 0); rest = String(rest.dropLast(size)) }
        if !rest.isEmpty { parts.insert(rest, at: 0) }
        return (parts + [last3]).joined(separator: ",")
    }

    private func trunc(_ x: Double, _ d: Int) -> Double { let p = pow(10.0, Double(d)); return (x * p + 1e-9).rounded(.down) / p }
    private func stripped(_ v: Double) -> String {
        var s = Fmt.plain(NSDecimalNumber(value: v), 2)
        if s.contains(".") { while s.hasSuffix("0") { s.removeLast() }; if s.hasSuffix(".") { s.removeLast() } }
        return s
    }
    private func sig3(_ x: Double) -> String {
        let v = x >= 100 ? trunc(x, 0) : x >= 10 ? trunc(x, 1) : trunc(x, 2)
        return stripped(v)
    }

    /// Compact for big values: 12.2K, 1.4 L, 2.1 Cr. Small values stay whole.
    public func short(_ n: Double?) -> String {
        guard let n, !n.isNaN else { return "—" }
        let a = abs(n)
        let sg = n < 0 ? "−" : ""
        if a < 1e4 { return a > 0 && a < 1 ? num(n, 1) : sg + num(a.rounded(.down)) }
        let steps: [(Double, String)] = indian ? [(1e7, " Cr"), (1e5, " L"), (1e3, "K")] : [(1e9, "B"), (1e6, "M"), (1e3, "K")]
        for (v, u) in steps where a >= v { return sg + sig3(a / v) + u }
        return sg + num(a.rounded(.down))
    }

    /// Odometer: grouped up to 99,999, compact above.
    public func big(_ n: Double?) -> String {
        guard let n, !n.isNaN, abs(n) >= 100_000 else { return num(n) }
        let f = (n / 1000).rounded(.down) * 1000
        let steps: [(Double, String)] = indian ? [(1e7, "Cr"), (1e5, "L"), (1e3, "K")] : [(1e9, "B"), (1e6, "M"), (1e3, "K")]
        for (v, u) in steps where f >= v { return stripped(f / v) + u }
        return num(f)
    }

    /// Trip meters: one decimal while small, whole km from 1,000, compact from 10,000.
    public func tripv(_ km: Double) -> String { km < 1000 ? num(km, 1) : short(km) }

    public func ago(_ ts: Int, _ now: Int = nowMs()) -> String {
        let m = (Double(now - ts) / 60000.0).roundL
        if m < 1 { return "just now" }
        if m < 60 { return "\(m) min ago" }
        let h = (Double(m) / 60.0).roundL
        if h < 24 { return "\(h) h ago" }
        let d = (Double(h) / 24.0).roundL
        return d == 1 ? "yesterday" : "\(d) days ago"
    }
}

private let MON = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec"]
private let WDAY = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

/// "16 Jul", like en-IN toLocaleDateString with day and short month (September is "Sept").
public func dShort(_ ts: Int, _ zone: TimeZone = .current) -> String { let d = LocalDay.of(ts, zone); return "\(d.day) \(MON[d.month - 1])" }
/// "Sun, 8 Nov"
public func dMed(_ ts: Int, _ zone: TimeZone = .current) -> String { let d = LocalDay.of(ts, zone); return "\(WDAY[d.dayOfWeek - 1]), \(d.day) \(MON[d.month - 1])" }
/// "14 Mar 2035"
public func dFull(_ ts: Int, _ zone: TimeZone = .current) -> String { let d = LocalDay.of(ts, zone); return "\(d.day) \(MON[d.month - 1]) \(d.year)" }
/// "Sept 2025"
public func dMonthYear(_ ts: Int, _ zone: TimeZone = .current) -> String { let d = LocalDay.of(ts, zone); return "\(MON[d.month - 1]) \(d.year)" }

public func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }

/// First name if the full name is too long for a row.
public func shortName(_ n: String) -> String {
    let t = n.trimmed.re("\\s+", " ")
    if t.count <= 14 { return t }
    let f = t.split(separator: " ").first.map(String.init) ?? t
    return f.count <= 14 ? f : f.take(13) + "…"
}
