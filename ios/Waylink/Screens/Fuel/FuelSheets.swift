import SwiftUI
import WaylinkCore

private func two(_ n: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), n) }

/// Builds the Fuel sheets ("fuel:<id|new>", "fuelprice"), or nil.
@MainActor
func fuelSheet(_ key: String, _ x: SheetCtx) -> SheetSpec? {
    let arg = key.substringAfter(":", "")
    switch key.substringBefore(":") {
    case "fuel":
        let isNew = arg == "new"
        if !isNew && !x.s.vehicle.fuel.contains(where: { $0.id == arg }) { return nil }
        return SheetSpec(isNew ? "Log fuel" : "Fill-up", "Fuel · \(clip(vehicleTitle(x.s), 18))") { FuelBody(id: isNew ? nil : arg) }
    case "fuelprice":
        return SheetSpec("Price per litre", "Fuel") { PriceBody() }
    default: return nil
    }
}

private struct FuelBody: View {
    let id: String?
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var loaded = false
    @State private var odo = ""
    @State private var litres = ""
    @State private var cost = ""
    @State private var full = true
    @State private var ts = nowMs()

    var body: some View {
        let s = m.s, v = s.vehicle, f = m.fmt(), cur = s.country.cur
        let price = fuelPriceOf(s)
        let litresB = Binding(get: { litres }, set: { x in
            litres = decimalOnly(6)(x)
            if let l = parseNum(litres), l > 0, price > 0 { cost = two(l * price) }
        })
        let costB = Binding(get: { cost }, set: { x in
            cost = decimalOnly(9)(x)
            if let p = parseNum(cost), p > 0, price > 0 { litres = two(p / price) }
        })
        Group {
            FormField("Odometer") { Input(filtered($odo, decimalOnly(9)), placeholder: "0", suffix: "km", label: "Odometer", kind: .decimal) }
            Two(left: { FormField("Litres") { Input(litresB, placeholder: "0.00", suffix: "L", label: "Litres", kind: .decimal) } },
                right: { FormField("Paid") { Input(costB, placeholder: "0", suffix: cur, label: "Paid", kind: .decimal) } })
            Hint("\(cur)\(f.num(price, 2)) a litre. Fill either one; the other follows.")
            Gap(16)
            ListCard(flat: true) {
                // The (i) sits right after the title, so what "to the brim" means is one tap from the words.
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 0) {
                            Txt("Filled to the brim", T.body.with(lineHeight: 22.4), c.ink, maxLines: 1)
                            Ic("info", size: 17, tint: c.ink3).frame(width: 36, height: 36)
                                .pressable(label: "What filling to the brim means", scale: 0.9) { nav.open("help:brim") }
                        }
                        Txt("Needed to work out mileage", T.row.with(lineHeight: 20.3), c.ink3, maxLines: 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    WSwitch(on: full, label: "Filled to the brim") { full.toggle() }
                }
                .padding(.horizontal, 16).padding(.top, 9).padding(.bottom, 11)
            }
            Gap(4)
            FormField("Date and time") { DateField(ts, label: "Date and time", max: nowMs() + 3_600_000, withTime: true) { ts = $0 } }
            Gap(24)
            Btn("Save", icon: "check", fill: true) {
                if let err = m.saveFuel(id, odo: parseNum(odo), litres: parseNum(litres), cost: parseNum(cost), full: full, ts: ts, price: price) { m.toast(err) } else { nav.close() }
            }
            if let id {
                Gap(8)
                Btn("Delete fill-up", kind: .danger, fill: true) { m.deleteFuel(id); nav.close() }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let e = id.flatMap { i in v.fuel.first { $0.id == i } }
            odo = numText(e?.odo ?? v.odo)
            litres = e.map { numText($0.litres) } ?? ""
            cost = e.map { numText($0.cost) } ?? ""
            full = e?.full ?? true
            ts = e?.ts ?? nowMs()
        }
    }
}

private struct PriceBody: View {
    @EnvironmentObject var m: AppModel
    @EnvironmentObject var nav: Shell
    @Environment(\.w) private var c
    @State private var text: String? = nil

