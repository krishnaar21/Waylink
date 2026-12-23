import SwiftUI
import WaylinkCore

/* Service pieces shared by Today and the Logbook: the verdict hero, a reminder row, its gauge (Android Service.kt). */

/// How many of [n] gauge segments are still "fresh" for a job.
func freshSegs(_ st: ServiceStatus, _ n: Int) -> Int { st.status == .OVERDUE ? 0 : max(1, Int(((1 - st.frac) * Double(n)).rounded())) }

/// The service gauge with the job's tone (web .fgauge). In list rows it is grey; in a sheet it keeps the tone
/// and gets E and F at its ends.
struct JobGauge: View {
    let st: ServiceStatus
    var n = 10
    var height: CGFloat = 5
    var inRow = false
    var labels = false
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks

    var body: some View {
        let over = st.status == .OVERDUE
        let on: Color = inRow ? (st.status == .OK ? c.inkA(0.30) : c.inkA(0.42)) : (st.status == .OVERDUE ? c.red : st.status == .SOON ? c.amber : c.inkA(0.30))
        let off: Color? = over && !inRow ? c.red.opacity(0.22) : nil
        if looks.progress != "gauge" {
            ProgressAlt(st: st, style: looks.progress, showEnds: !inRow)
        } else if !labels {
            ServiceGauge(fresh: freshSegs(st, n), total: n, height: height, onColor: on, offColor: off)
        } else {
            let ef = T.eyebrow.with(size: 11, weight: 700, lineHeight: 11, tracking: 0)
            HStack(spacing: 8) {
                Txt("E", ef, over ? c.red : c.ink3)
                ServiceGauge(fresh: freshSegs(st, n), total: n, height: height, onColor: on, offColor: off)
                Txt("F", ef, c.ink3)
            }
        }
    }
}

/// The verdict card: tinted by how the bike is doing, with the segmented bar of every job.
struct Hero: View {
    let v: Verdict
    let line: String
    var reserve = false
    var onClick: (() -> Void)? = nil
    @Environment(\.w) private var c

    var body: some View {
        let colors = reserve && v.over == 0 ? c.heroSoon : v.tone == .OVERDUE ? c.heroBad : v.tone == .SOON ? c.heroSoon : c.heroOk
        let inner = VStack(alignment: .leading, spacing: 0) {
            Txt("Verdict", T.eyebrow, c.ink3)
            Gap(10)
            Txt(v.word, T.verdict, c.ink)
            Gap(8)
            Txt(line, T.lead, c.ink2)
            Gap(18)
            if v.over + v.soon > 0 {
                Segs(tones: v.bar.map { $0 == .OVERDUE ? Tone.bad : $0 == .SOON ? Tone.soon : Tone.ok }, height: 7, gap: 4)
                Gap(10)
                Txt("\(v.ok) on track · \(v.soon) due soon · \(v.over) overdue", T.eyebrow.with(size: 14), c.ink3)
            } else {
                Txt("All \(v.ok) jobs on track", T.eyebrow.with(size: 14), c.ink3)
            }
        }
        .padding(.horizontal, 22).padding(.top, 22).padding(.bottom, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .card(24, color: .clear)
        if let onClick { inner.pressable(label: "Verdict: \(v.word)", action: onClick) } else { inner }
    }
}

/// A reminder row in the Logbook (.row.has-ic): icon, name, value, cadence and, when close, the gauge.
struct ServiceRowItem: View {
    let r: ServiceRow
    let f: Fmt
    let onClick: () -> Void
    @Environment(\.w) private var c

    var body: some View {
        let st = r.st
        let v = rowValue(st, f)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                IconTile(r.item.icon, size: Tile.size, radius: Tile.radius, iconSize: Tile.icon, bg: c.inkA(0.07), tint: c.ink)  // as tall as the two lines beside it (Krishna, 2026-12-12)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .center, spacing: 12) {
                        Txt(r.item.name, T.body.with(weight: 500, lineHeight: 21.6, tracking: -0.01), c.ink, maxLines: 2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        BigValue(value: v.v, unit: v.u.replacingOccurrences(of: " overdue", with: ""), size: 26)
                    }
                    HStack(spacing: 6) {
                        if st.status == .OVERDUE { Opill() }
                        Txt(everyText(r.item, f), T.row.with(lineHeight: 20.3), c.ink3, maxLines: 1)
                    }
                }
            }
            if st.status != .OK {
                Gap(12)
                JobGauge(st: st, inRow: true)
            }
        }
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 18)
        .contentShape(Rectangle())
        .pressable(label: r.item.name, action: onClick)
    }
}

/// The other progress styles (web progressBar): "road", "tread" (16 slanted blocks that wear flat) and "dipstick".
struct ProgressAlt: View {
    let st: ServiceStatus
    let style: String
    var showEnds = true
    var labelSize: CGFloat = 10.5
    @Environment(\.w) private var c

