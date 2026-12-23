import SwiftUI
import WaylinkCore

private let WEEKDAYS = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
private let MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

/// The Today tab, a port of today() in web-v0/js/views.js (Android TodayScreen.kt).
struct TodayScreen: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt()
        let v = s.vehicle
        let list = sortedService(v)
        let verdict = verdictOf(list)
        let fs = fuelStats(v)
        let line = fs.onReserve ? "On reserve, about \(f.num(fs.range)) km left." + (verdict.over + verdict.soon > 0 ? " \(verdict.line)" : "") : verdict.line
        let urgent = Array(list.filter { $0.st.status != .OK }.prefix(4))
        let missed = s.alerts.missed
        let now = Date(), cal = Calendar.current
        let weekday = WEEKDAYS[cal.component(.weekday, from: now) - 1]
        Page(bottom: TABBAR_H) {
            // Header (Krishna, 2026-12-13): "Sun, 13 Dec · 27° clear" over "Hi, Krishna"; search, bell and SOS on the right.
            let hello = hiName(s.profile.name)
            let w: Weather.Data? = { switch live.weather { case .ready(let x): return x; case .loading(let x): return x; default: return nil } }()
            let wx = w.map { "\(Int($0.temp.rounded()))° \(Weather.wmo($0.code, day: $0.day).0.lowercased())" }
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    if s.sample || live.simulated || live.scenario != nil { DemoPill() }
                    else { DateRoll(date: "\(String(weekday.prefix(3))), \(cal.component(.day, from: now)) \(String(MONTHS[cal.component(.month, from: now) - 1].prefix(3)))", weather: wx) }
                    Txt(hello, T.title, c.ink, maxLines: 1).accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                let news = s.alerts.missed.count + s.alerts.wa.count
                // No ride pill on Today (Krishna, 12-21): the Ride tab and the bike card already show a running ride.
                HeadCircle(icon: "bell", label: news > 0 ? "Alerts, \(news) new" : "Alerts", pip: news > 0) { nav.goTab(.alerts) }
                    .accessibilityIdentifier("bell")
                CircleBtn("sos", "Emergency SOS", tint: c.red) { nav.openSheet("sos") }
            }
            .padding(.leading, 16).padding(.trailing, 6)
            .stickyInfo(hello, end: AnyView(CircleBtn("sos", "Emergency SOS", tint: c.red) { nav.openSheet("sos") }))
            AttentionChip { nav.openKey($0) }
            if let sc = live.scenario { Gap(26); PreviewBar(kind: sc) { m.setScenario(nil) } }
            // Riding: the next turn (or the ride being recorded) with End, above the bike card (Krishna, 12-22).
            let riding = live.nav != nil || live.rec != nil
            if riding {
                Gap(live.scenario != nil ? 10 : 26)
                RidingRow(live: live, open: { nav.page = nil; nav.goTab(.ride) },
                          end: { nav.openSheet(live.nav != nil ? "nav-end" : "rec-end") })
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
            Gap(live.scenario != nil || riding ? 14 : 20)
            // The bike card: name, link and a sentence of lifetime numbers, with the shortcuts in a tray at its foot.
            BikeCard(fs: fs)
            if s.settings.fuelNudge, let range = fs.range, fs.onReserve || range < 50 {
                Gap(20)
                FuelNudge(range: range, f: f, browse: { nav.openKey("nearby:fuel") }, go: { nav.openKey("fuel-go") })
            }
            // Needs you: what's due, then missed calls, in one card with grey icons and one action each.
            let rows = Array((urgent.isEmpty ? list : urgent).prefix(urgent.isEmpty ? 2 : 3))
            Gap(20)
            NeedsYou(title: urgent.isEmpty && missed.isEmpty ? "Coming up" : "Needs you", count: urgent.count + (missed.isEmpty ? 0 : 1), rows: rows, missed: missed, f: f, verdictLine: verdict.over + verdict.soon > 0 ? line : nil)
            if DummyAds.top(s) { AdBanner(slot: 0) { nav.openKey(DummyAds.REMOVE) }.padding(.top, 12) }
            Gap(20)
            WeekCard(fs: fs)
            Gap(20)
            Readings(fs: fs)
            if DummyAds.top(s) { AdBanner(slot: 5) { nav.openKey(DummyAds.REMOVE) }.padding(.top, 34) }
            Gap(24)
            Txt("No account needed. Your data is private and never sold.", T.note, c.ink3).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
    }
}

