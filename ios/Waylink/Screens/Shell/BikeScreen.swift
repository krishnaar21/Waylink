import SwiftUI
import WaylinkCore

/// The Bike tab (Widgets, Krishna 2026-12-13): the bike card like Today's with a status sentence and Odometer and
/// Bluetooth in its tray, then Care with progress to the next due, the fuel trend, one list, and the latest entries.
struct BikeScreen: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

    var body: some View {
        let s = m.s, live = m.live, v = s.vehicle, f = m.fmt(), cur = s.country.cur
        let due = needsYou(v)
        let fs = fuelStats(v)
        let list = sortedService(v)
        let conn = connText(s, live)
        let now = nowMs()
        let ins = s.glove.first { $0.slot == "\(v.id):insurance" }?.expiry
        Page(bottom: TABBAR_H) {
            PageHead("Bike", sub: "Care, fuel and papers")
            // The bike card.
            VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Txt(vehicleTitle(s), T.rowTitle.with(size: 21, weight: 650, lineHeight: 26), c.ink, maxLines: 1)
                            Image(systemName: "chevron.down").font(.system(size: 14, weight: .bold)).foregroundStyle(c.ink2).accessibilityHidden(true) // one thick chevron (Krishna, 12-13)
                        }
                        .contentShape(Rectangle())
                        .pressable(label: "Switch vehicle") { nav.openSheet("garage") }
                        Txt((v.nickname.isBlank ? "" : modelName(s, s.model) + " · ") + v.plate.ifBlank("No plate"), T.rowSub, c.ink3, maxLines: 1)
                        Btn("Edit", kind: .line, icon: "edit", small: true, compact: true) { nav.openSheet("vehicle:\(v.id)") }.padding(.top, 8)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    BikeArt(radius: 0, colour: v.colour, photo: v.photo, bare: true).frame(width: 100, height: 86)
                }
                Hairline().padding(.top, 14)
                let next = list.first
                let parts: [(String, Bool)] = [("\(f.num(v.odo)) km", true), (" on the clock.", false)]
                    + (next.map { n in
                        let (val, unit) = dueText(n.st, f)
                        return n.st.status == .OVERDUE ? [(" \(n.item.name) is ", false), ("\(val) \(unit)", true), (".", false)]
                            : [(" Next, \(n.item.name.lowercased()) in ", false), ("\(val) \(unit)", true), (".", false)]
                    } ?? [])
                    + (ins.map { e in e < now ? [(" Insurance has ", false), ("expired", true), (".", false)]
                        : e - now < 45 * DAY_MS ? [(" Insurance ends in ", false), ("\(Int((Double(e - now) / Double(DAY_MS)).rounded(.up))) days", true), (".", false)] : [] } ?? [])
                sentence(parts, ink: c.ink, grey: c.ink3).lineSpacing(3).padding(.top, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 14)
            // Odometer and Bluetooth in a tray flush to the card's sides and bottom (r35).
            VStack(spacing: 0) {
                ListRow("Odometer", icon: "gauge", end: "\(f.num(v.odo.rounded(.down))) km") { nav.openSheet("odo") }
                Hairline().padding(.horizontal, 16)
                ListRow("Bluetooth", icon: "bt", end: conn) { nav.openSheet("pair") }
            }
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity)
            .trayBg()
            }
            .card(20)

            // Care: the two nearest jobs with how much of their interval is used.
            if !list.isEmpty {
                Gap(20)
                VStack(alignment: .leading, spacing: 0) {
                    CardTitle("Care") { HeadNote("Logbook") { nav.goPage("logbook") } }
                    ForEach(Array(list.prefix(2).enumerated()), id: \.element.item.id) { i, r in
                        if i > 0 { Hairline().padding(.vertical, 12) }
                        let (val, unit) = dueText(r.st, f)
                        let tone = r.st.status == .OVERDUE ? c.red : r.st.status == .SOON ? c.amber : c.ink
                        VStack(alignment: .leading, spacing: 0) {
                            HStack {
                                Txt(r.item.name, T.rowTitle, c.ink, maxLines: 1)
                                Spacer(minLength: 8)
                                Txt(r.st.status == .OVERDUE ? "\(val) \(unit)" : "in \(val) \(unit)", T.rowSub.with(weight: 600), tone == c.ink ? c.ink3 : tone, maxLines: 1)
                            }
                            GeometryReader { g in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(c.inkA(0.08))
                                    Capsule().fill(tone).frame(width: g.size.width * max(0.03, min(1, r.st.frac)))
                                }
                            }
                            .frame(height: 6).padding(.top, 8)
                            Txt(r.item.everyKm > 0 ? "Every \(f.num(r.item.everyKm)) km" : r.item.everyDays > 0 ? "Every \(r.item.everyDays) days" : "Once", T.rowSub.with(size: 12.5), c.ink3).padding(.top, 8)
                        }
                        .contentShape(Rectangle())
                        .pressable(label: "\(r.item.name)", scale: 0.99) { nav.openSheet("svc:\(r.item.id)") }
                    }
                }
                .padding(16)
                .card(20)
            }

            // Fuel: mileage with its trend over the last tanks.
            Gap(20)
            VStack(alignment: .leading, spacing: 0) {
                CardTitle("Fuel") { HeadNote("All fills") { nav.goPage("fuel") } }
                VStack(alignment: .leading, spacing: 2) {
                    BigValue(value: fs.avg.map { f.num($0, 1) } ?? "—", unit: "km/L", size: 30)
                    Txt(fs.costPerKm.map { "\(cur)\(f.num($0, 1))/km" + (fs.onReserve ? " · on reserve" : "") } ?? "Log 2 full tanks", T.rowSub, c.ink3, maxLines: 1)
                }
                // The last tanks as a soft area chart, full width, with the usual mileage dashed (Krishna, 12-13).
                let vals = fs.tanks.suffix(8).map(\.kmpl)
                if vals.count > 1 { FuelTrend(vals: vals, usual: fs.avg, f: f).frame(height: 96).padding(.top, 14) }
            }
            .padding(16)
            .card(20)
            .contentShape(Rectangle())
            .pressable(label: "Fuel", scale: 0.99) { nav.goPage("fuel") }

            Gap(20)
            ListCard {
                ListRow("Logbook", desc: due == 0 ? "Service and checks" : "\(due) need care", icon: "wrench") { nav.goPage("logbook") }
                Hairline(start: 66)
                ListRow("Papers", desc: "RC, insurance, PUC", icon: "folder") { nav.openSheet("glovebox") }
                Hairline(start: 66)
                ListRow("Spec sheet", desc: "Oil, tyres, chain, plugs", icon: "spec") { nav.openSheet("specs") }
            }

            // Recent: the latest fill-up and workshop visit.
            let lastFill = v.fuel.max { $0.ts < $1.ts }
            let lastRec = v.records.max { $0.date < $1.date }
            if lastFill != nil || lastRec != nil {
                Gap(20)
                ListCard(title: "Recent") {
                    if let x = lastFill {
                        ListRow("Fuel · \(f.num(x.litres, 1)) L", desc: "\(f.ago(x.ts)) · \(cur)\(f.num(x.cost))", icon: "fuel", chevron: false)
                    }
                    if let r = lastRec {
                        if lastFill != nil { Hairline() }
                        ListRow(r.title, desc: "\(f.ago(r.date)) · \(f.num(r.odo)) km", icon: "wrench", chevron: false)
                    }
                }
            }
        }
    }
}

