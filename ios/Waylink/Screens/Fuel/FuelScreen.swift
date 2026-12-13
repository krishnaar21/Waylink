import SwiftUI
import WaylinkCore

private let WORDS = ["no", "one", "two", "three"]

/// The Fuel page, a port of fuel() in web-v0/js/views.js.
struct FuelScreen: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c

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
            PageHead("Fuel", sub: "Fill-ups for \(clip(vehicleTitle(s), 24))", onBack: { nav.goPage(nil) }) {
                CircleBtn("plus", "Log fuel") { nav.openSheet("fuel:new") }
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
                    Btn("Log fuel", icon: "fuel", small: true, fill: true) { nav.openSheet("fuel:new") }
                    Btn("Pumps nearby", kind: .line, icon: "pin", small: true, fill: true) { nav.openKey("nearby:fuel") }
                }
                .padding(.top, 16)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(24)
            if DummyAds.top(s) { AdBanner(slot: 3) { nav.openKey(DummyAds.REMOVE) }.padding(.top, 14) }

            SectionGap()
            SectionHead("Mileage", help: { nav.help("mileage") }) { Txt("Full tank to full tank", T.eyebrow.with(size: 14), c.ink3) }
            MileageScale(fs: fs, f: f)
            HStack(spacing: 0) {
                Stat(label: "Average", value: f.num(fs.avg, 1), unit: "km/L, last 3")
                c.line.frame(width: 1)
                Stat(label: "Last tank", value: f.num(fs.lastTank, 1), unit: "km/L")
                c.line.frame(width: 1)
                Stat(label: "Lifetime", value: f.num(fs.lifetime, 1), unit: plural(fs.tanks.count, "tank", "tanks"))
            }
            .fixedSize(horizontal: false, vertical: true)
            .card(20).padding(.top, 12)
            if fs.tanks.count >= 2 {
                VStack(alignment: .leading, spacing: 0) {
                    Txt("km per litre, by tank", T.eyebrow, c.ink3).padding(.horizontal, 6).padding(.bottom, 6)
                    MileageChart(fs: fs, f: f)
                }
                .padding(.horizontal, 14).padding(.top, 18).padding(.bottom, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(20).padding(.top, 12)
            }
            Txt("Counted between full tanks only.", T.row.with(size: 13.5, lineHeight: 21), c.ink3)
                .padding(.horizontal, 4).padding(.top, 12)

            SectionGap()
            SectionHead("Cost", help: { nav.help("cost") })
            let service = v.records.reduce(0) { $0 + $1.cost }
            VStack(spacing: 0) {
                Kv(label: "Cost per km", value: fs.costPerKm.map { cur + f.num($0, 2) } ?? "—")
                Hairline()
                Kv(label: "Last 30 days", value: "\(plural(fs.last30.count, "fill", "fills")) · \(f.num(fs.last30.litres, 1)) L · \(cur)\(f.num(fs.last30.cost))")
                Hairline()
                Kv(label: "All fuel", value: cur + f.num(fs.totalSpent))
                Hairline()
                // Total cost of ownership: fuel plus every workshop visit's bill.
                Kv(label: "Service & repairs", value: cur + f.num(service))
                Hairline()
                Kv(label: "Total to run", value: cur + f.num(fs.totalSpent + service))
                Hairline()
                Kv(label: "Price per litre", value: cur + f.num(fuelPriceOf(s), 2), edit: true) { nav.openSheet("fuelprice") }
            }
            .padding(.horizontal, 20).padding(.vertical, 2)
            .card(20)

            SectionGap()
            SectionHead("Fill-ups") { Txt("\(entries.count)", T.eyebrow.with(size: 14), c.ink3) }
            if entries.isEmpty {
                VStack(spacing: 6) {
                    Txt("No fill-ups yet", T.tileTitle.with(size: 20), c.ink)
                    Txt("Tap Log fuel at the pump.", T.row.with(size: 14.5), c.ink3)
                }
                .frame(maxWidth: .infinity).padding(.horizontal, 22).padding(.vertical, 30)
                .card(20)
            } else {
                let ads = DummyAds.lists(s)
                ListCard {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { i, e in
                        if ads && i == 3 { Hairline(); AdRow(slot: 3) }
                        if i > 0 { Hairline(start: 20) }
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 5) {
                                Txt(dMed(e.ts), T.body.with(weight: 500, lineHeight: 21.6, tracking: -0.01), c.ink)
                                Txt("\(e.full ? "Full" : "Top-up") · \(f.num(e.odo)) km · \(cur)\(f.num(e.cost))", T.row.with(lineHeight: 20.3), c.ink3, maxLines: 1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if let k = kmplById[e.id] { BigValue(value: f.num(k, 1), unit: "km/L", size: 26) }
                            else { BigValue(value: f.num(e.litres, 1), unit: "L", size: 26) }
                        }
                        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 20)
                        .contentShape(Rectangle())
                        .pressable(label: "Fill-up, \(dMed(e.ts))") { nav.openSheet("fuel:\(e.id)") }
                    }
                    // Fewer than four entries: the ad goes at the end, so the slot still shows.
                    if ads && entries.count <= 3 { Hairline(); AdRow(slot: 3) }
                }
            }
        }
    }
}

