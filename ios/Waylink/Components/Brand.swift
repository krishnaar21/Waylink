import SwiftUI

/// A CSS cubic-bezier easing, evaluated like the browser (solve x for t, return y).
struct CubicBezier {
    let x1, y1, x2, y2: Double
    init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) { self.x1 = x1; self.y1 = y1; self.x2 = x2; self.y2 = y2 }
    private func bx(_ t: Double) -> Double { let u = 1 - t; return 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t }
    private func by(_ t: Double) -> Double { let u = 1 - t; return 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t }
    func callAsFunction(_ x: Double) -> Double {
        if x <= 0 { return 0 }
        if x >= 1 { return 1 }
        var lo = 0.0, hi = 1.0, t = x
        for _ in 0..<30 { t = (lo + hi) / 2; if bx(t) < x { lo = t } else { hi = t } }
        return by(t)
    }
}

/// Per-letter right margins in em (.wl-loop .rest i.ty0..ty4): a|y, y|l, l|i, i|n, n|k.
private let KERN: [CGFloat] = [-0.012, 0.004, 0.028, 0.024, 0.012, 0]

/// The W as one road (web LOOP_PATH), in a 100-tall box.
private let LOOP: Path = {
    var p = Path()
    p.move(to: CGPoint(x: 2.5, y: 44))
    p.addCurve(to: CGPoint(x: 25, y: 80), control1: CGPoint(x: 3, y: 64), control2: CGPoint(x: 12, y: 80))
    p.addCurve(to: CGPoint(x: 46, y: 50), control1: CGPoint(x: 37, y: 80), control2: CGPoint(x: 42, y: 64))
    p.addCurve(to: CGPoint(x: 54, y: 22), control1: CGPoint(x: 48.8, y: 40.5), control2: CGPoint(x: 54.5, y: 31))
    p.addCurve(to: CGPoint(x: 38.6, y: 22), control1: CGPoint(x: 53.6, y: 13.5), control2: CGPoint(x: 39, y: 12.5))
    p.addCurve(to: CGPoint(x: 46.8, y: 50), control1: CGPoint(x: 38.2, y: 31), control2: CGPoint(x: 43.4, y: 40.5))
    p.addCurve(to: CGPoint(x: 71, y: 80), control1: CGPoint(x: 51, y: 64), control2: CGPoint(x: 58, y: 80))
    p.addCurve(to: CGPoint(x: 91.5, y: 26), control1: CGPoint(x: 84, y: 80), control2: CGPoint(x: 90, y: 56))
    p.addLine(to: CGPoint(x: 91.5, y: 14))
    return p
}()

/// #wl-taper: the mask that cuts the W's first stroke into a tapered tip.
private let TAPER: Path = {
    let pts: [CGFloat] = [-20, -20, 6, -20, 6, 44, 3.8, 48.5, 2.1, 52.5, 0.9, 56, 0.2, 59, -0.1, 61.5, -20, 61.5]
    var p = Path()
    p.move(to: CGPoint(x: pts[0], y: pts[1]))
    for j in stride(from: 2, to: pts.count, by: 2) { p.addLine(to: CGPoint(x: pts[j], y: pts[j + 1])) }
    p.closeSubpath()
    return p
}()

/// The web's "loop" wordmark (.wl-loop): an accent W drawn as one road, then "aylink" typed in.
/// With [animate] it plays the splash version: the W draws in 0.8 s, then each letter rises in (tyRise).
struct LoopWordmark: View {
    var fontSize: CGFloat = 38
    var animate = false
    var key: Int = 0
    @State private var start = Date()
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks

    var body: some View {
        Group {
            if animate && !Motion.still {
                TimelineView(.animation) { tl in frame(tl.date.timeIntervalSince(start)) }
            } else { frame(10) }
        }
        .onChange(of: key) { _, _ in start = Date() }
        .onAppear { start = Date() }
        .accessibilityElement(children: .ignore).accessibilityLabel("Waylink")
    }

    private func frame(_ t: Double) -> some View {
        let draw = CubicBezier(0.6, 0, 0.3, 1)(min(max((t - 0.1) / 0.8, 0), 1))
        let overshoot = CubicBezier(0.2, 1.3, 0.4, 1)
        let font = Font(Fonts.uiFont(TStyle(face: .body, size: fontSize, weight: 700), looks: looks))
        return HStack(alignment: .lastTextBaseline, spacing: 0) {
            Canvas { ctx, size in
                guard draw > 0 else { return }
                let s = size.height / 100
                ctx.scaleBy(x: s, y: s)
                ctx.clip(to: TAPER, options: .inverse)
                ctx.stroke(draw >= 1 ? LOOP : LOOP.trimmedPath(from: 0, to: draw), with: .color(c.accent), style: StrokeStyle(lineWidth: 12, lineCap: .butt, lineJoin: .miter))
            }
            .frame(width: fontSize * 0.98, height: fontSize)
            .offset(y: fontSize * 0.2)
            .alignmentGuide(.lastTextBaseline) { d in d[.bottom] }
            Spacer().frame(width: fontSize * 0.035)
            ForEach(Array("aylink".enumerated()), id: \.offset) { i, ch in
                let p = min(max((t - 0.62 - Double(i) * 0.1) / 0.55, 0), 1)
                let e = overshoot(p)
                Text(String(ch)).font(font).foregroundStyle(c.ink)
                    .padding(.trailing, fontSize * KERN[i])
                    .opacity(min(1, p / 0.45))
                    .scaleEffect(x: 0.85 + 0.15 * e, y: 0.6 + 0.4 * e, anchor: UnitPoint(x: 0.5, y: 0.85))
                    .offset(y: (1 - e) * 0.45 * fontSize)
            }
        }
    }
}