/// "Hi, Krishna"; just "Hi" without a name (Krishna, 2026-12-13).
func hiName(_ name: String) -> String {
    let first = name.trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) ?? ""
    return first.isEmpty ? "Hi there" : "Hi, \(first)"
}

/// A card title inside the card: small grey words on the left, a link or count on the right.
struct CardTitle<Right: View>: View {
    let title: String
    /// A header band across the card's top (Krishna, 12-13): a faint fill edge to edge with a line under it. It bleeds
    /// out of the card's 16 padding, and the card's clip rounds its top corners. Off for a title in the middle of a card.
    var band = true
    @ViewBuilder var right: () -> Right
    @Environment(\.w) private var c
    init(_ title: String, band: Bool = true, @ViewBuilder right: @escaping () -> Right) { self.title = title; self.band = band; self.right = right }
    var body: some View {
        let row = HStack(spacing: 6) {
            // The bike name's style on the left (Krishna, 12-13); the right side is always HeadNote.
            Txt(title, band ? T.rowTitle.with(size: 15, weight: 520, lineHeight: 20) : T.rowSub.with(weight: 600), band ? c.ink : c.ink3, maxLines: 1).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            right()
        }
        if band {
            row.padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 46)
                .background(Rectangle().fill(c.inkA(c.dark ? 0.014 : 0.008))) // a shape, so its corners stay square (like the tray)
                .overlay(alignment: .bottom) { Rectangle().fill(c.inkA(0.06)).frame(height: 1) }
                .padding(.horizontal, -16).padding(.top, -16)
                .padding(.bottom, 14)
        } else {
            row.padding(.bottom, 10)
        }
    }
}
/// The one style for a card header's right side (Krishna, 12-13): a link, a note or a help icon, all grey and the
/// same size.
struct HeadNote: View {
    let text: String?
    var icon: String? = nil
    var action: (() -> Void)? = nil
    @Environment(\.w) private var c
    init(_ text: String?, icon: String? = nil, action: (() -> Void)? = nil) { self.text = text; self.icon = icon; self.action = action }
    var body: some View {
        let v = HStack(spacing: 4) {
            if let text { Txt(text, T.rowSub.with(size: 14.5, weight: 500), c.ink3, maxLines: 1) }
            if let icon { Ic(icon, size: 18, tint: c.ink3) }
        }
        if let action { v.padding(.vertical, 6).contentShape(Rectangle()).pressable(label: text ?? "About", action: action) } else { v }
    }
}
extension CardTitle where Right == EmptyView { init(_ title: String, band: Bool = true) { self.init(title, band: band) { EmptyView() } } }

/// Bold numbers inside a grey sentence ("12,480 km in 86 rides, averaging 41.2 km/L.").
func sentence(_ parts: [(String, Bool)], ink: Color, grey: Color, size: CGFloat = 17) -> Text {
    parts.reduce(Text("")) { t, p in
        t + Text(verbatim: p.0).font(.system(size: size, weight: p.1 ? .semibold : .regular)).foregroundColor(p.1 ? ink : grey)
    }
}

