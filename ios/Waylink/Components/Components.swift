import SwiftUI

/* Building blocks that mirror the Android app's Components.kt (and the web's .card, .btn, .circle, .eyebrow, .big + .unit, .segs). */

/// An icon from the web app's set, by its web name ("wrench", "chev", "bt"…).
struct Ic: View {
    let name: String
    var size: CGFloat = 20
    var tint: Color? = nil
    var look: String? = nil
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks

    init(_ name: String, size: CGFloat = 20, tint: Color? = nil, look: String? = nil) {
        self.name = name; self.size = size; self.tint = tint; self.look = look
    }

    var body: some View {
        let l = look ?? looks.icons
        let asset = (l == "duo" ? IconMap.duo[name] : l == "fill" ? IconMap.fill[name] : nil) ?? IconMap.byName[name]
        if let asset {
            // Every icon, the maps-app marks included, is a one-colour line drawing tinted to the theme.
            Image(asset).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
                .foregroundStyle(tint ?? c.ink2).accessibilityHidden(true)
        }
    }
}

/// Plain text with the app's defaults.
struct Txt: View {
    let text: String
    let style: TStyle
    var color: Color? = nil
    var maxLines: Int? = nil
    @Environment(\.w) private var c

    init(_ text: String, _ style: TStyle, _ color: Color? = nil, maxLines: Int? = nil) {
        self.text = text; self.style = style; self.color = color; self.maxLines = maxLines
    }

    var body: some View {
        Text(verbatim: text).tstyle(style).foregroundStyle(color ?? c.ink).lineLimit(maxLines).truncationMode(.tail)
    }
}

/// A big reading with its small unit: "41,520 km".
struct BigValue: View {
    let value: String
    let unit: String?
    let size: CGFloat
    var color: Color? = nil
    var unitSize: CGFloat = 13
    var unitColor: Color? = nil
    @Environment(\.w) private var c
    @Environment(\.looks) private var looks

    var body: some View {
        let bigF = Fonts.uiFont(T.big(size), looks: looks)
        let unitF = Fonts.uiFont(T.unit.with(size: unitSize), looks: looks)
        var t = Text(verbatim: value).font(Font(bigF)).tracking(Fonts.tracking(T.big(size), looks: looks)).foregroundColor(color ?? c.ink)
        if let unit, !unit.isEmpty {
            t = t + Text(verbatim: " " + unit).font(Font(unitF)).foregroundColor(unitColor ?? c.ink3)
        }
        return t.lineLimit(1)
    }
}

extension View {
    /// The web app's Paper card: card colour, hairline ring, faint glow (light themes only).
    func card(_ radius: CGFloat = 20, color: Color? = nil, empty: Bool = false) -> some View { modifier(CardMod(radius: radius, color: color, empty: empty)) }

    /// Press feedback used everywhere instead of highlights: a slight shrink, like the web app's :active scale.
    func pressable(label: String? = nil, scale: CGFloat = 0.975, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { self.contentShape(Rectangle()) }
            .buttonStyle(PressStyle(scale: scale))
            .disabled(!enabled)
            .modifier(LabelIf(label: label))
    }

    /// .li:active: list rows don't shrink, they tint (background: ink 3 %).
    func rowPress(label: String? = nil, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) { self.contentShape(Rectangle()) }
            .buttonStyle(RowPressStyle())
            .disabled(!enabled)
            .modifier(LabelIf(label: label))
    }

    @ViewBuilder func `if`<V: View>(_ cond: Bool, _ f: (Self) -> V) -> some View { if cond { f(self) } else { self } }
}

private struct LabelIf: ViewModifier {
    let label: String?
    func body(content: Content) -> some View {
        if let label { content.accessibilityLabel(Text(label)) } else { content }
    }
}

/// App-wide corner scale: cards, tiles, buttons and sheets use 80 % of their old radius.
let CORNER: CGFloat = 0.8

struct CardMod: ViewModifier {
    let radius: CGFloat
    let color: Color?
    /// Empty states (Krishna, 12-13): no fill or shadow, a dashed outline.
    var empty = false
    @Environment(\.w) private var c
    @Environment(\.cardBase) private var base
    func body(content: Content) -> some View {
        // Every card's corners are 20 % tighter than the number asked for (Krishna, 2026-12-12: too rounded).
        let shape = RoundedRectangle(cornerRadius: radius * CORNER, style: .continuous)
        if empty {
            content.overlay(shape.strokeBorder(c.inkA(0.18), style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])))
        } else {
        // Widgets look (Krishna, 2026-12-13): a raised card on the page or sheet, no outline, and a soft low shadow in
        // light themes only. A card given its own colour (a tinted hero) keeps that fill.
        content
            .background(color ?? (c.dark ? c.card : c.raised), in: shape)
            .clipShape(shape)
            // A wide, faint, smooth shadow (Krishna, 2026-12-13: smoothen it a lot).
            .shadow(color: c.dark ? .clear : Color(red: 60/255, green: 40/255, blue: 20/255).opacity(0.02), radius: 2, y: 1)
            .shadow(color: c.dark ? .clear : Color(red: 60/255, green: 40/255, blue: 20/255).opacity(0.055), radius: 18, y: 8)
        }
    }
}

