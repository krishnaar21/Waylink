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
            // Header (Krishna, 2026-12-12): a small date line over a greeting, the alerts bell and SOS on the right.
            // Search opens with a double tap on the Today tab.
            let hello = greeting(s.profile.name)
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    if s.sample || live.simulated || live.scenario != nil { DemoPill() }
                    else { Txt("\(weekday), \(cal.component(.day, from: now)) \(String(MONTHS[cal.component(.month, from: now) - 1].prefix(3)))", T.subtitle, c.ink3) }
                    Txt(hello, T.title, c.ink, maxLines: 1).accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                let news = s.alerts.missed.count + s.alerts.wa.count
                HeadCircle(icon: "bell", label: news > 0 ? "Alerts, \(news) new" : "Alerts", pip: news > 0) { nav.goTab(.alerts) }
                    .accessibilityIdentifier("bell")
                CircleBtn("sos", "Emergency SOS", tint: c.red) { nav.openSheet("sos") }
            }
            .stickyInfo(hello, end: AnyView(CircleBtn("sos", "Emergency SOS", tint: c.red) { nav.openSheet("sos") }))
            AttentionChip { nav.openKey($0) }
            // .preview-bar sits 26 under the header and 14 above the bike card
            if let sc = live.scenario { Gap(26); PreviewBar(kind: sc) { m.setScenario(nil) } }
            Gap(live.scenario != nil ? 14 : 20)
            // One hero holds the bike, the verdict and the link: the three things that used to be three boxes.
            HeroCard(v: verdict, line: line, reserve: fs.onReserve)
            // Low fuel nudge: range under 50 km or on reserve, with pumps nearby or straight navigation to the nearest.
            if s.settings.fuelNudge, let range = fs.range, fs.onReserve || range < 50 {
                Gap(12)
                FuelNudge(range: range, f: f, browse: { nav.openKey("nearby:fuel") }, go: { nav.openKey("fuel-go") })
            }
            // The four most used actions in one quiet row; All opens the Quick actions sheet with the rest.
            Gap(14)
            Shortcuts()
            // To do: what's due, then missed calls, in one list.
            Gap(22)
            SectionHead(urgent.isEmpty ? "Coming up" : "To do") { LinkText("See all") { nav.goPage("logbook") } }
            TodoList(rows: Array((urgent.isEmpty ? list : urgent).prefix(urgent.isEmpty ? 2 : 3)), missed: missed, f: f)
            // Ad under To do, seen without scrolling.
            if DummyAds.top(s) { AdBanner(slot: 0) { nav.openKey(DummyAds.REMOVE) }.padding(.top, 12) }
            // This week: distance, mileage, fuel cost and weather at a glance.
            Gap(26)
            SectionHead("This week") { LinkText("Rides") { nav.goTab(.ride) } }
            WeekStats(fs: fs)
            Gap(30)
            SectionHead("Readings", help: { nav.help("readings") }) { Txt(s.model.series, T.eyebrow, c.ink3) }
            Readings(fs: fs)
            // A second ad at the very bottom, after everything the rider came for.
            if DummyAds.top(s) { AdBanner(slot: 5) { nav.openKey(DummyAds.REMOVE) }.padding(.top, 34) }
            Gap(24)
            Txt("No account needed. Your data is private and never sold.", T.note, c.ink3).multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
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
            .shadow(color: Color(argb: 0x260F1623), radius: 4, y: 2)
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
            .shadow(color: Color(argb: 0x260F1623), radius: 4, y: 2)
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
    var body: some View {
        Canvas { ctx, size in
            let r = min(size.width, size.height) * 0.34, cx = size.width * 0.42, cy = size.height * 0.42
            ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(color), lineWidth: 1.8)
            var l = Path(); l.move(to: CGPoint(x: cx + r * 0.72, y: cy + r * 0.72)); l.addLine(to: CGPoint(x: size.width * 0.92, y: size.height * 0.92))
            ctx.stroke(l, with: .color(color), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
        }
        .frame(width: 18, height: 18)
        .accessibilityHidden(true)
    }
}

