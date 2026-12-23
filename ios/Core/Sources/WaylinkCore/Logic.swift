import Foundation

/* The maths behind fuel, the logbook and trips. A line-for-line port of the Android core's Logic.kt. */

// MARK: - Vehicles

public func vehicleTitle(_ s: AppState, _ v: Vehicle? = nil) -> String {
    let v = v ?? s.vehicle
    return v.nickname.trimmed.ifEmpty(modelName(s, Catalog.model(v.model)))
}

public func modelName(_ s: AppState, _ m: BikeModel) -> String {
    s.country.rouser ? m.name.replacingOccurrences(of: "Pulsar", with: "Rouser") : m.name
}

public func defaultServiceItems(_ odo: Double = 0, now: Int = nowMs()) -> [ServiceItem] {
    let target: Double = odo < 750 ? 500 : odo < 5000 ? 5000 : odo < 10000 ? 10000 : ((odo / 5000).rounded(.down) + 1) * 5000
    return [
        ServiceItem(kind: "chain", name: "Chain clean & lube", icon: "chain", everyKm: 500, everyDays: 0, lastKm: odo, lastDate: now),
        ServiceItem(kind: "service", name: "Periodic service", icon: "wrench", everyKm: 5000, everyDays: 365, lastKm: odo, lastDate: now, milestone: true, targetKm: target),
        ServiceItem(kind: "oil", name: "Engine oil", icon: "drop", everyKm: 3000, everyDays: 182, lastKm: odo, lastDate: now),
        ServiceItem(kind: "brakes", name: "Brake pads check", icon: "brake", everyKm: 5000, everyDays: 182, lastKm: odo, lastDate: now),
        ServiceItem(kind: "tyres", name: "Tyre pressure", icon: "gauge", everyKm: 0, everyDays: 14, lastKm: odo, lastDate: now),
        ServiceItem(kind: "air", name: "Air filter", icon: "wind", everyKm: 10000, everyDays: 365, lastKm: odo, lastDate: now),
    ]
}

public func newVehicle(model: String = "ns200", nickname: String = "", plate: String = "", odo: Double = 0, colour: String = Catalog.COLOURS[0].hex, now: Int = nowMs()) -> Vehicle {
    let o = max(0, odo)
    return Vehicle(model: model, nickname: nickname, plate: plate, colour: colour, addedAt: now, odo: o,
                   tripA: TripMeter(km: 0, since: now), tripB: TripMeter(km: 0, since: now), service: defaultServiceItems(o, now: now))
}

public func freshState(now: Int = nowMs()) -> AppState {
    let v = newVehicle(now: now)
    return AppState(profile: Profile(avatar: "a\(1 + (now % 11))", since: now), vehicles: [v], active: v.id)
}

// MARK: - Odometer

private func round1(_ x: Double) -> Double { Double((x * 10).roundL) / 10 }
private func round2(_ x: Double) -> Double { Double((x * 100).roundL) / 100 }

public extension Vehicle {
    func addDistance(_ km: Double) -> Vehicle {
        guard km > 0 else { return self }
        var v = self
        v.odo = round1(odo + km)
        v.tripA.km = round2(tripA.km + km)
        v.tripB.km = round2(tripB.km + km)
        return v
    }
}

// MARK: - Fuel (full tank to full tank)

public struct Tank: Sendable, Hashable { public let ts: Int; public let id: String; public let dist, litres, kmpl: Double }
public struct Last30: Sendable, Hashable { public let count: Int; public let litres, cost: Double }

public struct FuelStats: Sendable {
    public let tank, reserve: Double
    public let tanks: [Tank]
    /// km/L over the last three full tanks.
    public let avg, lifetime, lastTank, litresLeft, sinceFull, range: Double?
    /// 0…6, like the cluster's fuel gauge.
    public let bars: Int?
    public let costPerKm: Double?
    public let totalSpent: Double
    public let onReserve: Bool
    public let last30: Last30
}

