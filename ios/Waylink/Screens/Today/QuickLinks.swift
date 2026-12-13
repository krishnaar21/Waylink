import SwiftUI
import WaylinkCore

/// Quick links on Today, a grid of every place worth one tap. To drop a tile, take its key out of [ORDER].
/// [go] targets: "tab:<key>", "page:<key>", "record", "ride", else a sheet key.
enum QuickLinks {
    static let ORDER = ["log-fuel", "service", "parking", "pumps", "weather", "speed", "papers", "visit"]

    struct Link: Identifiable {
        let key, icon, title, sub, go: String
        var dot: Bool? = nil
        var id: String { key }
        /// The one-word name under the icon; [title] stays for screen readers.
        var short: String { SHORT[key] ?? title }
    }

    private static let SHORT = ["log-fuel": "Fuel", "service": "Service", "parking": "Parking", "pumps": "Pumps", "places": "Places", "rides": "Rides",
                                "papers": "Papers", "speed": "Speed", "visit": "Workshop", "hospitals": "Hospitals", "profile": "Rider"]

    /// The tile for [key] with its live subtitle, or nil when it doesn't apply on this phone.
    static func build(_ key: String, _ s: AppState, _ live: Live, _ f: Fmt, _ needPerms: Int) -> Link? {
        let v = s.vehicle
        switch key {
        case "ride": return Link(key: key, icon: "speed", title: "Ride mode", sub: live.link == .connected ? "Bike linked" : "Big, glanceable", go: "ride")
        case "record":
            if let r = live.rec { return Link(key: key, icon: "stop", title: "Recording", sub: "\(f.num(r.km, 1)) km so far", go: "tab:trips", dot: true) }
            return Link(key: key, icon: "play", title: "Record ride", sub: "Log this ride", go: "record")
        case "route": return Link(key: key, icon: "route", title: "Route", sub: live.nav != nil ? "En route" : "Plan a ride", go: "tab:route", dot: live.nav != nil ? true : nil)
        case "places": return Link(key: key, icon: "home", title: "Saved places", sub: s.places.isEmpty ? "Add home, work" : "\(s.places.count) saved", go: "tab:route")
        case "log-fuel":
            let fs = fuelStats(v)
            return Link(key: key, icon: "fuel", title: "Fuel", sub: fs.range.map { "≈\(f.num($0)) km left" } ?? "No fill-ups yet", go: "page:fuel", dot: fs.range != nil && fs.onReserve ? false : nil)
        case "pumps": return Link(key: key, icon: "fuel", title: "Petrol pumps", sub: "Nearest first", go: "nearby:fuel")
        case "hospitals": return Link(key: key, icon: "hospital", title: "Hospitals", sub: "Nearest first", go: "nearby:hospital")
        case "sos": return Link(key: key, icon: "sos", title: "SOS", sub: "Emergency · \(s.country.name)", go: "sos")
        case "parking": return Link(key: key, icon: "parking", title: "Parking", sub: v.parking.map { "Saved \(f.ago($0.ts))" } ?? "Save the spot", go: "parking")
        case "service":
            let vd = verdictOf(sortedService(v))
            return Link(key: key, icon: "wrench", title: "Service", sub: vd.over + vd.soon > 0 ? "\(vd.over + vd.soon) need care" : "All in order", go: "page:logbook",
                        dot: vd.over > 0 ? false : vd.soon > 0 ? nil : true)
        case "add-item": return Link(key: key, icon: "plus", title: "Service item", sub: "Add a reminder", go: "svc-edit:new")
        case "visit": return Link(key: key, icon: "doc", title: "Workshop visit", sub: "Log what was done", go: "rec:new")
        case "odo": return Link(key: key, icon: "gauge", title: "Odometer", sub: "\(f.num(v.odo.rounded())) km", go: "odo")
        case "trip-a": return Link(key: key, icon: "progress", title: "Trip A", sub: "\(f.num(v.tripA.km, 1)) km", go: "trip:A")
        case "rides": return Link(key: key, icon: "trips", title: "Rides", sub: "\(v.trips.count) logged", go: "tab:trips")
        case "alerts":
            let n = s.alerts.missed.count + s.alerts.wa.count
            return Link(key: key, icon: "alerts", title: "Alerts", sub: n > 0 ? "\(n) new" : "All clear", go: "tab:alerts", dot: n > 0 ? false : nil)
        case "papers":
            let n = s.glove.filter { $0.slot.hasPrefix(v.id) || $0.slot.hasPrefix("rider:") }.count
            return Link(key: key, icon: "folder", title: "Papers", sub: n > 0 ? "\(n) saved" : "RC, insurance, PUC", go: "glovebox")
        case "weather":
            var sub = "Next hours"
            if case .ready(let d) = live.weather { sub = "\(Int(d.temp.rounded()))° · \(d.place)" }
            return Link(key: key, icon: "wxPart", title: "Weather", sub: sub, go: "weather")
        case "garage": return Link(key: key, icon: "garage", title: "Garage", sub: s.vehicles.count == 1 ? "1 vehicle" : "\(s.vehicles.count) vehicles", go: "garage")
        case "bike-link":
            let sub = live.link == .connected ? "Connected" : live.link == .idle ? (v.bike.id != nil ? "Not connected" : "Pair once") : "Linking…"
            return Link(key: key, icon: "bt", title: "Bike link", sub: sub, go: "pair", dot: live.link == .connected ? true : nil)
        case "speed": return Link(key: key, icon: "alert", title: "Speed alert", sub: s.settings.speedAlert > 0 ? "\(s.settings.speedAlert) km/h" : "Off", go: "speed")
        case "turn-test": return Link(key: key, icon: "turnRight", title: "Test a turn", sub: "Check the arrow", go: "turn-test")
        case "profile": return Link(key: key, icon: "user", title: "Rider", sub: "Blood group, contacts", go: "page:profile")
        case "perms": return Link(key: key, icon: "shield", title: "Permissions", sub: needPerms == 0 ? "All set" : "\(needPerms) needed", go: "perms", dot: needPerms > 0 ? false : nil)
        default: return nil
        }
    }
}

/// Quick Actions: four round icons to a row with a short name, like a phone's home screen.
struct QuickLinksGrid: View {
    let go: (String) -> Void
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s
        let links = QuickLinks.ORDER.compactMap { QuickLinks.build($0, s, m.live, m.fmt(), Perms.needed(s, m)) }
        let rows = stride(from: 0, to: links.count, by: 4).map { Array(links[$0..<min($0 + 4, links.count)]) }
        VStack(spacing: 16) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    ForEach(row) { l in
                        VStack(spacing: 7) {
                            Circle().fill(c.inkA(0.07)).frame(width: 52, height: 52).overlay(Ic(l.icon, size: 23, tint: c.ink))
                                .overlay(alignment: .topTrailing) {
                                    if let d = l.dot { Circle().fill(d ? c.sage : c.red).frame(width: 8, height: 8).padding(2) }
                                }
                            Txt(l.short, T.rowSub.with(size: 12, lineHeight: 15), c.ink2, maxLines: 1)
                        }
                        .frame(maxWidth: .infinity)
                        .pressable(label: "\(l.title), \(l.sub)") { go(l.go) }
                    }
                    ForEach(0..<(4 - row.count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: 1) }
                }
            }
        }
        .padding(.vertical, 16).padding(.horizontal, 8)
        .card(22)
    }
}
