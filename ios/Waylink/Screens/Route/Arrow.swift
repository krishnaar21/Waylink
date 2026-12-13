import SwiftUI
import WaylinkCore

/// Arrow shapes in a 100 × 124 box. Left turns are the right ones mirrored (Android route/Arrow.kt).
private struct Glyph { var b = "", h = "", f: String? = nil, c = false, kind: String? = nil }

private let G: [String: Glyph] = [
    "straight": Glyph(b: "M50 112V18", h: "M27 41L50 18L73 41"),
    "right": Glyph(b: "M34 112V66Q34 44 56 44H84", h: "M66 26L84 44L66 62"),
    "slight-right": Glyph(b: "M40 112V74L73 41", h: "M51 37H77V63"),
    "sharp-right": Glyph(b: "M34 112V40L72 78", h: "M50 82H76V56"),
    "uturn-left": Glyph(b: "M72 112V50Q72 22 49 22Q26 22 26 50V84", h: "M10 68L26 84L42 68"),
    "keep-right": Glyph(b: "M36 112V82L64 54V22", h: "M46 40L64 22L82 40", f: "M36 112V12"),
    "fork-right": Glyph(b: "M50 112V66L72 22", h: "M53 30L73 19L79 41", f: "M50 112V66L28 22"),
    "ramp-right": Glyph(b: "M38 112V80Q38 62 54 52L78 36", h: "M58 31L81 34L74 56", f: "M38 112V12"),
    "merge": Glyph(b: "M78 112Q78 74 50 56V18", h: "M27 41L50 18L73 41", f: "M22 112Q22 74 50 56"),
    "roundabout-right": Glyph(b: "M50 112V80A20 20 0 1 1 72 58H90", h: "M75 42L91 58L75 74", c: true),
    "destination": Glyph(kind: "flag"),
    "ferry": Glyph(kind: "ferry"),
    "train": Glyph(kind: "train"),
    "wrong-way": Glyph(kind: "wrong"),
]

/// The turn arrow in the accent colour (the finish flag in green); big roundabouts show the exit number inside the ring.
/// [sw] is the stroke in box units: 9 keeps it crisp at a glance.
struct TurnArrow: View {
    let glyph: String
    var exit = 0
    var faint: Double = 0.32
    var sw: CGFloat = 9
    @Environment(\.w) private var c

    private var resolved: (String, Bool) {
        if glyph == "left" { return ("right", true) }
        if glyph == "uturn-right" { return ("uturn-left", true) }
        if glyph != "uturn-left" && glyph.hasSuffix("-left") { return (String(glyph.dropLast(5)) + "-right", true) }
        return (glyph, false)
    }

    var body: some View {
        let (g, mirror) = resolved
        let d = G[g] ?? G["straight"]!
        let col = g == "destination" ? c.sage : c.accent
        let ink = c.ink
        Canvas { ctx, size in
            let k = min(size.width / 100, size.height / 124)
            ctx.translateBy(x: (size.width - 100 * k) / 2, y: (size.height - 124 * k) / 2)
            ctx.scaleBy(x: k, y: k)
            var flip = ctx
            if mirror { flip.translateBy(x: 100, y: 0); flip.scaleBy(x: -1, y: 1) }
            draw(&flip, d, col)
            // The exit number sits in the middle of the ring, sized with the arrow; too small to read in a list tile,
            // where the words already say "Exit 3".
            if d.c && exit > 0 && size.width >= 56 {
                ctx.draw(Text("\(exit)").font(.system(size: 24, weight: .bold, design: .rounded)).foregroundColor(ink), at: CGPoint(x: 50, y: 58))
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ ctx: inout GraphicsContext, _ d: Glyph, _ col: Color) {
        func st(_ w: CGFloat? = nil) -> StrokeStyle { StrokeStyle(lineWidth: w ?? sw, lineCap: .round, lineJoin: .round) }
        let r = sw / 12
        let wave = "M8 110q10-8 21 0t21 0t21 0t21 0"
        let fc = col.opacity(faint)
        switch d.kind {
        case "flag":
            ctx.stroke(SVGPath.parse("M30 112V14"), with: .color(col), style: st())
            ctx.fill(SVGPath.parse("M30 16H82L70 34L82 52H30Z"), with: .color(col))
        case "ferry":
            ctx.fill(SVGPath.parse("M14 72H86L74 94H26Z"), with: .color(col))
            ctx.stroke(SVGPath.parse("M36 72V54H64V72M50 54V34"), with: .color(col), style: st(9 * r))
            ctx.stroke(SVGPath.parse(wave), with: .color(fc), style: st(6 * r))
        case "train":
            ctx.stroke(Path(roundedRect: CGRect(x: 24, y: 18, width: 52, height: 66), cornerRadius: 12), with: .color(col), style: st(9 * r))
            ctx.stroke(SVGPath.parse("M34 38H66M34 66h4M62 66h4"), with: .color(col), style: st(8 * r))
            ctx.stroke(SVGPath.parse(wave), with: .color(fc), style: st(6 * r))
        case "wrong":
            ctx.stroke(Path(ellipseIn: CGRect(x: 14, y: 26, width: 72, height: 72)), with: .color(col), style: st(10 * r))
            ctx.stroke(SVGPath.parse("M30 62H70"), with: .color(col), style: st())
        default:
            if let f = d.f { ctx.stroke(SVGPath.parse(f), with: .color(fc), style: st()) }
            if d.c { ctx.stroke(Path(ellipseIn: CGRect(x: 28, y: 36, width: 44, height: 44)), with: .color(fc), style: StrokeStyle(lineWidth: 6 * r)) }
            ctx.stroke(SVGPath.parse(d.b), with: .color(col), style: st())
            ctx.stroke(SVGPath.parse(d.h), with: .color(col), style: st())
        }
    }
}

/// A turn's words cut short for a glance: the lead in grey ("Exit 3 onto"), the road or place in full ink.
/// VoiceOver still reads Apple's whole sentence.
struct TurnSay: View {
    let say: String
    let maneuver: String
    var exit = 0
    let style: TStyle
    var maxLines = 2
    @Environment(\.w) private var c

    var body: some View {
        let p = ShortTurn.parts(say, maneuver: maneuver, exit: exit)
        // The grey lead on its own line, the road under it a step bigger and bolder (Krishna, 12-13).
        return VStack(alignment: .leading, spacing: 1) {
            if p.name.isEmpty {
                Txt(p.lead, style, c.ink, maxLines: maxLines)
            } else {
                Txt(p.lead, style, c.ink3, maxLines: 1)
                Txt(p.name, style.with(size: style.size + 2, weight: 600, lineHeight: style.lineHeight.map { $0 + 2 }), c.ink, maxLines: maxLines)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(say.isEmpty ? p.plain : say)
    }
}