public func fuelStats(_ v: Vehicle, now: Int = nowMs()) -> FuelStats {
    let m = Catalog.model(v.model)
    let tank = m.tank
    let list = v.fuel.enumerated().sorted { a, b in
        a.element.odo != b.element.odo ? a.element.odo < b.element.odo : a.element.ts != b.element.ts ? a.element.ts < b.element.ts : a.offset < b.offset
    }.map(\.element)
    var tanks: [Tank] = []
    var lastFullIdx = -1
    for (i, e) in list.enumerated() where e.full {
        if lastFullIdx >= 0 {
            let prev = list[lastFullIdx]
            let dist = e.odo - prev.odo
            var litres = 0.0
            for j in (lastFullIdx + 1)...i { litres += list[j].litres }
            if dist > 1 && litres > 0 {
                let kmpl = dist / litres
                if kmpl > 3 && kmpl < 120 { tanks.append(Tank(ts: e.ts, id: e.id, dist: dist, litres: litres, kmpl: kmpl)) }
            }
        }
        lastFullIdx = i
    }
    let last3 = tanks.takeLast(3)
    let avg: Double? = last3.isEmpty ? nil : last3.sumOf(\.dist) / last3.sumOf(\.litres)
    let lifetime: Double? = tanks.isEmpty ? nil : tanks.sumOf(\.dist) / tanks.sumOf(\.litres)
    let lastTank = tanks.last?.kmpl

    var litresLeft: Double? = nil
    var sinceFull: Double? = nil
    if let lastFull = list.last(where: { $0.full }) {
        sinceFull = max(0, v.odo - lastFull.odo)
        if let avg {
            let topUps = list.filter { !$0.full && $0.odo > lastFull.odo }.sumOf(\.litres)
            litresLeft = min(tank, max(0, tank + topUps - sinceFull! / avg))
        }
    }
    let range: Double? = (litresLeft != nil && avg != nil) ? litresLeft! * avg! : nil
    let bars: Int? = litresLeft.map { $0 <= 0 ? 0 : max(1, Int(($0 / tank * 6 + 1e-9).rounded(.down))) }

    var costPerKm: Double? = nil
    if list.count > 1 {
        let span = list.last!.odo - list.first!.odo
        let spent = list.dropFirst().sumOf(\.cost)
        if span > 0 { costPerKm = spent / span }
    }
    let r30 = list.filter { $0.ts >= now - 30 * DAY_MS }
    return FuelStats(tank: tank, reserve: m.reserve, tanks: tanks, avg: avg, lifetime: lifetime, lastTank: lastTank,
                     litresLeft: litresLeft, sinceFull: sinceFull, range: range, bars: bars, costPerKm: costPerKm,
                     totalSpent: list.sumOf(\.cost), onReserve: litresLeft != nil && litresLeft! <= m.reserve,
                     last30: Last30(count: r30.count, litres: r30.sumOf(\.litres), cost: r30.sumOf(\.cost)))
}

// MARK: - Logbook

public enum Due: String, Sendable { case OK, SOON, OVERDUE
    var rank: Int { switch self { case .OVERDUE: 0; case .SOON: 1; case .OK: 2 } }
}

public struct ServiceStatus: Sendable {
    public let dueKm, remKm: Double?
    public let dueDate: Int?
    public let remDays: Int?
    public let overdueKm: Double
    public let overdueDays: Int
    public let status: Due
    /// 0…1, how much of the interval is used up.
    public let frac: Double
    /// True when time, not distance, is the closer limit.
    public let byTime: Bool
    public init(dueKm: Double?, remKm: Double?, dueDate: Int?, remDays: Int?, overdueKm: Double, overdueDays: Int, status: Due, frac: Double, byTime: Bool) {
        self.dueKm = dueKm; self.remKm = remKm; self.dueDate = dueDate; self.remDays = remDays
        self.overdueKm = overdueKm; self.overdueDays = overdueDays; self.status = status; self.frac = frac; self.byTime = byTime
    }
}