private struct Stat: View {
    let label, value, unit: String
    @Environment(\.w) private var c
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Txt(label, T.eyebrow, c.ink3, maxLines: 1)
            Gap(10)
            Txt(value, T.big(30), c.ink, maxLines: 1)
            Gap(6)
            Txt(unit, T.unit, c.ink3, maxLines: 1)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct Kv: View {
    let label, value: String
    var edit = false
    var onClick: (() -> Void)? = nil
    @Environment(\.w) private var c
    var body: some View {
        let row = HStack(spacing: 0) {
            Txt(label, T.body.with(size: 15.5, lineHeight: 22.5), c.ink, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
            Txt(value, T.body.with(size: 15.5, weight: 500, lineHeight: 22.5), c.ink, maxLines: 1).padding(.leading, 12)
            if edit { Ic("edit", size: 16, tint: c.ink4).padding(.leading, 8) }
        }
        .padding(.vertical, 15)
        .contentShape(Rectangle())
        if let onClick { row.pressable(label: "\(label), \(value)", action: onClick) } else { row }
    }
}

/// Where this tank sits between your thirstiest and thriftiest (mileageScale in views.js).
private struct MileageScale: View {
    let fs: FuelStats
    let f: Fmt
    @Environment(\.w) private var c
    var body: some View {
        if fs.tanks.count >= 2, let last = fs.lastTank {
            let vals = fs.tanks.map(\.kmpl)
            let lo = vals.min()!, hi = vals.max()!
            let pos = min(max((last - lo) / max(0.1, hi - lo), 0), 1)
            let verdict = pos > 0.66 ? "One of your best tanks." : pos < 0.33 ? "Thirstier than usual. Check tyre pressure and chain." : "About your usual."
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Txt("This tank", T.body.with(size: 17, weight: 600, lineHeight: 25.5), c.ink)
                        Txt(verdict, T.row.with(size: 14), c.ink2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    BigValue(value: f.num(last, 1), unit: "km/L", size: 40)
                }
                Gap(36)
                GeometryReader { g in
                    HStack(spacing: 4) {
                        ForEach(0..<10, id: \.self) { i in
                            UnevenRoundedRectangle(topLeadingRadius: i == 0 ? 6 : 3, bottomLeadingRadius: i == 0 ? 6 : 3,
                                                   bottomTrailingRadius: i == 9 ? 6 : 3, topTrailingRadius: i == 9 ? 6 : 3)
                                .fill(Color.lerp(c.segOff, c.sage, Double(i) / 9))
                        }
                    }
                    // The pin: a dark bubble with a little tail, centred over this tank's place on the scale.
                    VStack(spacing: 0) {
                        Txt(f.num(last, 1), T.chip, c.bg).padding(.horizontal, 8).padding(.vertical, 3).background(c.ink, in: Capsule())
                        Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: 8, y: 0)); p.addLine(to: CGPoint(x: 4, y: 4)); p.closeSubpath() }
                            .fill(c.ink).frame(width: 8, height: 4)
                    }
                    .fixedSize()
                    .position(x: g.size.width * pos, y: -14)
                }
                .frame(height: 12)
                Gap(10)
                HStack(spacing: 0) {
                    Txt("\(f.num(lo, 1)) thirstiest", T.rowSub, c.ink3).frame(maxWidth: .infinity, alignment: .leading)
                    Txt("Usual", T.rowSub, c.ink3)
                    Txt("\(f.num(hi, 1)) best", T.rowSub.with(weight: 600), c.sageInk, maxLines: 1).frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 18)
            .card(20)
        }
    }
}