    var body: some View {
        let s = m.s, f = m.fmt(), cur = s.country.cur
        let price = fuelPriceOf(s)
        let tb = Binding(get: { text ?? two(price).replacingOccurrences(of: ".00", with: "") }, set: { text = decimalOnly(8)($0) })
        Gap(12)
        Lead("Fills in the cost when you log fuel.")
        if s.country.code == "IN" {
            let area = s.profile.fuelArea
            let found = FuelPrices.lookup(area?.state, area?.place, s.profile.city)
            let p = FuelPrices.AS_OF.split(separator: "-").compactMap { Int($0) }
            let asOf = p.count == 3 ? "\(p[2]) \(["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][p[1] - 1])" : FuelPrices.AS_OF
            VStack(alignment: .leading, spacing: 0) {
                if let found, let fp = found.price {
                    HStack {
                        VStack(alignment: .leading, spacing: 0) {
                            Txt("Petrol in \(found.state)", T.eyebrow, c.ink3)
                            BigValue(value: cur + f.num(fp, 2), unit: "a litre", size: 28)
                            Txt("\((area?.place).flatMap { $0.isEmpty ? nil : $0 } ?? s.profile.city.ifEmpty(found.state)) · rate on \(asOf)", T.rowSub, c.ink4)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        if abs(fp - price) < 0.005 { Chip("In use", icon: "check", on: true) {} }
                        else { Chip("Use") { m.useFuelPrice(fp); text = two(fp) } }
                    }
                } else {
                    Txt(found != nil ? "No rate for \(found!.state) yet. Enter the pump price below." : "Add your city in Profile, or use your location, to see the petrol rate where you ride.", T.row.with(size: 14), c.ink2)
                }
                Gap(12)
                // web fuel-locate: find the state from where the phone is, and use its rate
                Btn(m.live.locating ? "Finding you…" : found != nil ? "Update from my location" : "Use my location", kind: .line, icon: "pin", small: true, fill: true) {
                    if m.live.locating { return }
                    nav.needLocation { m.fuelHere() }
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(20).padding(.top, 16)
        }
        FormField("Your price") { Input(tb, placeholder: "0", suffix: cur, label: "Your price", kind: .decimal) }
        if s.country.code == "IN" { Hint("Rates are state averages that come with the app. Your pump may differ by a rupee or two, and logging a fill-up with litres and cost updates this for you.") }
        Gap(24)
        Btn("Save", fill: true) {
            if let n = parseNum(tb.wrappedValue), n > 0 { m.setFuelPrice(n); nav.close() } else { m.toast("Enter a price.") }
        }
    }
}

/// Two tank cross-sections side by side: stopped at the pump's click and filled to the brim.
struct BrimPicture: View {
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 12) {
            BrimTank(level: 0.74, brim: false, title: "At the click", sub: "Gap changes each time", mark: c.amber)
            BrimTank(level: 1, brim: true, title: "To the brim", sub: "Same line every time", mark: c.sage)
        }
        .padding(.horizontal, 12).padding(.vertical, 16)
        .card(20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Two fuel tanks. Left: stopped at the click, with a gap below the filler neck. Right: filled to the brim, fuel up into the neck.")
    }
}

private struct BrimTank: View {
    let level: CGFloat
    let brim: Bool
    let title, sub: String
    let mark: Color
    @Environment(\.w) private var c
    var body: some View {
        VStack(spacing: 0) {
            Canvas { ctx, size in
                let w = size.width, h = size.height
                let bodyW = min(w * 0.86, h * 1.25), left = (w - bodyW) / 2
                let neckW = bodyW * 0.26, neckH = h * 0.16
                let bodyTop = neckH, bodyH = h - neckH - 2
                let neckL = (w - neckW) / 2, r: CGFloat = 18
                var outline = Path()
                outline.move(to: CGPoint(x: neckL, y: 0)); outline.addLine(to: CGPoint(x: neckL, y: bodyTop))
                outline.addLine(to: CGPoint(x: left + r, y: bodyTop)); outline.addQuadCurve(to: CGPoint(x: left, y: bodyTop + r), control: CGPoint(x: left, y: bodyTop))
                outline.addLine(to: CGPoint(x: left, y: bodyTop + bodyH - r)); outline.addQuadCurve(to: CGPoint(x: left + r, y: bodyTop + bodyH), control: CGPoint(x: left, y: bodyTop + bodyH))
                outline.addLine(to: CGPoint(x: left + bodyW - r, y: bodyTop + bodyH)); outline.addQuadCurve(to: CGPoint(x: left + bodyW, y: bodyTop + bodyH - r), control: CGPoint(x: left + bodyW, y: bodyTop + bodyH))
                outline.addLine(to: CGPoint(x: left + bodyW, y: bodyTop + r)); outline.addQuadCurve(to: CGPoint(x: left + bodyW - r, y: bodyTop), control: CGPoint(x: left + bodyW, y: bodyTop))
                outline.addLine(to: CGPoint(x: neckL + neckW, y: bodyTop)); outline.addLine(to: CGPoint(x: neckL + neckW, y: 0))
                var inside = outline; inside.closeSubpath()
                let top = brim ? neckH * 0.35 : bodyTop + bodyH * (1 - level)
                ctx.drawLayer { l in
                    l.clip(to: inside)
                    l.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .color(c.inkA(0.06)))
                    l.fill(Path(CGRect(x: 0, y: top, width: w, height: h - top)), with: .color(c.accent.opacity(0.85)))
                }
                ctx.stroke(outline, with: .color(c.ink), lineWidth: 2)
                var ml = Path(); ml.move(to: CGPoint(x: left - 4, y: top)); ml.addLine(to: CGPoint(x: left + bodyW + 4, y: top))
                ctx.stroke(ml, with: .color(mark), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                if !brim { ctx.fill(Path(roundedRect: CGRect(x: left + 3, y: bodyTop + 2, width: bodyW - 6, height: top - bodyTop - 2), cornerRadius: r * 0.6), with: .color(mark.opacity(0.25))) }
            }
            .frame(height: 118)
            Gap(10)
            Txt(title, T.rowTitle.with(size: 14), c.ink).multilineTextAlignment(.center)
            Txt(sub, T.rowSub.with(size: 12), c.ink3).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}