public func serviceStatus(_ odo: Double, _ item: ServiceItem, now: Int = nowMs()) -> ServiceStatus {
    var dueKm: Double? = nil, remKm: Double? = nil, fracKm = 0.0
    if item.milestone, let t = item.targetKm {
        dueKm = t
        let span: Double = t <= 750 ? 500 : 5000
        remKm = t - odo
        fracKm = 1 - remKm! / span
    } else if let fk = item.firstKm {
        dueKm = fk
        remKm = fk - odo
        let span = max(fk - item.lastKm, max(item.everyKm, 1))
        fracKm = 1 - remKm! / span
    } else if item.everyKm > 0 {
        dueKm = item.lastKm + item.everyKm
        remKm = dueKm! - odo
        fracKm = (odo - item.lastKm) / item.everyKm
    }
    var dueDate: Int? = nil, remDays: Int? = nil, fracT = 0.0
    if let fd = item.firstDate, !item.milestone {
        dueDate = fd
        remDays = Int((Double(fd - now) / Double(DAY_MS)).rounded(.up))
        let span = max(fd - item.lastDate, max(item.everyDays, 1) * DAY_MS)
        fracT = 1 - Double(fd - now) / Double(span)
    } else if item.everyDays > 0 && !item.milestone {
        dueDate = item.lastDate + item.everyDays * DAY_MS
        remDays = Int((Double(dueDate! - now) / Double(DAY_MS)).rounded(.up))
        fracT = Double(now - item.lastDate) / Double(item.everyDays * DAY_MS)
    }
    let overdueKm = (remKm ?? 0) < 0 ? -remKm! : 0
    let overdueDays = (remDays ?? 0) < 0 ? -remDays! : 0
    let overdue = overdueKm > 0 || overdueDays > 0
    let soonKm = remKm != nil && (item.everyKm > 0 || item.firstKm != nil) && remKm! <= max(50.0, item.milestone ? 200.0 : 0.15 * item.everyKm)
    let soonDays = remDays != nil && Double(remDays!) <= min(21.0, max(2.0, Double(item.everyDays) * 0.15))
    let status: Due = overdue ? .OVERDUE : (soonKm || soonDays) ? .SOON : .OK
    return ServiceStatus(dueKm: dueKm, remKm: remKm, dueDate: dueDate, remDays: remDays, overdueKm: overdueKm, overdueDays: overdueDays,
                         status: status, frac: max(0, min(1, max(fracKm, fracT))), byTime: fracT > fracKm)
}

public extension ServiceItem {
    func markDone(_ odo: Double, now: Int = nowMs()) -> ServiceItem {
        var next = targetKm
        if milestone {
            let t = targetKm ?? 0
            next = t <= 750 ? 5000 : t <= 5000 ? 10000 : odo + 5000
        }
        var c = self
        c.lastKm = odo; c.lastDate = now; c.targetKm = next; c.firstKm = nil; c.firstDate = nil
        return c
    }
}

public struct ServiceRow: Sendable { public let item: ServiceItem; public let st: ServiceStatus }

/// Most urgent first: overdue, then due soon, then the most used-up.
public func sortedService(_ v: Vehicle, now: Int = nowMs()) -> [ServiceRow] {
    v.service.map { ServiceRow(item: $0, st: serviceStatus(v.odo, $0, now: now)) }
        .enumerated()
        .sorted { a, b in
            let ra = a.element.st.status.rank, rb = b.element.st.status.rank
            if ra != rb { return ra < rb }
            if a.element.st.frac != b.element.st.frac { return a.element.st.frac > b.element.st.frac }
            return a.offset < b.offset
        }.map(\.element)
}

public func needsYou(_ v: Vehicle, now: Int = nowMs()) -> Int { v.service.filter { serviceStatus(v.odo, $0, now: now).status != .OK }.count }