/// The splash (#splash): the page colour with the wordmark drawing in. Tap to close.
struct Splash: View {
    let replay: Int
    let onClose: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        ZStack {
            c.bg.ignoresSafeArea()
            Grain()
            LoopWordmark(fontSize: 38, animate: true, key: replay)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onClose)
        .accessibilityAddTraits(.isButton).accessibilityHint("Close")
    }
}

private let TURN_SIGNS: [(String, Color)] = [("turnRight", Color(argb: 0xFFF28A1E)), ("turnLeft", Color(argb: 0xFF3E8EF7)), ("straight", Color(argb: 0xFF2BB673)),
                                             ("turnU", Color(argb: 0xFF7C5CFF)), ("bearRight", Color(argb: 0xFFE5484D)), ("pinSimple", Color(argb: 0xFF0EA5A5))]

/// The loading screen (.wl-loader): turn signs take turns in a raised disc, with "Loading…" below.
struct LoadingScreen: View {
    let text: String
    @State private var start = Date()
    @Environment(\.w) private var c

    var body: some View {
        ZStack {
            c.bg.opacity(0.92).ignoresSafeArea()
            if Motion.still { content(0) } else { TimelineView(.animation) { tl in content(tl.date.timeIntervalSince(start)) } }
        }
        .contentShape(Rectangle()).onTapGesture {}
    }

    private func content(_ t: Double) -> some View {
        let ease = CubicBezier(0.4, 0, 0.2, 1)
        let ts = T.body.with(size: 15, weight: 500, lineHeight: 22.5, tracking: -0.005)
        return VStack(spacing: 16) {
            ZStack {
                Circle().fill(c.raised)
                Circle().strokeBorder(c.line, lineWidth: 1)
                ForEach(Array(TURN_SIGNS.enumerated()), id: \.offset) { i, sign in
                    // ldSwap: 3 s loop, each sign 0.5 s after the last; in from below, hold, out upwards.
                    let ph = Motion.still ? (i == 0 ? 0.1 : 0.5) : ((t - Double(i) * 0.5) / 3).truncatingRemainder(dividingBy: 1)
                    let (a, y, k): (Double, Double, Double) = {
                        if ph < 0 { return (0, -10, 0.85) }
                        if ph < 0.06 { let f = ease(ph / 0.06); return (f, 10 * (1 - f), 0.85 + 0.15 * f) }
                        if ph < 0.15 { return (1, 0, 1) }
                        if ph < 0.21 { let f = ease((ph - 0.15) / 0.06); return (1 - f, -10 * f, 1 - 0.15 * f) }
                        return (0, -10, 0.85)
                    }()
                    Ic(sign.0, size: 30, tint: c.ink).opacity(a).scaleEffect(k).offset(y: y)
                }
            }
            .frame(width: 64, height: 64)
            HStack(spacing: 0) {
                Txt(text, ts, c.ink2)
                ForEach(0..<3, id: \.self) { i in
                    let ph = ((t - Double(i) * 0.2) / 1.2).truncatingRemainder(dividingBy: 1)
                    let o = Motion.still || ph < 0 ? 1 : (ph < 0.4 ? 0.2 + 0.8 * ph / 0.4 : 1 - 0.8 * (ph - 0.4) / 0.6)
                    Txt(".", ts, c.ink2).opacity(o)
                }
            }
        }
    }
}

/// The "turns" wordmark (.wl-turns) from the About footer: "way", a slot where the turn signs take turns in their own colours, and "link".
struct TurnsWordmark: View {
    var fontSize: CGFloat = 24
    @State private var start = Date()
    @Environment(\.w) private var c

    var body: some View {
        Group {
            if Motion.still { frame(0) } else { TimelineView(.animation) { tl in frame(tl.date.timeIntervalSince(start)) } }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel("waylink")
    }

    private func frame(_ t: Double) -> some View {
        let style = TStyle(face: .body, size: fontSize, weight: 700, lineHeight: fontSize, tracking: -0.035)
        let pop = CubicBezier(0.3, 1.5, 0.5, 1)
        return HStack(spacing: 0) {
            Txt("way", style, c.ink)
            ZStack {
                ForEach(Array(TURN_SIGNS.enumerated()), id: \.offset) { i, sign in
                    let ph = Motion.still ? (i == 0 ? 0.1 : 0.5) : ((t - Double(i) * 0.8) / 4.8).truncatingRemainder(dividingBy: 1)
                    let (a, k): (Double, Double) = {
                        if ph < 0 { return (0, 0.4) }
                        if ph < 0.025 { let f = pop(ph / 0.025); return (min(max(f, 0), 1), 0.4 + 0.6 * f) }
                        if ph < 0.16 { return (1, 1) }
                        if ph < 0.185 { let f = (ph - 0.16) / 0.025; return (1 - f, 1 - 0.6 * f) }
                        return (0, 0.4)
                    }()
                    Ic(sign.0, size: fontSize * 0.64, tint: sign.1).opacity(a).scaleEffect(k)
                }
            }
            .frame(width: fontSize * 0.64, height: fontSize * 0.64)
            .offset(y: fontSize * 0.03)
            Spacer().frame(width: fontSize * 0.14)
            Txt("link", style, c.ink)
        }
    }
}

/// .preview-bar: shown while a developer preview state is on, with a way out.
struct PreviewBar: View {
    let kind: String
    let onExit: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: 10) {
            Ic("flask", size: 17, tint: c.amber)
            Txt("Previewing \(kind == "empty" ? "the empty state" : kind == "demo" ? "demo data" : "edge cases"). Nothing is saved.", T.row, c.ink).frame(maxWidth: .infinity, alignment: .leading)
            Chip("Exit", action: onExit)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(c.tintAmber, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