/// An empty state on its own: a dashed outline, a grey title and lighter text, centred.
struct EmptyCard: View {
    var title: String? = nil
    let text: String
    @Environment(\.w) private var c
    var body: some View {
        VStack(spacing: 4) {
            if let title { Txt(title, T.rowTitle.with(size: 16), c.ink3) }
            Txt(text, T.row, c.ink3.opacity(0.8)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 22).padding(.vertical, 28)
        .card(20, empty: true)
    }
}

struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.975
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(Motion.spring(180), value: configuration.isPressed)
    }
}

/// The pressed row: a soft rounded tint with even gaps (Krishna, 12-19: it ran edge to edge, or hugged the text).
/// It always sits 8 inside the card's edges: rows that carry their own 16 padding pull it in by 8; flush rows in an r35
/// rows card (whose card holds the 16) push it out by 8. Slightly in from the top and bottom, clear of the dashed lines.
struct RowPressStyle: ButtonStyle {
    @Environment(\.w) private var c
    @Environment(\.wRows) private var wRows
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(configuration.isPressed ? c.inkA(0.05) : .clear)
                .padding(.horizontal, wRows ? -8 : 8).padding(.vertical, 3)
                .animation(.easeOut(duration: configuration.isPressed ? 0.05 : 0.2), value: configuration.isPressed)
        )
    }
}

enum BtnKind { case ink, line, accent, ghost, danger, soft }

/// .btn: 52 tall, 16 radius. Small (.btn.sm): 40 tall, 12 radius. Compact (.cc-act): 34 tall.
struct Btn: View {
    let text: String
    var kind: BtnKind = .ink
    var icon: String? = nil
    var small = false
    var compact = false
    var fill = false
    let action: () -> Void
    @Environment(\.w) private var c

    init(_ text: String, kind: BtnKind = .ink, icon: String? = nil, small: Bool = false, compact: Bool = false, fill: Bool = false, action: @escaping () -> Void) {
        self.text = text; self.kind = kind; self.icon = icon; self.small = small; self.compact = compact; self.fill = fill; self.action = action
    }

    var body: some View {
        let (bg, fg): (Color, Color) = {
            switch kind {
            case .ink: (c.ink, c.bg)
            case .accent: (c.accent, c.onAccent)
            case .line, .ghost: (c.raised, c.ink)
            case .danger: (c.tintRed, c.red)
            // r35 secondary: a soft ink tint, no outline (Pumps nearby, View copy, Save GPX).
            case .soft: (c.inkA(c.dark ? 0.10 : 0.06), c.ink)
            }
        }()
        let shape = RoundedRectangle(cornerRadius: small ? 10 : 13, style: .continuous)
        HStack(spacing: compact ? 6 : 9) {
            if let icon { Ic(icon, size: compact ? 16 : 18, tint: fg) }
            Txt(text, compact ? T.buttonSm.with(size: 14) : small ? T.buttonSm : T.button, fg, maxLines: 1)
        }
        .padding(.horizontal, small ? 14 : 20)
        .frame(maxWidth: fill ? .infinity : nil)
        .frame(height: compact ? 34 : small ? 40 : 52)
        .background(bg, in: shape)
        .overlay { if kind == .line { shape.strokeBorder(c.line, lineWidth: 1) } }
        .shadow(color: kind == .ghost ? Color(argb: 0x26281E0F) : .clear, radius: 4, y: 2)
        .pressable(label: text, action: action)
    }
}

/// .circle: 42 round, raised, soft shadow. Used for back, SOS and sheet close.
struct CircleBtn: View {
    let icon: String
    let label: String
    var tint: Color? = nil
    var size: CGFloat = 42
    var flat = false
    var iconSize: CGFloat? = nil
    let action: () -> Void
    @Environment(\.w) private var c

    init(_ icon: String, _ label: String, tint: Color? = nil, size: CGFloat = 42, flat: Bool = false, iconSize: CGFloat? = nil, action: @escaping () -> Void) {
        self.icon = icon; self.label = label; self.tint = tint; self.size = size; self.flat = flat; self.iconSize = iconSize; self.action = action
    }

