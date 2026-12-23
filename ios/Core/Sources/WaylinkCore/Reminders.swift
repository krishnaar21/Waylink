import Foundation

/// Phone reminders: what to tell the rider about, each with a `key` that changes only when the news does, so the
/// phone says it once. Android posts them as notifications; iOS schedules the same list as local notifications.
public struct Reminder: Sendable, Hashable { public let key, kind, title, text: String }

private let PAPERS = ["rc": "Registration (RC)", "insurance": "Insurance", "puc": "Pollution (PUC)", "licence": "Driving licence", "other": "Your document"]

public func dueReminders(_ s: AppState, now: Int = nowMs()) -> [Reminder] {
    if s.vehicles.isEmpty { return [] }
    let v = s.vehicle
    let f = Fmt(s.country.locale)
    var out: [Reminder] = []
    let fs = fuelStats(v)
    if fs.onReserve, let range = fs.range {
        let last = v.fuel.map(\.ts).max() ?? 0
        out.append(Reminder(key: "fuel:\(v.id):\(last)", kind: "fuel", title: "Fuel on reserve", text: "About \(f.num(range)) km left. Petrol pumps nearby are one tap away in Waylink."))
    }
    for r in sortedService(v, now: now) where r.st.status != .OK {
        let over = r.st.status == .OVERDUE
        out.append(Reminder(key: "svc:\(r.item.id):\(r.item.lastDate):\(r.st.status.rawValue)", kind: "service", title: "\(r.item.name) \(over ? "is overdue" : "is due soon")", text: dueSentence(r.st, f)))
    }
    for d in s.glove {
        guard let exp = d.expiry else { continue }
        let mine = d.slot.hasPrefix(v.id + ":") || d.slot.hasPrefix("rider:")
        if !mine { continue }
        let days = Int((Double(exp - now) / Double(DAY_MS)).rounded(.down))
        let bucket: String
        if days < 0 { bucket = "expired" } else if days <= 7 { bucket = "week" } else if days <= 30 { bucket = "month" } else { continue }
        let name = PAPERS[d.slot.substringAfter(":")] ?? "Your document"
        out.append(Reminder(key: "doc:\(d.slot):\(exp):\(bucket)", kind: "papers",
                            title: days < 0 ? "\(name) has expired" : days == 0 ? "\(name) expires today" : "\(name) expires in \(plural(days, "day", "days"))",
                            text: "Valid till \(dFull(exp)). Renew it, then update the copy in Papers."))
    }
    return out
}
