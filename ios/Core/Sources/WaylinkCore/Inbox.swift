import Foundation

/// Something that needs the rider: overdue service, reserve fuel, missed calls, an expiring licence.
/// `go` says where tapping it leads: "sheet:<key>", "page:<name>" or "tab:<name>".
public struct InboxItem: Sendable, Hashable { public let icon, tone, title, desc, go: String }

public func inbox(_ s: AppState, _ f: Fmt, now: Int = nowMs()) -> [InboxItem] {
    let v = s.vehicle
    var out: [InboxItem] = []
    for r in sortedService(v, now: now) where r.st.status != .OK {
        let rv = rowValue(r.st, f)
        let over = r.st.status == .OVERDUE
        out.append(InboxItem(icon: r.item.icon, tone: over ? "red" : "amber", title: "\(r.item.name) \(over ? "is overdue" : "is due soon")", desc: "\(rv.v) \(rv.u)", go: "sheet:svc:\(r.item.id)"))
    }
    let fs = fuelStats(v, now: now)
    if fs.onReserve { out.append(InboxItem(icon: "fuel", tone: "red", title: "You’re on reserve", desc: "About \(f.num(fs.range)) km left", go: "page:fuel")) }
    let m = s.alerts.missed
    if let last = m.last { out.append(InboxItem(icon: "missed", tone: "red", title: plural(m.count, "missed call", "missed calls"), desc: "Last from \(last.name)", go: "tab:alerts")) }
    let w = s.alerts.wa
    if let last = w.last { out.append(InboxItem(icon: "chat", tone: "sage", title: plural(w.count, "WhatsApp message", "WhatsApp messages"), desc: "Last from \(last.name)", go: "tab:alerts")) }
    if let exp = s.profile.licenceExpiry, exp - now < 30 * DAY_MS { out.append(InboxItem(icon: "idcard", tone: "amber", title: "Your licence needs renewing", desc: dFull(exp), go: "page:profile")) }
    return out
}