    var body: some View {
        let over = st.status == .OVERDUE
        let col = st.status == .OVERDUE ? c.red : st.status == .SOON ? c.amber : c.inkA(0.72)
        let left = over ? 0.0 : max(0.03, 1 - st.frac)
        let pct = Int((left * 100).rounded())
        let lab = T.eyebrow.with(size: labelSize, weight: 600, lineHeight: labelSize, tracking: 0.01)
        let labCol = over ? c.red : c.ink3
        VStack(alignment: .leading, spacing: 0) {
            switch style {
            case "road":
                let at = over ? 1.0 : min(max(st.frac * 100, 4), 96) / 100
                Canvas { ctx, size in
                    let h: CGFloat = 8, top = (size.height - h) / 2
                    ctx.fill(Path(roundedRect: CGRect(x: 0, y: top, width: size.width, height: h), cornerRadius: h / 2), with: .color(col))
                    var x: CGFloat = 4; let end = size.width - 4, dash: CGFloat = 5, lh: CGFloat = 1.5
                    while x < end { ctx.fill(Path(CGRect(x: x, y: (size.height - lh) / 2, width: min(dash, end - x), height: lh)), with: .color(c.card)); x += dash * 2 }
                    let w = size.width * at
                    ctx.fill(Path(roundedRect: CGRect(x: 0, y: top, width: w, height: h), cornerSize: CGSize(width: h / 2, height: h / 2)), with: .color(c.segOff))
                }
                .frame(height: 10)
                if showEnds {
                    Gap(9)
                    HStack { Txt("Last service", lab, labCol); Spacer(); Txt(over ? "Overdue" : "Next", lab, labCol) }
                }
            case "tread":
                let n = 16
                let fr = over ? 0 : max(1, Int((left * Double(n)).rounded()))
                let offCol = over ? c.red.opacity(0.28) : c.segOff
                Canvas { ctx, size in
                    let gap: CGFloat = 3, w = (size.width - gap * CGFloat(n - 1)) / CGFloat(n)
                    let skew = tan(28 * CGFloat.pi / 180)
                    for i in 0..<n {
                        let h = i < fr ? size.height : 2
                        let x = CGFloat(i) * (w + gap), y = size.height - h, dx = skew * h / 2
                        var p = Path()
                        p.move(to: CGPoint(x: x + dx, y: y)); p.addLine(to: CGPoint(x: x + w + dx, y: y))
                        p.addLine(to: CGPoint(x: x + w - dx, y: size.height)); p.addLine(to: CGPoint(x: x - dx, y: size.height)); p.closeSubpath()
                        ctx.fill(p, with: .color(i < fr ? col : offCol))
                    }
                }
                .frame(height: 7).padding(.horizontal, 3)
                Gap(6)
                Txt(over ? "Worn out. Time to service" : "\(pct)% tread left", lab, labCol)
            default:
                let lvl = over ? 0.04 : 0.08 + left * 0.78
                Canvas { ctx, size in
                    let W0 = size.width, H = size.height, th: CGFloat = 4, ty = (H - th) / 2
                    let trackEnd = W0 - 18, tip = W0 * 0.03
                    var track = Path()
                    track.move(to: CGPoint(x: 0, y: H / 2)); track.addLine(to: CGPoint(x: tip, y: ty)); track.addLine(to: CGPoint(x: trackEnd, y: ty))
                    track.addLine(to: CGPoint(x: trackEnd, y: ty + th)); track.addLine(to: CGPoint(x: tip, y: ty + th)); track.closeSubpath()
                    ctx.fill(track, with: .color(c.segOff))
                    let hx = W0 * 0.06, hw = W0 * 0.74, hy: CGFloat = 3, hh: CGFloat = 8
                    ctx.drawLayer { l in
                        l.clip(to: Path(CGRect(x: hx, y: hy, width: hw, height: hh)))
                        var x = hx - hh
                        while x < hx + hw + hh {
                            var p = Path(); p.move(to: CGPoint(x: x, y: hy + hh)); p.addLine(to: CGPoint(x: x + hh, y: hy))
                            l.stroke(p, with: .color(c.inkA(0.18)), lineWidth: 1.5); x += 5
                        }
                    }
                    let ow = max(W0 * lvl, 8)
                    var oil = Path()
                    oil.move(to: CGPoint(x: 0, y: H / 2)); oil.addLine(to: CGPoint(x: 4, y: ty)); oil.addLine(to: CGPoint(x: ow - 3, y: ty))
                    oil.addLine(to: CGPoint(x: ow, y: H / 2)); oil.addLine(to: CGPoint(x: ow - 3, y: ty + th)); oil.addLine(to: CGPoint(x: 4, y: ty + th)); oil.closeSubpath()
                    ctx.fill(oil, with: .color(col))
                    for at in [0.06, 0.80] {
                        let mx = W0 * at
                        ctx.fill(Path(roundedRect: CGRect(x: mx - 1.5, y: 1 - 1.5, width: 2 + 3, height: 12 + 3), cornerRadius: 2.5), with: .color(c.card))
                        ctx.fill(Path(roundedRect: CGRect(x: mx, y: 1, width: 2, height: 12), cornerRadius: 1), with: .color(c.ink3))
                    }
                    let d: CGFloat = 14, cx = W0 - d / 2, cy = H / 2
                    ctx.fill(Path(roundedRect: CGRect(x: W0 - d - 5, y: cy - 2, width: 7, height: 4), cornerRadius: 2), with: .color(c.ink3))
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - d / 2, y: cy - d / 2, width: d, height: d)), with: .color(c.card))
                    let r = d / 2 - 1.25
                    ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(c.ink3), lineWidth: 2.5)
                }
                .frame(height: 14)
                if showEnds {
                    Gap(6)
                    GeometryReader { g in
                        Txt("MIN", lab, labCol).position(x: g.size.width * 0.06 + 12, y: 6)
                        Txt("MAX", lab, labCol).position(x: g.size.width * 0.80, y: 6)
                    }
                    .frame(height: 12)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore).accessibilityLabel(over ? "Overdue" : "\(pct)% left")
    }
}
