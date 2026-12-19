import SwiftUI

/// Arrow shapes in a 100 × 124 box, shared by the app and the lock screen's live turn. Left turns are the right ones
/// mirrored (Android route/Arrow.kt).
struct TurnGlyph { var b = "", h = "", f: String? = nil, c = false, kind: String? = nil }

enum TurnGlyphs {
    static let all: [String: TurnGlyph] = [
        "straight": TurnGlyph(b: "M50 112V18", h: "M27 41L50 18L73 41"),
        "right": TurnGlyph(b: "M34 112V66Q34 44 56 44H84", h: "M66 26L84 44L66 62"),
        "slight-right": TurnGlyph(b: "M40 112V74L73 41", h: "M51 37H77V63"),
        "sharp-right": TurnGlyph(b: "M34 112V40L72 78", h: "M50 82H76V56"),
        "uturn-left": TurnGlyph(b: "M72 112V50Q72 22 49 22Q26 22 26 50V84", h: "M10 68L26 84L42 68"),
        "keep-right": TurnGlyph(b: "M36 112V82L64 54V22", h: "M46 40L64 22L82 40", f: "M36 112V12"),
        "fork-right": TurnGlyph(b: "M50 112V66L72 22", h: "M53 30L73 19L79 41", f: "M50 112V66L28 22"),
        "ramp-right": TurnGlyph(b: "M38 112V80Q38 62 54 52L78 36", h: "M58 31L81 34L74 56", f: "M38 112V12"),
        "merge": TurnGlyph(b: "M78 112Q78 74 50 56V18", h: "M27 41L50 18L73 41", f: "M22 112Q22 74 50 56"),
        "roundabout-right": TurnGlyph(b: "M50 112V80A20 20 0 1 1 72 58H90", h: "M75 42L91 58L75 74", c: true),
        "destination": TurnGlyph(kind: "flag"),
        "ferry": TurnGlyph(kind: "ferry"),
        "train": TurnGlyph(kind: "train"),
        "wrong-way": TurnGlyph(kind: "wrong"),
    ]

    static func of(_ name: String) -> TurnGlyph { all[name] ?? all["straight"]! }

    /// The shape to draw and whether to mirror it: left turns are right turns flipped.
    static func resolve(_ glyph: String) -> (String, Bool) {
        if glyph == "left" { return ("right", true) }
        if glyph == "uturn-right" { return ("uturn-left", true) }
        if glyph != "uturn-left" && glyph.hasSuffix("-left") { return (String(glyph.dropLast(5)) + "-right", true) }
        return (glyph, false)
    }

    static func draw(_ ctx: inout GraphicsContext, _ d: TurnGlyph, _ col: Color, faint: Double, sw: CGFloat) {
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

/// A turn arrow in one colour, for places without the app's theme (the lock screen and Dynamic Island).
struct PlainTurnArrow: View {
    let glyph: String
    var exit = 0
    var color: Color = .white
    var sw: CGFloat = 10

    var body: some View {
        let (g, mirror) = TurnGlyphs.resolve(glyph)
        let d = TurnGlyphs.of(g)
        Canvas { ctx, size in
            let k = min(size.width / 100, size.height / 124)
            ctx.translateBy(x: (size.width - 100 * k) / 2, y: (size.height - 124 * k) / 2)
            ctx.scaleBy(x: k, y: k)
            var flip = ctx
            if mirror { flip.translateBy(x: 100, y: 0); flip.scaleBy(x: -1, y: 1) }
            TurnGlyphs.draw(&flip, d, color, faint: 0.35, sw: sw)
            if d.c && exit > 0 && size.width >= 40 {
                ctx.draw(Text("\(exit)").font(.system(size: 26, weight: .bold, design: .rounded)).foregroundColor(color), at: CGPoint(x: 50, y: 58))
            }
        }
        .accessibilityHidden(true)
    }
}