    var body: some View {
        Ic(icon, size: iconSize ?? (flat ? 18 : 20), tint: tint ?? c.ink)
            .frame(width: size, height: size)
            .background(flat ? c.inkA(0.07) : c.raised, in: Circle())
            // No shadow on the round buttons (Krishna, 12-13).
            .pressable(label: label, scale: 0.92, action: action)
    }
}

/// Section header: "Readings" on the left, an optional link or tag on the right.
struct SectionHead<Right: View>: View {
    let title: String
    var help: (() -> Void)? = nil
    @ViewBuilder var right: () -> Right
    @Environment(\.w) private var c

    init(_ title: String, help: (() -> Void)? = nil, @ViewBuilder right: @escaping () -> Right) {
        self.title = title; self.help = help; self.right = right
    }

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                Txt(title, T.section, c.ink, maxLines: 1).accessibilityAddTraits(.isHeader)
                if let help {
                    Ic("info", size: 15, tint: c.ink4).frame(width: 26, height: 26).pressable(label: "About \(title)", action: help)
                }
                Spacer(minLength: 0)
            }
            right()
        }
        // Inset 16 so the title starts where the card's rounded corner ends; 10 more on top so sections breathe.
        .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 14)
    }
}

extension SectionHead where Right == EmptyView {
    init(_ title: String, help: (() -> Void)? = nil) { self.init(title, help: help) { EmptyView() } }
}

struct LinkText: View {
    let text: String
    var style: TStyle = T.link
    var color: Color? = nil
    let action: () -> Void
    @Environment(\.w) private var c
    init(_ text: String, style: TStyle = T.link, color: Color? = nil, action: @escaping () -> Void) {
        self.text = text; self.style = style; self.color = color; self.action = action
    }
    var body: some View { Txt(text, style, color ?? c.ink2).padding(.vertical, 4).pressable(label: text, action: action) }
}

/// A status tone shared by service jobs, fuel and alerts.
enum Tone { case ok, soon, bad, neutral }

/// .segs: a row of short bars. [tones] gives each bar's tone; nil means empty.
struct Segs: View {
    let tones: [Tone?]
    var height: CGFloat = 4
    var gap: CGFloat = 3
    @Environment(\.w) private var c
    var body: some View {
        HStack(spacing: gap) {
            ForEach(Array(tones.enumerated()), id: \.offset) { _, t in
                let shape = RoundedRectangle(cornerRadius: 2)
                switch t {
                case .bad: Stripes(color: c.red, period: 6).clipShape(shape)
                case .soon: shape.fill(c.amber)
                case .ok: shape.fill(c.inkA(0.3))
                case .neutral: shape.fill(c.inkA(0.24))
                case nil: shape.fill(c.segOff)
                }
            }
        }
        .frame(height: height)
    }
}

/// repeating-linear-gradient(135deg, red 0 3px, red/55% 3px 6px)
struct Stripes: View {
    let color: Color
    var period: CGFloat = 6
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color.opacity(0.55)))
            let step = period * 1.41421
            var x: CGFloat = -size.height
            while x < size.width + size.height {
                var p = Path()
                p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x + step / 2, y: 0))
                p.addLine(to: CGPoint(x: x + step / 2 + size.height, y: size.height)); p.addLine(to: CGPoint(x: x + size.height, y: size.height))
                p.closeSubpath()
                ctx.fill(p, with: .color(color))
                x += step
            }
        }
    }
}

/// The fuel gauge as six rising bars, like the cluster.
struct FuelBars: View {
    let bars: Int?
    let low: Bool
    var height: CGFloat = 22
    @Environment(\.w) private var c
    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<6, id: \.self) { i in
                let on = bars != nil && i < bars!
                RoundedRectangle(cornerRadius: 2).fill(on ? (low ? c.red : c.ink) : c.segOff)
                    .frame(width: 7, height: height * (0.45 + CGFloat(i) * 0.11))
            }
            Txt(bars.map { "\($0)/6" } ?? "—", T.rowSub, c.ink3).padding(.leading, 6).frame(height: height)
        }
        .frame(height: height)
    }
}

/// Parallelogram segments for service progress (the web .fgauge.sm).
struct ServiceGauge: View {
    let fresh: Int
    var total = 8
    var height: CGFloat = 4
    var onColor: Color? = nil
    var offColor: Color? = nil
    @Environment(\.w) private var c
    var body: some View {
        Canvas { ctx, size in
            let gap: CGFloat = 2
            let w = (size.width - gap * CGFloat(total - 1)) / CGFloat(total)
            for i in 0..<total {
                let x = CGFloat(i) * (w + gap)
                let l = i == 0 ? 0 : w * 0.22
                let r = i == total - 1 ? 0 : w * 0.22
                var p = Path()
                p.move(to: CGPoint(x: x + l, y: 0)); p.addLine(to: CGPoint(x: x + w, y: 0))
                p.addLine(to: CGPoint(x: x + w - r, y: size.height)); p.addLine(to: CGPoint(x: x, y: size.height)); p.closeSubpath()
                ctx.fill(p, with: .color(i < fresh ? (onColor ?? c.inkA(0.42)) : (offColor ?? c.segOff)))
            }
        }
        .frame(height: height)
    }
}