/// "340 km", "12 days", "120 km late".
func dueText(_ st: ServiceStatus, _ f: Fmt) -> (String, String) {
    if st.status == .OVERDUE { return st.overdueKm > 0 ? (f.short(st.overdueKm), "km overdue") : (f.short(Double(st.overdueDays)), st.overdueDays == 1 ? "day overdue" : "days overdue") }
    if st.byTime || st.remKm == nil { return (f.short(st.remDays.map(Double.init)), st.remDays == 1 ? "day" : "days") }
    return (f.short(st.remKm), "km")
}

/// A smooth-ish line through values, scaled to the frame.
struct Spark: Shape {
    let vals: [Double]
    func path(in r: CGRect) -> Path {
        var p = Path()
        guard vals.count > 1, let lo = vals.min(), let hi = vals.max() else { return p }
        let span = max(hi - lo, 0.001)
        let pts = vals.enumerated().map { i, v in CGPoint(x: r.minX + r.width * CGFloat(i) / CGFloat(vals.count - 1), y: r.maxY - 4 - (r.height - 8) * CGFloat((v - lo) / span)) }
        p.move(to: pts[0])
        for i in 1..<pts.count {
            let a = pts[i - 1], b = pts[i], mx = (a.x + b.x) / 2
            p.addCurve(to: b, control1: CGPoint(x: mx, y: a.y), control2: CGPoint(x: mx, y: b.y))
        }
        return p
    }
}

/// Mileage over the last tanks: a smooth line over a soft fill, a dot on each tank, the last one labelled, and the
/// usual mileage as a dashed line.
struct FuelTrend: View {
    let vals: [Double]
    let usual: Double?
    let f: Fmt
    @Environment(\.w) private var c
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height - 18
            let lo = (vals + [usual ?? vals[0]]).min()! * 0.96, hi = (vals + [usual ?? vals[0]]).max()! * 1.02
            let span = max(hi - lo, 0.001)
            let pts = vals.enumerated().map { i, v in CGPoint(x: 6 + (w - 12) * CGFloat(i) / CGFloat(vals.count - 1), y: 18 + h - 6 - (h - 12) * CGFloat((v - lo) / span)) }
            let line = Path { p in
                p.move(to: pts[0])
                for i in 1..<pts.count { let a = pts[i - 1], b = pts[i], mx = (a.x + b.x) / 2; p.addCurve(to: b, control1: CGPoint(x: mx, y: a.y), control2: CGPoint(x: mx, y: b.y)) }
            }
            let area = Path { p in p.addPath(line); p.addLine(to: CGPoint(x: pts.last!.x, y: g.size.height)); p.addLine(to: CGPoint(x: pts[0].x, y: g.size.height)); p.closeSubpath() }
            ZStack(alignment: .topLeading) {
                area.fill(LinearGradient(colors: [c.accent.opacity(0.18), c.accent.opacity(0)], startPoint: .top, endPoint: .bottom))
                if let usual {
                    let y = 18 + h - 6 - (h - 12) * CGFloat((usual - lo) / span)
                    Path { p in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: w, y: y)) }
                        .stroke(c.inkA(0.25), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
                    Txt("usual", T.rowSub.with(size: 11), c.ink3).position(x: 18, y: y - 8)
                }
                line.stroke(c.accent, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                ForEach(Array(pts.enumerated()), id: \.offset) { i, p in
                    let last = i == pts.count - 1
                    Circle().fill(last ? c.accent : c.card).frame(width: last ? 9 : 6, height: last ? 9 : 6)
                        .overlay(Circle().strokeBorder(c.accent, lineWidth: last ? 0 : 1.5))
                        .position(p)
                }
                Txt("\(f.num(vals.last!, 1))", T.rowSub.with(size: 12, weight: 650), c.ink)
                    .position(x: min(pts.last!.x, w - 14), y: pts.last!.y - 13)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Mileage over the last \(vals.count) tanks, latest \(f.num(vals.last!, 1)) km per litre")
    }
}
