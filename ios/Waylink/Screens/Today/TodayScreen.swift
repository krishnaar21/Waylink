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
        let good = verdict.over == 0 && verdict.soon == 0 && !fs.onReserve
        let line = fs.onReserve ? "On reserve, about \(f.num(fs.range)) km left." + (verdict.over + verdict.soon > 0 ? " \(verdict.line)" : "") : verdict.line
        let urgent = Array(list.filter { $0.st.status != .OK }.prefix(4))
        let missed = s.alerts.missed
        let now = Date(), cal = Calendar.current
        let weekday = WEEKDAYS[cal.component(.weekday, from: now) - 1]
        Page(bottom: TABBAR_H) {
            // Header: weekday, demo pill or date, SOS.
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Txt(weekday, T.title, c.ink).accessibilityAddTraits(.isHeader)
                    if s.sample || live.simulated || live.scenario != nil { DemoPill() }
                    else { Txt("\(cal.component(.day, from: now)) \(MONTHS[cal.component(.month, from: now) - 1])", T.subtitle, c.ink3) }
                }
                .padding(.top, 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                CircleBtn("sos", "Emergency SOS", tint: c.red) { nav.openSheet("sos") }.padding(.top, 11)
            }
            .stickyInfo(weekday, end: AnyView(CircleBtn("sos", "Emergency SOS", tint: c.red) { nav.openSheet("sos") }))
            AttentionChip { nav.openKey($0) }
            // .preview-bar sits 26 under the header and 14 above the bike card
            if let sc = live.scenario { Gap(26); PreviewBar(kind: sc) { m.setScenario(nil) } }
            Gap(live.scenario != nil ? 14 : 22)
            SearchLauncher { nav.openKey("search") }
            Gap(14)
            BikeCard(good: good)
            if !good {
                Gap(12)
                Hero(v: verdict, line: line, reserve: fs.onReserve) { nav.goPage("logbook") }
            }
            // Low fuel nudge: range under 50 km or on reserve, with pumps nearby or straight navigation to the nearest.
            if s.settings.fuelNudge, let range = fs.range, fs.onReserve || range < 50 {
                Gap(12)
                FuelNudge(range: range, f: f, browse: { nav.openKey("nearby:fuel") }, go: { nav.openKey("fuel-go") })
            }
            // Do these first / Coming up (.section after the hero: 22; after the bike card alone: 34)
            Gap(good ? 34 : 22)
            SectionHead(urgent.isEmpty ? "Coming up" : "Do these first") { LinkText("See all") { nav.goPage("logbook") } }
            let shown = Array((urgent.isEmpty ? list : urgent).prefix(4))
            // cards in the row share a height: 160 when any shows its gauge, 140 when all are on track
            let tall = shown.contains { $0.st.status != .OK }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(shown, id: \.item.id) { r in UpCard(r: r, f: f, tall: tall) { nav.openSheet("svc:\(r.item.id)") } }
                }
                .padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 8)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .padding(.horizontal, -20)
            // Ad under Coming up, seen without scrolling.
            if DummyAds.top(s) { AdBanner(slot: 0) { nav.openKey(DummyAds.REMOVE) }.padding(.top, 6) }
            if let last = missed.last {
                Gap(12)
                MissedBanner(count: missed.count, last: last.name) { nav.goTab(.alerts) }
            }
            // Quick Actions sit high: the places riders go most, right after what's due.
            Gap(26)
            SectionHead("Quick Actions")
            QuickLinksGrid { nav.openKey($0) }
            Gap(34)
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

/// The bar on Today: looks like a search box, opens the search page.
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

private struct BikeCard: View {
    let good: Bool
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, v = s.vehicle, f = m.fmt()
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                BikeArt(radius: 16, colour: v.colour, photo: v.photo).frame(width: 96, height: 96)
                VStack(alignment: .leading, spacing: 0) {
                    Txt(vehicleTitle(s), T.cardTitle, c.ink, maxLines: 1).padding(.trailing, 36)
                    Gap(2)
                    Txt("\(v.nickname.isBlank ? s.model.series : modelName(s, s.model)) · \(f.short(v.odo)) km", T.row, c.ink2, maxLines: 1)
                    Gap(6)
                    Txt(v.plate.ifBlank("No number plate").uppercased(), T.plate, c.ink3, maxLines: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .overlay(alignment: .topTrailing) {
                Circle().fill(c.inkA(0.06)).frame(width: 30, height: 30).overlay(Ic("updown", size: 16, tint: c.ink2))
            }
            .padding(12)
            .contentShape(Rectangle())
            .pressable(label: "Switch vehicle") { nav.openSheet("garage") }
            // No Bluetooth display on this bike: nothing to link, so the link row goes.
            if v.display {
                Hairline()
                ConnRow(good: good)
            }
        }
        .card(24)
    }
}

/// The compact link row inside the bike card (connCard in the web app).
private struct ConnRow: View {
    let good: Bool
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var dim = false