/// The Today card's one-word verdict on the bike's care.
public struct Verdict: Sendable { public let word, line: String; public let tone: Due?; public let over, soon, ok: Int; public let bar: [Due] }

private let WORDS = ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"]
private func word(_ n: Int) -> String { WORDS.getOrNull(n) ?? String(n) }

public func verdictOf(_ list: [ServiceRow]) -> Verdict {
    let over = list.filter { $0.st.status == .OVERDUE }.count
    let soon = list.filter { $0.st.status == .SOON }.count
    let ok = list.count - over - soon
    let bar = list.map(\.st.status)
    if over > 0 { return Verdict(word: "Needs care", line: over == 1 ? "One job is overdue." : "\(word(over)) jobs are overdue.", tone: .OVERDUE, over: over, soon: soon, ok: ok, bar: bar) }
    if soon > 0 { return Verdict(word: "Almost due", line: soon == 1 ? "One job is due soon. The rest look good." : "\(word(soon)) jobs are due soon.", tone: .SOON, over: over, soon: soon, ok: ok, bar: bar) }
    return Verdict(word: "Road-ready", line: "Everything is in good shape.", tone: nil, over: over, soon: soon, ok: ok, bar: bar)
}

// MARK: - Trips

public func haversine(_ a: [Double], _ b: [Double]) -> Double {
    let r = 6371e3, toR = Double.pi / 180
    let dLat = (b[0] - a[0]) * toR, dLng = (b[1] - a[1]) * toR
    let x = pow(sin(dLat / 2), 2) + cos(a[0] * toR) * cos(b[0] * toR) * pow(sin(dLng / 2), 2)
    return 2 * r * asin(sqrt(x))
}

public func tripTitle(_ ts: Int, _ zone: TimeZone = .current) -> String {
    let h = clockOf(ts, zone).hour
    return h < 5 ? "Night ride" : h < 12 ? "Morning ride" : h < 17 ? "Afternoon ride" : h < 21 ? "Evening ride" : "Night ride"
}

public struct PeriodStats: Sendable { public let km: Double; public let rides: Int; public let sec, top: Double }

public func periodStats(_ trips: [Trip], from: Int) -> PeriodStats {
    let t = trips.filter { $0.start >= from }
    return PeriodStats(km: t.sumOf(\.km), rides: t.count, sec: t.sumOf(\.sec), top: t.map(\.top).max() ?? 0)
}

/// Monday 00:00 of the week containing `now`.
public func weekStart(_ now: Int = nowMs(), _ zone: TimeZone = .current) -> Int {
    let d = LocalDay.of(now, zone)
    return d.minusDays(d.dayOfWeek - 1).startMs(zone)
}

// MARK: - Logbook wording (everyText, rowValue, dueSentence in views.js)

/// "every 3,000 km or 6 months", or "next at 15,000 km" for milestone services.
public func everyText(_ it: ServiceItem, _ f: Fmt) -> String {
    if it.milestone { return "next at \(f.num(it.targetKm)) km" }
    let k = it.everyKm > 0 ? "\(f.num(it.everyKm)) km" : ""
    let months = it.everyDays >= 28 ? (Double(it.everyDays) / 30.4).roundL : 0
    let t: String = it.everyDays <= 0 ? "" : months > 0 ? plural(months, "month", "months") : it.everyDays % 7 == 0 ? plural(it.everyDays / 7, "week", "weeks") : plural(it.everyDays, "day", "days")
    return "every " + [k, t].filter { !$0.isEmpty }.joined(separator: " or ")
}

/// The big number on a service row and its unit ("km overdue", "days").
public struct RowValue: Sendable { public let v, u: String; public let red: Bool }

