import Foundation

// MARK: - Times (dur, clock, tShort in views.js)

/// "24 min" or "1 h 21".
public func dur(_ sec: Double) -> String {
    let s = sec.roundL
    let h = s / 3600
    let m = (Double(s % 3600) / 60.0).roundL
    return h > 0 ? "\(h) h \(String(format: "%02d", m))" : "\(m) min"
}

/// A running clock: "4:07" or "1:02:09".
public func clock(_ sec: Double) -> String {
    let s = Int(max(0, sec.rounded(.down)))
    let h = s / 3600, m = (s % 3600) / 60, r = s % 60
    return (h > 0 ? "\(h):" + String(format: "%02d", m) : "\(m)") + ":" + String(format: "%02d", r)
}

/// "7:02 pm"
public func tShort(_ ts: Int, _ zone: TimeZone = .current) -> String {
    let t = clockOf(ts, zone)
    return "\((t.hour + 11) % 12 + 1):\(String(format: "%02d", t.minute)) \(t.hour < 12 ? "am" : "pm")"
}

// MARK: - Saving a ride

public extension Vehicle {
    /// Adds a recorded ride: numbered, newest first, and its distance goes on the odometer and both trips.
    func addRide(start: Int, end: Int, km: Double, top: Double, pts: [[Double]], zone: TimeZone = .current) -> Vehicle {
        let n = (rideNo > 0 ? rideNo : trips.count) + 1
        let sec = max(1.0, Double(end - start) / 1000.0)
        let trip = Trip(n: n, start: start, end: end, km: Double((km * 100).roundL) / 100, sec: sec, top: top,
                        avg: km / (sec / 3600), title: tripTitle(start, zone), pts: pts)
        var v = self
        v.rideNo = n
        v.trips = [trip] + trips
        return v.addDistance(km)
    }
}

/// The ride as GPX 1.1, for other map apps.
public func toGPX(_ t: Trip) -> String {
    func esc(_ x: String) -> String { x.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;") }
    let iso = ISO8601DateFormatter()
    iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let pts = t.pts.filter { $0.count >= 2 }.map { p -> String in
        let time = p.count > 2 && p[2] > 0 ? "<time>\(iso.string(from: Date(timeIntervalSince1970: p[2] / 1000)))</time>" : ""
        return "      <trkpt lat=\"\(String(format: "%.6f", p[0]))\" lon=\"\(String(format: "%.6f", p[1]))\">\(time)</trkpt>"
    }.joined(separator: "\n")
    return "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<gpx version=\"1.1\" creator=\"Waylink\" xmlns=\"http://www.topografix.com/GPX/1/1\">\n" +
        "  <trk><name>\(esc(t.title))</name>\n    <trkseg>\n\(pts)\n    </trkseg>\n  </trk>\n</gpx>\n"
}

// MARK: - The ride charts (ridePages in views.js)

/// One day on the calendar. `band` is 0…4 by distance; `future` days are drawn empty.
public struct Day: Sendable, Hashable { public let date: LocalDay; public let km: Double; public let rides, band: Int; public let future, today: Bool }
public struct WeekBar: Sendable { public let start: LocalDay; public let km: Double }
/// dow: 1 = Monday … 7 = Sunday.
public struct Weekday: Sendable { public let dow: Int; public let km: Double; public let rides: Int }

/// Twelve weeks of riding, Sunday first, ending this week. With no rides in that window `demo` is true and the
/// numbers come from a fixed example pattern, drawn faintly.
public struct RideCharts: Sendable {
    public let weeks: [[Day]]
    /// Month labels: week column and short month name.
    public let months: [(Int, String)]
    public let bars: [WeekBar]
    /// Axis top for the weekly bars: 20, 50 or the next hundred.
    public let nice: Int
    /// Monday to Sunday.
    public let weekdays: [Weekday]
    public let demo: Bool
}

private let MON3 = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
public func monShort(_ m: Int) -> String { MON3[m - 1] }

private func band(_ km: Double) -> Int { km <= 0 ? 0 : km < 15 ? 1 : km < 40 ? 2 : km < 80 ? 3 : 4 }

private struct Ride { let day: LocalDay; let dow: Int; let km: Double }

private func demoRides(_ start: LocalDay, _ today: LocalDay) -> [Ride] {
    var seed = 7
    func rnd() -> Double { seed = (seed * 9301 + 49297) % 233280; return Double(seed) / 233280.0 }
    var out: [Ride] = []
    var d = start
    while !(today < d) {
        let weekend = d.dayOfWeek == 6 || d.dayOfWeek == 7
        if rnd() < (weekend ? 0.5 : 0.22) { out.append(Ride(day: d, dow: d.dayOfWeek, km: Double((6 + rnd() * (d.dayOfWeek == 7 ? 70 : 28)).roundL))) }
        d = d.plusDays(1)
    }
    return out
}

public func rideCharts(_ trips: [Trip], now: Int = nowMs(), zone: TimeZone = .current) -> RideCharts {
    let today = LocalDay.of(now, zone)
    let sunIdx = today.dayOfWeek % 7 // Sunday = 0
    let start = today.minusDays(sunIdx + 7 * 11)
    let endMs = today.plusDays(1).startMs(zone)
    let real = trips.filter { $0.start >= 1 && $0.start < endMs }.map { t -> Ride in
        let d = LocalDay.of(t.start, zone)
        return Ride(day: d, dow: d.dayOfWeek, km: t.km.isFinite && t.km > 0 ? t.km : 0)
    }
    let demo = !real.contains { !($0.day < start) }
    let rides = demo ? demoRides(start, today) : real
    var kmBy: [LocalDay: Double] = [:], nBy: [LocalDay: Int] = [:]
    for r in rides { kmBy[r.day, default: 0] += r.km; nBy[r.day, default: 0] += 1 }

    var weeks: [[Day]] = [], months: [(Int, String)] = []
    var lastM = -1
    for w in 0..<12 {
        var col: [Day] = []
        for d in 0..<7 {
            let k = start.plusDays(w * 7 + d)
            if k.month != lastM && ((w == 0 && d == 0 && k.day <= 18) || k.day == 1) { months.append((w, MON3[k.month - 1])); lastM = k.month }
            let km = kmBy[k] ?? 0
            col.append(Day(date: k, km: km, rides: nBy[k] ?? 0, band: band(km), future: today < k, today: k == today))
        }
        weeks.append(col)
    }
    let bars = (0..<12).map { w -> WeekBar in let s0 = start.plusDays(w * 7); return WeekBar(start: s0, km: (0..<7).map { kmBy[s0.plusDays($0)] ?? 0 }.reduce(0, +)) }
    let wMax = max(1, bars.map(\.km).max() ?? 0)
    let nice = wMax <= 20 ? 20 : wMax <= 50 ? 50 : Int((wMax / 100).rounded(.up) * 100)
    let wd = (1...7).map { dow -> Weekday in let r = rides.filter { $0.dow == dow }; return Weekday(dow: dow, km: r.sumOf(\.km), rides: r.count) }
    return RideCharts(weeks: weeks, months: months, bars: bars, nice: nice, weekdays: wd, demo: demo)
}