    var body: some View {
        let s = m.s, live = m.live
        let st = live.link
        let connected = st == .connected
        let known = s.vehicle.bike.id != nil
        let name = vehicleTitle(s)
        let (title, sub): (String, String) = {
            switch st {
            case .connected: return ("Connected", live.simulated ? "\(name) · simulated" : "\(name) · \(live.linkName ?? s.vehicle.bike.name ?? "Bike cluster")")
            case .connecting: return ("Connecting", "Linking with \(name)")
            case .scanning: return ("Pick your bike", "Choose it in the Bluetooth list")
            case .reconnecting: return ("Searching", "Switch on the ignition. It links by itself.")
            case .idle: return known ? ("Not connected", "\(name) · paired") : ("No bike linked", "Pair once, then it’s automatic")
            }
        }()
        let busy = st == .connecting || st == .scanning || st == .reconnecting
        let t = good ? "Road ready" : title
        let sb = good ? (st == .idle ? title : "\(title) · \(sub)") : sub
        HStack(spacing: 10) {
            HStack(spacing: 12) {
                // One clear symbol: a check when the bike is road ready, else the link.
                IconTile(good ? "ok" : "bt", size: 36, radius: 10, iconSize: 19, bg: good ? c.tintSage : c.inkA(0.06), tint: good ? c.sageInk : c.ink2)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        Txt(t, T.rowTitle, c.ink, maxLines: 1)
                        Dot(color: connected ? c.sage : busy ? c.amber.opacity(dim ? 0.35 : 1) : c.ink4, size: 6).accessibilityLabel(title)
                    }
                    Txt(sb, T.rowSub, c.ink3, maxLines: 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
            .pressable(label: "Bike link details") { nav.openSheet("pair") }
            if connected { Btn("Ride", kind: .accent, icon: "speed", small: true, compact: true) { m.openRideMode(true) } }
            else if busy { Btn(st == .connecting ? "Cancel" : "Stop", kind: .line, small: true, compact: true) { m.disconnect() } }
            else if known { Btn("Connect", kind: .ink, icon: "bt", small: true, compact: true) { m.reconnect() } }
            else { Btn("Pair", kind: .ink, icon: "bt", small: true, compact: true) { nav.openSheet("pair-intro") } }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .onChange(of: busy, initial: true) { _, b in
            if b && !Motion.still { withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { dim = true } } else { withAnimation(nil) { dim = false } }
        }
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

private struct UpCard: View {
    let r: ServiceRow
    let f: Fmt
    let tall: Bool
    let onClick: () -> Void
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks

    var body: some View {
        let st = r.st
        let over = st.status == .OVERDUE
        let (value, unit): (String, String) = {
            if over && st.overdueKm > 0 { return (f.short(st.overdueKm), "km") }
            if over { return (f.short(Double(st.overdueDays)), st.overdueDays == 1 ? "day" : "days") }
            if st.byTime || st.remKm == nil { return (f.short(st.remDays.map(Double.init)), st.remDays == 1 ? "day" : "days") }
            return (f.short(st.remKm), "km")
        }()
        let (tag, fg, bg): (String, Color, Color) = st.status == .OVERDUE ? ("Overdue", c.red, c.tintRed) : st.status == .SOON ? ("Due soon", c.ink2, c.inkA(0.06)) : ("On track", c.ink3, c.raised)
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                IconTile(r.item.icon)
                Spacer()
                Txt(tag, T.chip, fg).padding(.horizontal, 9).padding(.vertical, 3).background(bg, in: Capsule())
            }
            Spacer(minLength: 0)
            BigValue(value: value, unit: unit + (over ? " late" : " left"), size: 30)
            Gap(6)
            Txt(r.item.name, T.row.with(size: 14.5, weight: 500), c.ink2, maxLines: 1)
            if st.status != .OK {
                Gap(10)
                if looks.progress != "gauge" { ProgressAlt(st: st, style: looks.progress, showEnds: false, labelSize: 9.5) }
                else { ServiceGauge(fresh: over ? 0 : max(1, Int(((1 - st.frac) * 8).rounded()))) }
            }
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 16)
        .frame(width: 248, height: tall ? 160 : 140, alignment: .leading)
        .card(20)
        .pressable(label: r.item.name, action: onClick)
    }
}

private struct MissedBanner: View {
    let count: Int
    let last: String
    let onClick: () -> Void
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks
    var body: some View {
        let big = T.big(20)
        let t = Text(verbatim: count > 99 ? "99+" : "\(count)").font(Font(Fonts.uiFont(big, looks: looks))).tracking(Fonts.tracking(big, looks: looks))
            + Text(verbatim: " missed · \(last)").font(Font(Fonts.uiFont(T.lead, looks: looks)))
        HStack(spacing: 12) {
            Ic("missed", size: 19, tint: c.red)
            t.foregroundStyle(c.ink).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Ic("chev", size: 17, tint: c.ink4)
        }
        .padding(.horizontal, 16).padding(.vertical, 15)
        .background(c.tintRed, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .pressable(label: "\(count) missed calls", action: onClick)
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
            HStack {
                Txt("Odometer", T.eyebrow, c.ink3)
                Spacer()
                BigValue(value: f.big(v.odo.rounded(.down)), unit: "km", size: 48)
            }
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