/// The hero: bike (tap to switch), the verdict with its segment bar, and the bike link with its one button (Android HeroCard).
private struct HeroCard: View {
    let v: Verdict
    let line: String
    let reserve: Bool
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, veh = s.vehicle, f = m.fmt()
        let colors = v.tone == .OVERDUE ? c.heroBad : (v.tone == .SOON || reserve) ? c.heroSoon : c.heroOk
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                BikeArt(radius: 11, colour: veh.colour, photo: veh.photo).frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Txt(vehicleTitle(s), T.rowTitle.with(size: 16), c.ink, maxLines: 1)
                    Txt("\(veh.nickname.isBlank ? s.model.series : modelName(s, s.model)) · \(f.short(veh.odo)) km", T.rowSub, c.ink2, maxLines: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Circle().fill(c.inkA(0.06)).frame(width: 30, height: 30).overlay(Ic("updown", size: 16, tint: c.ink2))
            }
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(Rectangle())
            .pressable(label: "Switch vehicle") { nav.openSheet("garage") }
            VStack(alignment: .leading, spacing: 0) {
                // Lean (Krishna, 2026-12-12): the verdict word, and only what needs doing as small chips. No extra lines.
                let chips: [(Color, String)] = (v.over > 0 ? [(c.red, v.over == 1 ? "1 overdue" : "\(v.over) overdue")] : [])
                    + (v.soon > 0 ? [(c.amber, "\(v.soon) due soon")] : [])
                    + (reserve ? [(c.amber, "Fuel on reserve")] : [])
                // All good: no verdict and no chips, just the bike (Krishna, 2026-12-12). Only a problem earns a line.
                if !chips.isEmpty {
                    Gap(16)
                    Txt(v.word, T.verdict.with(size: 24, lineHeight: 28), c.ink).accessibilityAddTraits(.isHeader)
                    HStack(spacing: 6) {
                        ForEach(Array(chips.enumerated()), id: \.offset) { _, ch in
                            HStack(spacing: 6) {
                                Circle().fill(ch.0).frame(width: 6, height: 6)
                                Txt(ch.1, T.rowSub.with(size: 12.5, weight: 500), c.ink, maxLines: 1)
                            }
                            .padding(.leading, 9).padding(.trailing, 11).padding(.vertical, 5)
                            .background(ch.0.opacity(0.12), in: Capsule())
                        }
                    }
                    .padding(.top, 10)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .pressable(label: "\(v.word). \(line)") { nav.goPage("logbook") }
            // No Bluetooth display on this bike: nothing to link, so the link line goes.
            if veh.display {
                Gap(14)
                Hairline()
                HeroLink()
            }
        }
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color.lerp(c.card, colors.first ?? c.card, 0.4), c.card], startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 24 * CORNER, style: .continuous))
        .card(24, color: .clear)
    }
}

/// The bike link inside the hero: a dot, the state, and Ride, Pair, Connect or Cancel.
private struct HeroLink: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var dim = false

    var body: some View {
        let s = m.s, live = m.live
        let st = live.link
        let connected = st == .connected
        let known = s.vehicle.bike.id != nil
        let title: String = {
            switch st {
            case .connected: return live.simulated ? "Connected · simulated" : "Connected · \(live.linkName ?? s.vehicle.bike.name ?? "Bike cluster")"
            case .connecting: return "Connecting…"
            case .scanning: return "Pick your bike in the list"
            case .reconnecting: return "Searching. Switch on the ignition."
            case .idle: return known ? "Not connected" : "No bike linked"
            }
        }()
        let busy = st == .connecting || st == .scanning || st == .reconnecting
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Dot(color: connected ? c.sage : busy ? c.amber.opacity(dim ? 0.35 : 1) : c.ink4, size: 7)
                Txt(title, T.row.with(weight: 500), c.ink2, maxLines: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .pressable(label: "Bike link details") { nav.openSheet("pair") }
            if connected { Btn("Ride", kind: .accent, icon: "speed", small: true, compact: true) { m.openRideMode(true) } }
            else if busy { Btn(st == .connecting ? "Cancel" : "Stop", kind: .line, small: true, compact: true) { m.disconnect() } }
            else if known { Btn("Connect", kind: c.dark ? .line : .ink, icon: "bt", small: true, compact: true) { m.reconnect() } }
            else { Btn("Pair", kind: c.dark ? .line : .ink, icon: "bt", small: true, compact: true) { nav.openSheet("pair-intro") } }
        }
        .padding(.top, 12)
        .onChange(of: busy, initial: true) { _, b in
            if b && !Motion.still { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { dim = true } } else { withAnimation(nil) { dim = false } }
        }
    }
}