private struct BikeCard: View {
    let fs: FuelStats
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, veh = s.vehicle, f = m.fmt(), cur = s.country.cur
        // Easier to scan (Krishna, 12-13): the name with one chevron, three short lines of numbers under it and the
        // bike on the right; then the link state with its button on the right; then the shortcuts tray.
        VStack(spacing: 0) {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Txt(vehicleTitle(s), T.rowTitle.with(size: 18, weight: 550, lineHeight: 22), c.ink, maxLines: 1)
                        Image(systemName: "chevron.down").font(.system(size: 14, weight: .bold)).foregroundStyle(c.ink2).accessibilityHidden(true) // one thick chevron (Krishna, 12-13)
                    }
                    .contentShape(Rectangle())
                    .pressable(label: "Switch vehicle") { nav.openSheet("garage") }
                    // Grey labels in one column, black values in the next (Krishna, 12-13: mixed colours were hard to read).
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
                        ForEach(Array(lifetimeLines(veh: veh, fs: fs, f: f, cur: cur).enumerated()), id: \.offset) { _, kv in
                            GridRow {
                                Txt(kv.0, T.row.with(size: 15), c.ink3, maxLines: 1)
                                Txt(kv.1, T.row.with(size: 15, weight: 600), c.ink, maxLines: 1)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                BikeArt(radius: 0, colour: veh.colour, photo: veh.photo, bare: true).frame(width: 104, height: 90)
                    .pressable(label: "Bike page") { nav.goTab(.bike) }
            }
            Hairline().padding(.top, 14)
            if veh.display { BikeLinkLine().padding(.vertical, 10) }
            else { Txt(veh.plate.isBlank ? modelName(s, s.model) : veh.plate, T.rowSub, c.ink3, maxLines: 1).padding(.vertical, 12) }
        }
        .padding(.horizontal, 16).padding(.top, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The tray runs flush to the card's sides and bottom, square on top (r35).
        Tray()
        }
        .card(20)
    }
}

/// Lifetime numbers as three label / value lines: distance and rides, mileage, fuel spend.
private func lifetimeLines(veh: Vehicle, fs: FuelStats, f: Fmt, cur: String) -> [(String, String)] {
    let rides = veh.trips.count
    var out: [(String, String)] = [("Ridden", "\(f.num(veh.odo)) km" + (rides > 0 ? " · \(rides == 1 ? "1 ride" : "\(rides) rides")" : ""))]
    if let a = fs.lifetime ?? fs.avg { out.append(("Mileage", "\(f.num(a, 1)) km/L")) }
    if fs.totalSpent > 0 { out.append(("On fuel", "\(cur)\(f.short(fs.totalSpent))")) }
    return out
}

private func lifetimeParts(veh: Vehicle, fs: FuelStats, f: Fmt, cur: String) -> [(String, Bool)] {
    let rides = veh.trips.count
    var parts: [(String, Bool)] = [("\(f.num(veh.odo)) km", true)]
    if rides > 0 { parts += [(" in ", false), (rides == 1 ? "1 ride" : "\(rides) rides", true)] }
    if let a = fs.lifetime ?? fs.avg { parts += [(", averaging ", false), ("\(f.num(a, 1)) km/L", true)] }
    parts += [(".", false)]
    // Fuel spend on its own line (Krishna, 12-13).
    if fs.totalSpent > 0 { parts += [("\n", false)] }
    if fs.totalSpent > 0 { parts += [("\(cur)\(f.short(fs.totalSpent))", true), (" on fuel so far.", false)] }
    return parts
}

/// The link state under the bike name, and its one action as a small pill.
private struct BikeLinkLine: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var dim = false

    var body: some View {
        let s = m.s, live = m.live, st = live.link
        let connected = st == .connected
        let known = s.vehicle.bike.id != nil
        let busy = st == .connecting || st == .scanning || st == .reconnecting
        let title: String = {
            switch st {
            case .connected: return live.simulated ? "Connected · simulated" : "Connected"
            case .connecting: return "Connecting…"
            case .scanning: return "Pick your bike"
            case .reconnecting: return "Searching…"
            case .idle: return known ? "Not connected" : "No bike linked"
            }
        }()
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Dot(color: connected ? c.sage : busy ? c.amber.opacity(dim ? 0.35 : 1) : c.ink4, size: 8)
                Txt(title, T.row.with(size: 15, weight: 500), connected ? c.ink : c.ink2, maxLines: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .pressable(label: "Bike link details") { nav.openSheet("pair") }
            Group {
                if connected { Btn("Ride", kind: .accent, icon: "speed", small: true, compact: true) { m.openRideMode(true) } }
                else if busy { Btn(st == .connecting ? "Cancel" : "Stop", kind: .line, small: true, compact: true) { m.disconnect() } }
                else if known { Btn("Connect", kind: c.dark ? .line : .ink, icon: "bt", small: true, compact: true) { m.reconnect() } }
                else { Btn("Pair", kind: c.dark ? .line : .ink, icon: "bt", small: true, compact: true) { nav.openSheet("pair-intro") } }
            }
        }
        .onChange(of: busy, initial: true) { _, b in
            if b && !Motion.still { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { dim = true } } else { withAnimation(nil) { dim = false } }
        }
    }
}