public func rowValue(_ st: ServiceStatus, _ f: Fmt) -> RowValue {
    if st.status == .OVERDUE && st.overdueKm > 0 { return RowValue(v: f.short(st.overdueKm), u: "km overdue", red: true) }
    if st.status == .OVERDUE { return RowValue(v: f.short(Double(st.overdueDays)), u: st.overdueDays == 1 ? "day overdue" : "days overdue", red: true) }
    if st.byTime || st.remKm == nil { return RowValue(v: f.short(st.remDays.map(Double.init)), u: st.remDays == 1 ? "day" : "days", red: false) }
    return RowValue(v: f.short(st.remKm), u: "km", red: false)
}

/// Keep the last two words together so a line never ends on a lone word.
private func nb(_ s: String) -> String { s.re(" (\\S+)$", "\u{00A0}$1") }

public func dueSentence(_ st: ServiceStatus, _ f: Fmt, _ zone: TimeZone = .current) -> String {
    if st.status == .OVERDUE {
        var parts: [String] = []
        if st.overdueKm > 0 { parts.append("\(f.num(st.overdueKm)) km") }
        if st.overdueDays > 0 { parts.append(plural(st.overdueDays, "day", "days")) }
        return "Overdue by \(parts.joined(separator: " and ")). Do it on your next stop."
    }
    let km = st.remKm.map { "in \(f.num($0)) km" }
    let days = (st.remDays != nil && st.dueDate != nil) ? "by \(dShort(st.dueDate!, zone))" : nil
    if let km, let days { return nb("Due \(st.byTime ? "\(days) or \(km)" : "\(km) or \(days)"), whichever comes first.") }
    return nb("Due \(km != nil ? "\(km!), at \(f.num(st.dueKm)) km" : (days ?? "")).")
}

/// Average km a day over the last 30 days of recorded rides, for back-dating a job.
public func kmPerDay(_ v: Vehicle, now: Int = nowMs()) -> Double { periodStats(v.trips, from: now - 30 * DAY_MS).km / 30 }

/// Icons a custom reminder can wear, in picker order. All are in the app's icon set.
public let SERVICE_ICONS = ["wrench", "chain", "drop", "brake", "gauge", "tire", "wind", "battery", "bolt", "fuel",
                            "thermo", "flask", "drops", "spec", "layers", "shield", "doc", "bike", "signal", "sparkles"]

/// Service spend for a chart: by year, or by month when every visit falls within the last 18 months.
public struct Spend: Sendable { public let buckets: [(String, Double)]; public let monthly: Bool; public let total: Double; public let perKm: Double? }

public func serviceSpend(_ records: [ServiceRecord], _ zone: TimeZone = .current) -> Spend? {
    let paid = records.filter { $0.cost > 0 }.sorted { $0.date < $1.date }
    if paid.count < 2 { return nil }
    let dates = paid.map { LocalDay.of($0.date, zone) }
    let first = dates.first!, last = dates.last!
    let months = (last.year - first.year) * 12 + (last.month - first.month)
    let monthly = months < 18
    var buckets: [(String, Double)] = []
    if monthly {
        let short = DateFormatter().shortMonthSymbols ?? ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        var m = first.withDay(1)
        let end = last.withDay(1)
        while !(end < m) {
            let sum = paid.indices.filter { dates[$0].year == m.year && dates[$0].month == m.month }.map { paid[$0].cost }.reduce(0, +)
            buckets.append((short[m.month - 1], sum))
            m = m.plusMonths(1)
        }
        buckets = buckets.takeLast(12)
    } else {
        buckets = (first.year...last.year).map { y in (String(y), paid.indices.filter { dates[$0].year == y }.map { paid[$0].cost }.reduce(0, +)) }.takeLast(6)
    }
    let span = (paid.map(\.odo).max() ?? 0) - (paid.map(\.odo).min() ?? 0)
    let total = paid.sumOf(\.cost)
    return Spend(buckets: buckets, monthly: monthly, total: total, perKm: span >= 500 ? total / span : nil)
}