/// Four quiet shortcuts and All: 46 pt circles, small grey names, the last circle in ink.
private struct Shortcuts: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let rec = m.live.rec != nil
        let items: [(String, String, String)] = [
            ("fuel", "Log fuel", "fuel:new"),
            rec ? ("stop", "End ride", "rec-end") : ("play", "Record a ride", "rec-start"),
            ("parking", "Parking", "parking"),
            ("speed", "Ride mode", "ride"),
            ("grid", "All", "quick"),
        ]
        // One soft toolbar under the hero (Krishna's pick, 2026-12-12): four icons split by hairlines, then All in a
        // filled square that opens Quick actions. Dark themes get a raised square, not a white one.
        let tools = Array(items.dropLast())
        HStack(spacing: 0) {
            ForEach(Array(tools.enumerated()), id: \.offset) { i, it in
                let (icon, name, go) = it
                let live = go == "rec-end"
                if i > 0 { Rectangle().fill(c.line).frame(width: 1, height: 22) }
                Ic(icon, size: 21, tint: live ? c.onAccent : c.ink)
                    .frame(maxWidth: .infinity).frame(height: 44)
                    .background(live ? c.accent : .clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .contentShape(Rectangle())
                    .pressable(label: name, scale: 0.92) { nav.openKey(go) }
                    .accessibilityIdentifier("short-\(icon)")
            }
            // The floating bar's + opens Quick actions, so All only shows with the Pill and Classic bars.
            if m.s.settings.tabBar != "float" {
            Ic("grid", size: 19, tint: c.dark ? c.ink : c.bg)
                .frame(width: 44, height: 44)
                .background(c.dark ? c.inkA(0.16) : c.ink, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .padding(.leading, 6)
                .pressable(label: "All quick actions", scale: 0.92) { nav.openKey("quick") }
                .accessibilityIdentifier("quick-all")
            }
        }
        .padding(.horizontal, 6).frame(height: 56)
        .card(18)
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

/// What's due and missed calls in one card of rows.
private struct TodoList: View {
    let rows: [ServiceRow]
    let missed: [NamedEvent]
    let f: Fmt
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.item.id) { i, r in
                if i > 0 { Hairline(start: 70) }
                let (value, unit) = dueValue(r.st, f)
                let (tag, tone): (String, Color) = r.st.status == .OVERDUE ? ("Overdue", c.red) : r.st.status == .SOON ? ("Due soon", c.amber) : ("On track", c.ink3)
                TodoRow(icon: r.item.icon.isEmpty ? "wrench" : r.item.icon, title: r.item.name, sub: tag, subColor: tone, red: false,
                        label: "\(r.item.name), \(tag), \(value) \(unit)", onClick: { nav.openSheet("svc:\(r.item.id)") }) {
                    BigValue(value: value, unit: unit, size: 20)
                }
            }
            if let last = missed.last {
                if !rows.isEmpty { Hairline(start: 70) }
                let n = missed.count
                TodoRow(icon: "missed", title: n == 1 ? "1 missed call" : "\(n > 99 ? "99+" : "\(n)") missed calls", sub: last.name, subColor: c.ink3, red: true,
                        label: "\(n) missed calls, last from \(last.name)", onClick: { nav.goTab(.alerts) }) { EmptyView() }
            }
        }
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
            IconTile(icon, size: 42, radius: 12, iconSize: 20, bg: red ? c.tintRed : c.inkA(0.07), tint: red ? c.red : c.ink)
            Spacer().frame(width: 12)
            VStack(alignment: .leading, spacing: 0) {
                Txt(title, T.rowTitle, c.ink, maxLines: 1)
                Txt(sub, subColor == c.ink3 ? T.rowSub : T.rowSub.with(weight: 500), subColor, maxLines: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: 10)
            value()
            Spacer().frame(width: 6)
            Ic("chev", size: 16, tint: c.ink4)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
        .pressable(label: label, scale: 0.99, action: onClick)
    }
}

/// "3 h 40 m", "25 m".
private func dur(_ sec: Double) -> String {
    let m = Int((sec / 60).rounded())
    return m >= 60 ? "\(m / 60) h \(m % 60) m" : "\(m) m"
}

/// This week at a glance: km ridden, mileage, fuel cost and weather, a 2 × 2 grid in one card.
private struct WeekStats: View {
    let fs: FuelStats
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, f = m.fmt(), cur = s.country.cur
        let wk = periodStats(s.vehicle.trips, from: weekStart())
        let w = m.live.weather
        let d: Weather.Data? = { switch w { case .ready(let x): return x; case .loading(let x): return x; default: return nil } }()
        let (wLabel, wIcon) = d.map { Weather.wmo($0.code, day: $0.day) } ?? ("", "wxPart")
        let wSub: String = {
            if let d {
                let rain = d.hours.map(\.rain).max() ?? 0
                return "\(d.place) · " + (rain >= 20 ? "\(rain)% rain" : "no rain")
            }
            switch w { case .need: return "Add your city"; case .error: return "Offline"; default: return "Checking…" }
        }()
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Stat(icon: "trips", label: "Ridden", sub: wk.rides > 0 ? "\(wk.rides == 1 ? "1 ride" : "\(wk.rides) rides") · \(dur(wk.sec))" : "No rides yet", onClick: { nav.goTab(.ride) }) {
                    BigValue(value: f.num(wk.km), unit: "km", size: 24)
                }
                c.line.frame(width: 1)
                Stat(icon: "fuel", label: "Mileage", sub: fs.avg != nil ? "Last 3 tanks" : "Log 2 full tanks", onClick: { nav.goPage("fuel") }) {
                    BigValue(value: fs.avg.map { f.num($0, 1) } ?? "—", unit: "km/L", size: 24)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Hairline()
            HStack(spacing: 0) {
                Stat(icon: "rupee", label: "Fuel cost", sub: fs.last30.cost > 0 ? "\(cur)\(f.num(fs.last30.cost)) in 30 days" : "No fill-ups yet", onClick: { nav.goPage("fuel") }) {
                    BigValue(value: fs.costPerKm.map { "\(cur)\(f.num($0, 1))" } ?? "—", unit: "/km", size: 24)
                }
                c.line.frame(width: 1)
                Stat(icon: wIcon, label: "Weather", sub: wSub, onClick: { nav.openKey("weather") }) {
                    BigValue(value: d.map { "\(Int($0.temp.rounded()))°" } ?? "—", unit: wLabel.isEmpty ? nil : wLabel, size: 24)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .card(24)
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
        .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 6)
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