/// The shortcuts in a tinted tray at the foot of the bike card: white tiles with an icon and a short name.
private struct Tray: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let rec = m.live.rec != nil
        // Record and Ride were one job (Krishna, 12-13): Start begins the ride (recording, then the riding screen); while
        // a ride is on, the same tile reads Ride and opens the riding screen. The freed tile finds pumps.
        let items: [(String, String, String)] = [
            rec ? ("speed", "Ride", "ride") : ("play", "Start", "rec-start"),
            ("fuel", "Fuel", "fuel:new"),
            ("pin", "Pumps", "nearby:fuel"),
            ("parking", "Park", "parking"),
            ("grid", "More", "quick"),
        ]
        HStack(spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                let (icon, name, go) = it
                let live = rec && go == "ride"
                VStack(spacing: 3) { // tighter icon-to-label (Krishna, 12-13)
                    Ic(icon, size: 21, tint: live ? c.onAccent : c.ink)
                    Txt(name, T.rowSub.with(size: 11.5, weight: 500), live ? c.onAccent : c.ink2, maxLines: 1)
                }
                .frame(maxWidth: .infinity).padding(.top, 12).padding(.bottom, 10)
                .background(live ? c.accent : (c.dark ? c.inkA(0.06) : c.raised), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .shadow(color: c.dark ? .clear : .black.opacity(0.05), radius: 1, y: 1)
                .contentShape(Rectangle())
                .pressable(label: name, scale: 0.94) { nav.openKey(go) }
                .accessibilityIdentifier(go == "quick" ? "tray-more" : "short-\(icon)")
            }
        }
        .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 14)
        .frame(maxWidth: .infinity)
        .trayBg()
    }
}

private struct DemoPill: View {
    @Environment(\.w) private var c
    @State private var dim = false
    var body: some View {
        HStack(spacing: 7) {
            Txt("Demo mode", T.subtitle.with(weight: 500), c.ink3)
            Dot(color: c.ink, size: 8).opacity(Motion.still ? 1 : (dim ? 0.25 : 1))
        }
        .onAppear { if !Motion.still { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { dim = true } } }
    }
}

/// A small amber chip under a page title when something needs the rider; tap to fix it.
struct AttentionChip: View {
    let open: (String) -> Void
    @EnvironmentObject var m: AppModel
    @Environment(\.w) private var c
    @State private var beat = 0

    var body: some View {
        let _ = beat
        Group {
            if let a = attentionOf(m.s, m.live, m) {
                let row = HStack(spacing: 0) {
                    Ic("alert", size: 15, tint: c.ink)
                    Spacer().frame(width: 7)
                    Txt(a.text, T.rowSub.with(size: 13), c.ink, maxLines: 1)
                    if !a.key.isEmpty { Spacer().frame(width: 6); Ic("chev", size: 13, tint: c.ink3) }
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(c.tintAmber, in: Capsule())
                .padding(.top, 14)
                if a.key.isEmpty { row } else { row.pressable(label: "\(a.text). Fix it") { open(a.key) } }
            }
        }
        .task {
            Perms.refresh { beat += 1 }
            while !Task.isCancelled { try? await Task.sleep(nanoseconds: 10_000_000_000); Perms.refresh { beat += 1 } }
        }
    }
}

/// A round header button like SOS beside it, with a red dot when something is new (the Today bell).
struct HeadCircle: View {
    let icon: String
    let label: String
    var pip = false
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        Ic(icon, size: 20, tint: c.ink)
            .frame(width: 42, height: 42)
            .background(c.raised, in: Circle())
            .overlay(alignment: .topTrailing) {
                if pip { Circle().fill(c.red).frame(width: 7, height: 7).padding(2).background(Circle().fill(c.raised)).offset(x: -6, y: 6) }
            }
            .pressable(label: label, scale: 0.92, action: action)
    }
}