/// km per litre for the last eight full tanks, with the average as a dashed accent line.
private struct MileageChart: View {
    let fs: FuelStats
    let f: Fmt
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks

    var body: some View {
        let t = fs.tanks.takeLast(8)
        let vals = t.map(\.kmpl)
        let avg = fs.avg
        let lo0 = min(vals.min()!, avg ?? .infinity), hi0 = max(vals.max()!, avg ?? -.infinity)
        let padv = max(0.6, (hi0 - lo0) * 0.25)
        let lo = (lo0 - padv).rounded(.down), hi = (hi0 + padv).rounded(.up)
        let iMax = vals.firstIndex(of: vals.max()!)!, iMin = vals.firstIndex(of: vals.min()!)!
        let labelled: Set<Int> = [iMax, iMin, vals.count - 1]
        let mono = Font(Fonts.uiFont(TStyle(face: .mono, size: 9, lineHeight: 9), looks: looks))
        let avgF = Font(Fonts.uiFont(TStyle(face: .mono, size: 9.5, lineHeight: 9.5), looks: looks))
        let valF = Font(Fonts.uiFont(T.big(13).with(weight: 500), looks: looks))
        let desc = t.map { "\(dShort($0.ts)) \(f.num($0.kmpl, 1)) km/L" }.joined(separator: "; ")
        Canvas { ctx, size in
            let sc = size.width / 340
            let pl = 30 * sc, pr = 16 * sc, pt = 22 * sc, pb = 30 * sc
            let wd = size.width, h = size.height
            func x(_ i: Int) -> CGFloat { t.count == 1 ? pl + (wd - pl - pr) / 2 : pl + CGFloat(i) * (wd - pl - pr) / CGFloat(t.count - 1) }
            func y(_ v: Double) -> CGFloat { pt + CGFloat((hi - v) / (hi - lo == 0 ? 1 : hi - lo)) * (h - pt - pb) }
            func line(_ a: CGPoint, _ b: CGPoint) -> Path { var p = Path(); p.move(to: a); p.addLine(to: b); return p }
            for v in [lo, (lo + hi) / 2, hi] {
                ctx.stroke(line(CGPoint(x: pl, y: y(v)), CGPoint(x: wd - pr, y: y(v))), with: .color(c.line), lineWidth: 1)
                ctx.draw(Text(verbatim: f.num(v, 0)).font(mono).foregroundColor(c.ink3), at: CGPoint(x: pl - 8, y: y(v)), anchor: .trailing)
            }
            if let a = avg {
                ctx.stroke(line(CGPoint(x: pl, y: y(a)), CGPoint(x: wd - pr, y: y(a))), with: .color(c.accent), style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                let txt = ctx.resolve(Text(verbatim: "avg \(f.num(a, 1))").font(avgF).foregroundColor(c.accent))
                let ts = txt.measure(in: size)
                ctx.fill(Path(roundedRect: CGRect(x: pl + 2, y: y(a) - 17, width: ts.width + 8, height: 13), cornerRadius: 3), with: .color(c.card))
                ctx.draw(txt, at: CGPoint(x: pl + 6, y: y(a) - 17 + 6.5), anchor: .leading)
            }
            var path = Path()
            for (i, p) in t.enumerated() { let pt = CGPoint(x: x(i), y: y(p.kmpl)); if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) } }
            ctx.stroke(path, with: .color(c.ink), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            for (i, p) in t.enumerated() {
                let o = CGPoint(x: x(i), y: y(p.kmpl))
                let dot = Path(ellipseIn: CGRect(x: o.x - 4.5, y: o.y - 4.5, width: 9, height: 9))
                ctx.fill(dot, with: .color(c.card)); ctx.stroke(dot, with: .color(c.ink), lineWidth: 2)
                if labelled.contains(i) {
                    let below = i == iMin && i != iMax
                    ctx.draw(Text(verbatim: f.num(p.kmpl, 1)).font(valF).foregroundColor(c.ink), at: CGPoint(x: o.x, y: below ? o.y + 8 : o.y - 10), anchor: below ? .top : .bottom)
                }
                ctx.draw(Text(verbatim: dShort(p.ts)).font(mono).foregroundColor(c.ink3), at: CGPoint(x: o.x, y: h - 8), anchor: .bottom)
            }
        }
        .frame(height: 168)
        .accessibilityElement().accessibilityLabel("Mileage per full tank: \(desc)")
    }
}
