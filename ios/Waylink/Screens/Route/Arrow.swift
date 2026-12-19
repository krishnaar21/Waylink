import SwiftUI
import WaylinkCore

/// The turn arrow in the accent colour (the finish flag in green); big roundabouts show the exit number inside the ring.
/// [sw] is the stroke in box units: 9 keeps it crisp at a glance.
struct TurnArrow: View {
    let glyph: String
    var exit = 0
    var faint: Double = 0.32
    var sw: CGFloat = 9
    @Environment(\.w) private var c

    var body: some View {
        let (g, mirror) = TurnGlyphs.resolve(glyph)
        let d = TurnGlyphs.of(g)
        let col = g == "destination" ? c.sage : c.accent
        let ink = c.ink
        Canvas { ctx, size in
            let k = min(size.width / 100, size.height / 124)
            ctx.translateBy(x: (size.width - 100 * k) / 2, y: (size.height - 124 * k) / 2)
            ctx.scaleBy(x: k, y: k)
            var flip = ctx
            if mirror { flip.translateBy(x: 100, y: 0); flip.scaleBy(x: -1, y: 1) }
            TurnGlyphs.draw(&flip, d, col, faint: faint, sw: sw)
            // The exit number sits in the middle of the ring, sized with the arrow; too small to read in a list tile,
            // where the words already say "Exit 3".
            if d.c && exit > 0 && size.width >= 56 {
                ctx.draw(Text("\(exit)").font(.system(size: 24, weight: .bold, design: .rounded)).foregroundColor(ink), at: CGPoint(x: 50, y: 58))
            }
        }
        .accessibilityHidden(true)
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