/// The header's round search button, styled like the SOS one beside it.
struct SearchCircle: View {
    let onOpen: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        Magnifier(color: c.ink)
            .frame(width: 42, height: 42)
            .background(c.raised, in: Circle())
            .pressable(label: "Search", scale: 0.92, action: onOpen)
            .accessibilityIdentifier("search-open")
    }
}

/// "Evening, Krishna": the part of the day and the rider's first name; just "Good evening" without a name.
func greeting(_ name: String, hour: Int = Calendar.current.component(.hour, from: Date())) -> String {
    let part = (5...11).contains(hour) ? "Morning" : (12...16).contains(hour) ? "Afternoon" : (17...21).contains(hour) ? "Evening" : "Night"
    let first = name.trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) ?? ""
    if first.isEmpty { return part == "Night" ? "Good night" : "Good \(part.lowercased())" }
    return "\(part), \(first)"
}

struct SearchLauncher: View {
    let onOpen: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 10) {
            Magnifier(color: c.ink3)
            Txt("Ask or search: service, fuel, papers…", T.input, c.ink4, maxLines: 1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).frame(height: 48)
        .background(c.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(c.line, lineWidth: 1))
        .pressable(label: "Search Waylink", scale: 0.985, action: onOpen)
    }
}

struct Magnifier: View {
    let color: Color
    var size: CGFloat = 18
    var line: CGFloat = 1.8
    /// The bar's round button (Krishna, 12-22): a rounder lens with a glint and a short, heavier handle.
    var glint = false
    var body: some View {
        Canvas { ctx, size in
            if glint {
                let s = min(size.width, size.height), r = s * 0.31, cx = size.width * 0.44, cy = size.height * 0.44
                ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(color), lineWidth: line)
                var g = Path()
                g.addArc(center: CGPoint(x: cx, y: cy), radius: r * 0.58, startAngle: .degrees(200), endAngle: .degrees(255), clockwise: false)
                ctx.stroke(g, with: .color(color.opacity(0.6)), style: StrokeStyle(lineWidth: line * 0.8, lineCap: .round))
                let k = r / 2.squareRoot() + line * 0.5
                var l = Path(); l.move(to: CGPoint(x: cx + k, y: cy + k)); l.addLine(to: CGPoint(x: size.width * 0.86, y: size.height * 0.86))
                ctx.stroke(l, with: .color(color), style: StrokeStyle(lineWidth: line * 1.3, lineCap: .round))
                return
            }
            let r = min(size.width, size.height) * 0.34, cx = size.width * 0.42, cy = size.height * 0.42
            ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(color), lineWidth: line)
            var l = Path(); l.move(to: CGPoint(x: cx + r * 0.72, y: cy + r * 0.72)); l.addLine(to: CGPoint(x: size.width * 0.92, y: size.height * 0.92))
            ctx.stroke(l, with: .color(color), style: StrokeStyle(lineWidth: line, lineCap: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// "106 km late", "16 days": the number big, the rest small.
private func dueValue(_ st: ServiceStatus, _ f: Fmt) -> (String, String) {
    let over = st.status == .OVERDUE
    if over && st.overdueKm > 0 { return (f.short(st.overdueKm), "km late") }
    if over { return (f.short(Double(st.overdueDays)), st.overdueDays == 1 ? "day late" : "days late") }
    if st.byTime || st.remKm == nil { return (f.short(st.remDays.map(Double.init)), st.remDays == 1 ? "day" : "days") }
    return (f.short(st.remKm), "km")
}

/// Needs you: what's due and missed calls in one card, grey icons, one action on the right of each.
private struct NeedsYou: View {
    let title: String
    let count: Int
    let rows: [ServiceRow]
    let missed: [NamedEvent]
    let f: Fmt
    let verdictLine: String?
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardTitle(title) {
                if count > 0 {
                    Txt("\(count)", T.rowSub.with(size: 11.5, weight: 700), .white).padding(.horizontal, 7).frame(minWidth: 20, minHeight: 20).background(c.red, in: Capsule())
                } else { HeadNote("See all") { nav.goPage("logbook") } }
            }
            ForEach(Array(rows.enumerated()), id: \.element.item.id) { i, r in
                if i > 0 { Hairline() }
                let (value, unit) = dueValue(r.st, f)
                let over = r.st.status == .OVERDUE, soon = r.st.status == .SOON
                let sub = over ? "\(value) \(unit)" : soon ? "Due in \(value) \(unit)" : "In \(value) \(unit)"
                TodoRow(icon: r.item.icon.isEmpty ? "wrench" : r.item.icon, title: r.item.name, sub: sub, subColor: over ? c.red : soon ? c.amber : c.ink3, red: false,
                        label: "\(r.item.name), \(sub)", onClick: { nav.openSheet("svc:\(r.item.id)") }) {
                    Txt(over ? "Done" : "Plan", T.rowSub.with(size: 13, weight: 600), over && !c.dark ? c.bg : c.ink, maxLines: 1)
                        .padding(.horizontal, 13).frame(height: 34)
                        .background(over ? (c.dark ? c.inkA(0.14) : c.ink) : c.inkA(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            if let last = missed.last {
                if !rows.isEmpty { Hairline() }
                let n = missed.count
                TodoRow(icon: "missed", title: last.name, sub: n == 1 ? "Missed call" : "\(n > 99 ? "99+" : "\(n)") missed calls", subColor: c.red, red: false,
                        label: "\(n) missed calls, last from \(last.name)", onClick: { nav.goTab(.alerts) }) {
                    Ic("phone", size: 16, tint: c.ink).frame(width: 38, height: 38).background(c.inkA(0.06), in: Circle())
                }
            }
            if rows.isEmpty && missed.isEmpty { Txt("Nothing needs you right now.", T.row, c.ink3).padding(.vertical, 6) }
        }
        .padding(16)
        .card(20)
    }
}

private struct TodoRow<V: View>: View {
    let icon: String
    let title: String
    let sub: String
    let subColor: Color
    let red: Bool
    let label: String
    let onClick: () -> Void
    @ViewBuilder let value: () -> V
    @Environment(\.w) private var c

    var body: some View {
        HStack(spacing: 0) {
            IconTile(icon, size: Tile.size, radius: Tile.radius, iconSize: Tile.icon, bg: c.inkA(0.06), tint: c.ink2)
            Spacer().frame(width: 12)
            VStack(alignment: .leading, spacing: 0) {
                Txt(title, T.rowTitle, c.ink, maxLines: 1)
                Txt(sub, subColor == c.ink3 ? T.rowSub : T.rowSub.with(weight: 500), subColor, maxLines: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: 10)
            value()
        }
        .padding(.vertical, 10)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .pressable(label: label, scale: 0.99, action: onClick)
    }
}

/// "3 h 40 m", "25 m".
private func dur(_ sec: Double) -> String {
    let m = Int((sec / 60).rounded())
    return m >= 60 ? "\(m / 60) h \(m % 60) m" : "\(m) m"
}

/// This week: the distance big, a bar per day, then ride time, average speed and fuel cost.
private struct WeekCard: View {
    let fs: FuelStats
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, f = m.fmt(), cur = s.country.cur
        let start = weekStart()
        let wk = periodStats(s.vehicle.trips, from: start)
        let day = 86_400_000
        let days: [Double] = (0..<7).map { i in s.vehicle.trips.filter { $0.start >= start + i * day && $0.start < start + (i + 1) * day }.reduce(0) { $0 + $1.km } }
        let today = min(6, max(0, (nowMs() - start) / day))
        let best = days.firstIndex(of: days.max() ?? 0)
        let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
        let mx = max(days.max() ?? 0, 1)
        VStack(alignment: .leading, spacing: 0) {
            CardTitle("This week") { HeadNote("Rides") { nav.goTab(.ride) } }
            BigValue(value: f.num(wk.km), unit: "km", size: 30)
            Txt(wk.rides == 0 ? "No rides yet" : "\(wk.rides == 1 ? "1 ride" : "\(wk.rides) rides")" + ((days.max() ?? 0) > 0 && best != nil ? " · best day \(names[best!])" : ""), T.rowSub, c.ink3, maxLines: 1).padding(.top, 2)
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(0..<7, id: \.self) { i in
                    VStack(spacing: 6) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(i == best && days[i] > 0 ? c.ink : c.inkA(0.10))
                            .frame(maxWidth: 22).frame(height: max(4, CGFloat(days[i] / mx) * 60))
                        Txt(["M", "T", "W", "T", "F", "S", "S"][i], T.rowSub.with(size: 10.5, weight: 600), i == today ? c.ink : c.ink4)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 86).padding(.top, 10)
            Hairline().padding(.top, 12)
            HStack(spacing: 0) {
                WeekStat(label: "Ride time", value: dur(wk.sec), unit: "")
                WeekStat(label: "Avg speed", value: wk.sec > 0 ? f.num(wk.km / (wk.sec / 3600)) : "—", unit: " km/h")
                WeekStat(label: "Fuel cost", value: fs.costPerKm.map { "\(cur)\(f.num($0, 1))" } ?? "—", unit: "/km")
            }
            .padding(.top, 12)
        }
        .padding(16)
        .card(20)
        .contentShape(Rectangle())
    }
}

private struct WeekStat: View {
    let label: String, value: String, unit: String
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Txt(label, T.rowSub, c.ink3, maxLines: 1)
            BigValue(value: value, unit: unit.isEmpty ? nil : unit.trimmingCharacters(in: .whitespaces), size: 17)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Stat<V: View>: View {
    let icon: String
    let label: String
    let sub: String
    let onClick: () -> Void
    @ViewBuilder let value: () -> V
    @Environment(\.w) private var c

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Ic(icon, size: 15, tint: c.ink3)
                Txt(label, T.rowSub.with(weight: 500), c.ink3, maxLines: 1)
            }
            Gap(10)
            value()
            Gap(4)
            Txt(sub, T.rowSub, c.ink3, maxLines: 1)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .pressable(label: "\(label), \(sub)", scale: 0.98, action: onClick)
    }
}

private struct FuelNudge: View {
    let range: Double
    let f: Fmt
    let browse: () -> Void
    let go: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Ic("fuel", size: 18, tint: c.ink)
                VStack(alignment: .leading, spacing: 0) {
                    Txt("Fuel up soon", T.row.with(weight: 600), c.ink)
                    Txt("About \(f.num(range, 0)) km left in the tank", T.rowSub, c.ink2)
                }
            }
            HStack(spacing: 8) {
                Btn("Pumps nearby", kind: .line, small: true, fill: true, action: browse)
                Btn("Take me to one", small: true, fill: true, action: go)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(c.tintAmber, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct Readings: View {
    let fs: FuelStats
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, live = m.live, f = m.fmt(), v = s.vehicle
        VStack(spacing: 0) {
            CardTitle("Readings") { HeadNote(s.model.series) }.padding(.top, 16).padding(.bottom, -10)
            // The label sits over the number, like every other reading in the card.
            VStack(alignment: .leading, spacing: 8) {
                Txt("Odometer", T.eyebrow, c.ink3)
                BigValue(value: f.big(v.odo.rounded(.down)), unit: "km", size: 38)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 16)
            Hairline()
            HStack(spacing: 0) {
                Cell(label: "Trip A", first: true, onClick: { nav.openSheet("trip:A") }) { BigValue(value: f.tripv(v.tripA.km), unit: "km", size: 27) }
                VLine()
                Cell(label: "Trip B", onClick: { nav.openSheet("trip:B") }) { BigValue(value: f.tripv(v.tripB.km), unit: "km", size: 27) }
                VLine()
                Cell(label: "Speed") { BigValue(value: f.num(live.speed), unit: "km/h", size: 27) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Hairline()
            HStack(spacing: 0) {
                Cell(label: "Fuel", first: true, onClick: { nav.goPage("fuel") }) { FuelBars(bars: fs.bars, low: fs.onReserve).padding(.top, 2) }
                VLine()
                Cell(label: "Range", onClick: { nav.goPage("fuel") }) { BigValue(value: fs.range.map { "≈" + f.num($0) } ?? "—", unit: "km", size: 27) }
                VLine()
                if let e = live.engine { Cell(label: "Engine") { BigValue(value: "\(e)", unit: "°C", size: 27) } }
                else { Cell(label: "Phone") { BigValue(value: PhoneStatus.read().battery.map { "\($0)" } ?? "—", unit: "%", size: 27) } }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16).padding(.bottom, 6)
        .card(20)
    }
}

private struct VLine: View {
    @Environment(\.w) private var c
    var body: some View { c.line.frame(width: 1).padding(.vertical, 14) }
}

private struct Cell<V: View>: View {
    let label: String
    var first = false
    var onClick: (() -> Void)? = nil
    @ViewBuilder let value: () -> V
    @Environment(\.w) private var c
    var body: some View {
        let inner = VStack(alignment: .leading, spacing: 8) {
            Txt(label, T.eyebrow, c.ink3)
            value()
        }
        .padding(.leading, first ? 0 : 14).padding(.top, 15).padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        if let onClick { inner.pressable(label: label, action: onClick) } else { inner }
    }
}

/// The date and the weather take turns on Today's top line, rolling up every 5 s (Krishna, 12-21), so the line
/// stays short and one thing reads at a time. Without weather it shows the date alone; Reduce Motion fades instead.
struct DateRoll: View {
    let date: String
    let weather: String?
    @Environment(\.w) private var c
    @State private var showWeather = false
    var body: some View {
        let text = showWeather ? (weather ?? date) : date
        ZStack(alignment: .leading) {
            Txt(text, T.subtitle, c.ink3, maxLines: 1)
                .id(text)
                .transition(Motion.still ? .opacity : .asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
        }
        .clipped()
        .accessibilityElement().accessibilityLabel([date, weather].compactMap { $0 }.joined(separator: ", "))
        .task(id: weather == nil) {
            guard weather != nil else { showWeather = false; return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5))
                if Task.isCancelled { break }
                withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { showWeather.toggle() }
            }
        }
    }
}

/// While riding (Krishna, 12-22): a row above the bike card, like the preview row, with the next turn (or the ride
/// being recorded) and an End pill. Tapping it opens En route on the Ride tab.
struct RidingRow: View {
    let live: Live
    let open: () -> Void
    let end: () -> Void
    @Environment(\.w) private var c

    var body: some View {
        let f = Fmt()
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(c.inkA(c.dark ? 0.10 : 0.06))
                    if let n = live.nav { TurnArrow(glyph: Maneuvers.of(n.maneuver).glyph, exit: n.exit, sw: 11).frame(width: 20, height: 24) }
                    else { Ic("bike", size: 21, tint: c.ink) }
                }
                .frame(width: 42, height: 42)
                let (title, sub): (String, String) = {
                    if let n = live.nav {
                        let (d, u) = distText(n.stepMeters, f)
                        let p = ShortTurn.parts(n.say, maneuver: n.maneuver, exit: n.exit)
                        return ("\(d) \(u) · \(p.lead)", p.name.isEmpty ? (live.navPaused ? "Paused" : "En route") : p.name)
                    }
                    if let r = live.rec { return ("Recording your ride", "\(f.num(r.km, 1)) km · \(clock(tl.date.timeIntervalSince1970 - Double(r.start) / 1000))") }
                    return ("", "")
                }()
                VStack(alignment: .leading, spacing: 2) {
                    Txt(title, T.rowTitle, c.ink, maxLines: 1)
                    Txt(sub, T.rowSub, c.ink3, maxLines: 1).monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 5) {
                    Ic("stop", size: 15, tint: c.red)
                    Txt("End", T.body.with(size: 14.5, weight: 650), c.red)
                }
                .padding(.horizontal, 14).frame(height: 36)
                .background(c.card, in: Capsule())
                .overlay(Capsule().strokeBorder(c.line, lineWidth: 1))
                .pressable(label: live.nav != nil ? "End route" : "End ride", scale: 0.92, action: end)
            }
            .padding(.leading, 10).padding(.trailing, 12).padding(.vertical, 10)
            .background(c.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(c.line, lineWidth: 1))
            .contentShape(Rectangle())
            .pressable(label: live.nav != nil ? "Open the route" : "Open the ride", scale: 0.98, action: open)
        }
    }
}
