import SwiftUI
import WaylinkCore

private let WORDS = ["no", "one", "two", "three"]

/// The Fuel page, a port of fuel() in web-v0/js/views.js.
struct FuelScreen: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.barBack) private var barBack
    @Environment(\.w) private var c
    @State private var showAll = false

    var body: some View {
        let s = m.s, f = m.fmt(), v = s.vehicle
        let fs = fuelStats(v)
        let cur = s.country.cur
        let entries = v.fuel.sorted { $0.odo != $1.odo ? $0.odo > $1.odo : $0.ts > $1.ts }
        let kmplById = Dictionary(fs.tanks.map { ($0.id, $0.kmpl) }, uniquingKeysWith: { a, _ in a })
        let tankL = f.num(fs.tank, fs.tank.truncatingRemainder(dividingBy: 1) != 0 ? 1 : 0)
        let hasRange = fs.range != nil
        let n = fs.tanks.count
        Page(bottom: TABBAR_H) {
            PageHead("Fuel", sub: "Full tank to full tank", onBack: { nav.goPage(nil) }) {
                if !barBack { CircleBtn("plus", "Log fuel") { nav.openSheet("fuel:new") } }
            }
            // Range card (Widgets, Krishna 2026-12-13): km left with a reserve chip, the 6-bar E–F gauge,
            // one line on how it was worked out, then Log fuel and Pumps nearby.
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center) {
                    Txt("Range left", T.eyebrow, c.ink3)
                    Spacer(minLength: 8)
                    if fs.onReserve {
                        Txt("On reserve", T.eyebrow.with(size: 12.5, weight: 600), c.red, maxLines: 1)
                            .padding(.horizontal, 10).frame(height: 24)
                            .background(c.tintRed, in: Capsule())
                    }
                }
                Gap(8)
                if hasRange { BigValue(value: "≈" + f.num(fs.range), unit: "km", size: 34) } else { Txt("—", T.verdict, c.ink) }
                Gap(14)
                HStack(spacing: 8) {
                    Txt("E", T.eyebrow.with(size: 12), c.ink3)
                    Segs(tones: (0..<6).map { i in i < (fs.bars ?? 0) ? (fs.onReserve ? Tone.bad : Tone.neutral) : nil }, height: 7, gap: 4)
                    Txt("F", T.eyebrow.with(size: 12), c.ink3)
                }
                Gap(10)
                Txt((fs.litresLeft.map { "≈\(f.num($0, 1)) of \(tankL) L" } ?? "\(tankL) L tank · \(f.num(fs.reserve, 1)) L reserve") +
                    (fs.sinceFull.map { " · \(f.num($0)) km since full" } ?? ""), T.rowSub, c.ink3)
                Hairline().padding(.vertical, 14)
                Txt(hasRange ? "Based on your last \(n >= 3 ? "three" : WORDS.getOrNull(n) ?? "\(n)") full \(n == 1 ? "tank" : "tanks") at \(f.num(fs.avg, 1))\u{00A0}km\u{2060}/\u{2060}L."
                    : !v.fuel.isEmpty ? "Fill to the brim once more to see your range." : "Log a full tank to see your range.",
                    T.rowSub, c.ink2)
                if !hasRange || fs.tanks.count < 3 {
                    Txt("What’s “to the brim”?", T.link, c.ink2)
                        .padding(.top, 6)
                        .pressable(label: "What filling to the brim means") { nav.help("brim") }
                }
                HStack(spacing: 8) {
                    Btn("Log fuel", icon: "fuel", fill: true) { nav.openSheet("fuel:new") }
                    Btn("Pumps nearby", kind: .soft, icon: "pin", fill: true) { nav.openKey("nearby:fuel") }
                }
                .padding(.top, 16)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(20)
            if DummyAds.top(s) { AdBanner(slot: 3) { nav.openKey(DummyAds.REMOVE) }.padding(.top, 14) }

            // Mileage (r35): last tank big, usual beside it, a soft trend line, then three money stats.
            VStack(alignment: .leading, spacing: 0) {
                CardTitle("Mileage") {
                    Ic("info", size: 15, tint: c.ink4).pressable(label: "About mileage") { nav.help("mileage") }
                }
                if n == 0 {
                    Txt("Fill to full twice to see km/L.", T.row.with(size: 14.5), c.ink3)
                } else {
                    HStack(alignment: .bottom, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            BigValue(value: f.num(fs.lastTank, 1), unit: "km/L", size: 28, unitSize: 12)
                            Txt(fs.avg.map { "Usual \(f.num($0, 1)) km/L" } ?? "Last tank", T.rowSub.with(size: 12.5), c.ink3, maxLines: 2)
                                .frame(maxWidth: 130, alignment: .leading)
                        }
                        Spacer(minLength: 0)
                        if n >= 2 { FuelTrend(vals: fs.tanks.suffix(6).map(\.kmpl)).frame(width: 150, height: 50) }
                    }
                }
                Hairline().padding(.top, 14)
                HStack(alignment: .top, spacing: 8) {
                    MiniStat(label: "Cost per km", value: fs.costPerKm.map { cur + f.num($0, 1) } ?? "—")
                    MiniStat(label: "Price per L", value: cur + f.num(fuelPriceOf(s))) { nav.openSheet("fuelprice") }
                    MiniStat(label: "Last 30 days", value: cur + f.short(fs.last30.cost))
                }
                .padding(.top, 12)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(20).padding(.top, 12)

            // Fill-ups (r35): grey pump tile, litres and cost, when and odometer, a Full / Top-up tag.
            VStack(alignment: .leading, spacing: 0) {
                CardTitle("Fill-ups") {
                    if entries.count > 5 {
                        Txt(showAll ? "Fewer" : "All \(entries.count)", T.rowSub.with(weight: 600), c.ink, maxLines: 1)
                            .pressable(label: showAll ? "Show fewer" : "Show all fill-ups") { withAnimation(.easeOut(duration: 0.2)) { showAll.toggle() } }
                    }
                }
                if entries.isEmpty {
                    Txt("No fill-ups yet. Tap + at the pump.", T.row.with(size: 14.5), c.ink3.opacity(0.8))
                } else {
                    let ads = DummyAds.lists(s)
                    let shown = showAll ? entries : Array(entries.prefix(5))
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, e in
                        if ads && i == 3 { Hairline(); AdRow(slot: 3, start: 0) }
                        if i > 0 { Hairline() }
                        HStack(spacing: 12) {
                            IconTile("fuel", size: Tile.size, radius: Tile.radius, iconSize: Tile.icon, bg: c.inkA(0.06), tint: c.ink2)
                            VStack(alignment: .leading, spacing: 1) {
                                Txt("\(f.num(e.litres, 1)) L · \(cur)\(f.num(e.cost))", T.body.with(size: 15.5, weight: 550), c.ink, maxLines: 1)
                                Txt("\(when(e.ts, f)) · \(f.num(e.odo)) km" + (kmplById[e.id].map { " · \(f.num($0, 1)) km/L" } ?? ""), T.rowSub.with(size: 13), c.ink3, maxLines: 1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            FuelTag(full: e.full)
                        }
                        .padding(.top, i == 0 ? 0 : 12).padding(.bottom, i == shown.count - 1 ? 0 : 12)
                        .contentShape(Rectangle())
                        .pressable(label: "Fill-up, \(dMed(e.ts))", scale: 0.99) { nav.openSheet("fuel:\(e.id)") }
                    }
                    if ads && shown.count <= 3 { Hairline(); AdRow(slot: 3, start: 0) }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(20, empty: entries.isEmpty).padding(.top, 12)

            // Running costs kept from the old Cost section, so nothing is lost.
            let service = v.records.reduce(0) { $0 + $1.cost }
            VStack(alignment: .leading, spacing: 0) {
                CardTitle("Cost to run") {
                    Ic("info", size: 15, tint: c.ink4).pressable(label: "About cost") { nav.help("cost") }
                }
                Kv(label: "All fuel", value: cur + f.num(fs.totalSpent))
                Hairline()
                Kv(label: "Service & repairs", value: cur + f.num(service))
                Hairline()
                Kv(label: "Total", value: cur + f.num(fs.totalSpent + service))
                Hairline()
                Kv(label: "Last 30 days", value: "\(plural(fs.last30.count, "fill", "fills")) · \(f.num(fs.last30.litres, 1)) L", last: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(20).padding(.top, 12)
            Txt("Mileage is counted between full tanks only.", T.row.with(size: 13.5, lineHeight: 21), c.ink3)
                .padding(.horizontal, 16).padding(.top, 12)
        }
    }
}

private struct Kv: View {
    let label, value: String
    var edit = false
    var last = false
    var onClick: (() -> Void)? = nil
    @Environment(\.w) private var c
    var body: some View {
        let row = HStack(spacing: 0) {
            Txt(label, T.body.with(size: 15, lineHeight: 21), c.ink2, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
            Txt(value, T.body.with(size: 15, weight: 600, lineHeight: 21), c.ink, maxLines: 1).padding(.leading, 12)
            if edit { Ic("edit", size: 16, tint: c.ink4).padding(.leading, 8) }
        }
        .padding(.top, 11).padding(.bottom, last ? 0 : 11)
        .contentShape(Rectangle())
        if let onClick { row.pressable(label: "\(label), \(value)", action: onClick) } else { row }
    }
}

/// "3 days ago" for the last week, then "10 Dec".
private func when(_ ts: Int, _ f: Fmt) -> String {
    nowMs() - ts < 7 * 86_400_000 ? f.ago(ts).capitalizedFirst : dShort(ts)
}

private extension String { var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() } }

/// .srow cell: small grey label over a 17 bold value; tap edits when given.
private struct MiniStat: View {
    let label, value: String
    var onClick: (() -> Void)? = nil
    @Environment(\.w) private var c
    var body: some View {
        let v = VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Txt(label, T.rowSub.with(size: 12, weight: 500), c.ink3, maxLines: 1)
                if onClick != nil { Ic("edit", size: 11, tint: c.ink4) }
            }
            Txt(value, T.body.with(size: 17, weight: 650), c.ink, maxLines: 1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        if let onClick { v.pressable(label: "\(label), \(value)", action: onClick) } else { v }
    }
}

/// .tag: Full is a soft filled pill, Top-up a dashed outline.
private struct FuelTag: View {
    let full: Bool
    @Environment(\.w) private var c
    var body: some View {
        Txt(full ? "Full" : "Top-up", T.chip.with(size: 11.5, weight: 600), c.ink2, maxLines: 1)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(full ? c.inkA(0.06) : .clear, in: Capsule())
            .overlay { if !full { Capsule().stroke(c.line, style: StrokeStyle(lineWidth: 1, dash: [3, 3])) } }
    }
}

/// The mileage sparkline with a soft fill and an end dot, like the mock's week line.
private struct FuelTrend: View {
    let vals: [Double]
    @Environment(\.w) private var c
    var body: some View {
        GeometryReader { g in
            let r = CGRect(origin: .zero, size: g.size)
            let line = Spark(vals: vals).path(in: r)
            let end = endPoint(r)
            ZStack {
                area(line, r).fill(LinearGradient(colors: [c.ink.opacity(0.14), c.ink.opacity(0)], startPoint: .top, endPoint: .bottom))
                line.stroke(c.ink, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                Circle().fill(c.card).overlay(Circle().stroke(c.ink, lineWidth: 2)).frame(width: 7, height: 7).position(end)
            }
        }
        .accessibilityHidden(true)
    }
    private func area(_ line: Path, _ r: CGRect) -> Path {
        var p = line
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
    private func endPoint(_ r: CGRect) -> CGPoint {
        guard let lo = vals.min(), let hi = vals.max(), let last = vals.last else { return .zero }
        let span = max(hi - lo, 0.001)
        return CGPoint(x: r.maxX, y: r.maxY - 4 - (r.height - 8) * CGFloat((last - lo) / span))
    }
}