/// A small round status dot.
struct Dot: View {
    let color: Color
    var size: CGFloat = 7
    var body: some View { Circle().fill(color).frame(width: size, height: size) }
}

/// A rounded tinted square holding an icon (.row-ic, .tile-ic, .cc-ic).
struct IconTile<Extra: View>: View {
    let icon: String
    var size: CGFloat = 38
    var radius: CGFloat = 12
    var iconSize: CGFloat = 19
    var bg: Color? = nil
    var tint: Color? = nil
    @ViewBuilder var extra: () -> Extra
    @Environment(\.w) private var c

    init(_ icon: String, size: CGFloat = 38, radius: CGFloat = 12, iconSize: CGFloat = 19, bg: Color? = nil, tint: Color? = nil, @ViewBuilder extra: @escaping () -> Extra) {
        self.icon = icon; self.size = size; self.radius = radius; self.iconSize = iconSize; self.bg = bg; self.tint = tint; self.extra = extra
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Ic(icon, size: iconSize, tint: tint ?? c.ink2)
                .frame(width: size, height: size)
                .background(bg ?? c.inkA(0.06), in: RoundedRectangle(cornerRadius: radius * CORNER, style: .continuous))
            extra()
        }
        .frame(width: size, height: size)
    }
}

extension IconTile where Extra == EmptyView {
    init(_ icon: String, size: CGFloat = 38, radius: CGFloat = 12, iconSize: CGFloat = 19, bg: Color? = nil, tint: Color? = nil) {
        self.init(icon, size: size, radius: radius, iconSize: iconSize, bg: bg, tint: tint) { EmptyView() }
    }
}

extension View {
    /// A sideways swipe anywhere on this element without taking taps: 1 for a swipe to the left (next), -1 to the right.
    func swipeSides(minDx: CGFloat, ratio: CGFloat = 1.3, maxMs: Double = .infinity, blockTaps: Bool = false, onSwipe: @escaping (Int) -> Void) -> some View {
        modifier(SwipeSides(minDx: minDx, ratio: ratio, maxMs: maxMs, blockTaps: blockTaps, onSwipe: onSwipe))
    }
}

private struct SwipeSides: ViewModifier {
    let minDx: CGFloat, ratio: CGFloat, maxMs: Double
    var blockTaps = false
    let onSwipe: (Int) -> Void
    @State private var start: Date? = nil
    private var drag: some Gesture {
        DragGesture(minimumDistance: blockTaps ? 8 : 12)
            .onChanged { _ in if start == nil { start = Date() } }
            .onEnded { v in
                let ms = (start.map { Date().timeIntervalSince($0) } ?? 0) * 1000
                start = nil
                let dx = v.translation.width, dy = v.translation.height
                if abs(dx) >= minDx && abs(dx) >= abs(dy) * ratio && ms <= maxMs { onSwipe(dx < 0 ? 1 : -1) }
            }
    }
    @ViewBuilder func body(content: Content) -> some View {
        // Tab bars: once the finger slides, the drag wins over the buttons, so a short swipe never lands as a tap
        // (Krishna, 2026-12-12). Pages keep the gesture alongside their own scrolling.
        if blockTaps { content.highPriorityGesture(drag) } else { content.simultaneousGesture(drag) }
    }
}

/// Settings and Alerts draw their list icons larger: 44 pt tiles, radius 13, 24 pt glyphs.
private struct BigRowIconsKey: EnvironmentKey { static let defaultValue = false }
/// The floating bar shows a back circle on inner pages, so the page header drops its own back button (Krishna, 2026-12-12).
private struct BarBackKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var barBack: Bool { get { self[BarBackKey.self] } set { self[BarBackKey.self] = newValue } }
}
/// What a card sits on: the page (nil), or the sheet when inside one.
private struct CardBaseKey: EnvironmentKey { static let defaultValue: Color? = nil }

extension EnvironmentValues {
    var cardBase: Color? { get { self[CardBaseKey.self] } set { self[CardBaseKey.self] = newValue } }
    var bigRowIcons: Bool { get { self[BigRowIconsKey.self] } set { self[BigRowIconsKey.self] = newValue } }
}
