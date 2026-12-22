import SwiftUI
import WaylinkCore

/* Shared pieces for the inner pages and sheets (Android Kit.kt, Forms.kt, Surfaces.kt): page scaffold, lists, chips, checks, fields. */

/// What the stuck header shows: the page's title, its back button, its end action and anything pinned below (tabs).
final class StickyHead {
    var title: String?
    var onBack: (() -> Void)?
    var end: AnyView?
    var below: AnyView?
    init(title: String?, onBack: (() -> Void)? = nil, end: AnyView? = nil, below: AnyView? = nil) {
        self.title = title; self.onBack = onBack; self.end = end; self.below = below
    }
}

struct StickyKey: PreferenceKey {
    static var defaultValue: StickyHead? = nil
    static func reduce(value: inout StickyHead?, nextValue: () -> StickyHead?) { if let n = nextValue() { value = n } }
}

private struct ScrollYKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

extension View {
    /// Lets a page with its own header fill the stuck header (Today, Alerts).
    func stickyInfo(_ title: String?, onBack: (() -> Void)? = nil, end: AnyView? = nil, below: AnyView? = nil) -> some View {
        preference(key: StickyKey.self, value: StickyHead(title: title, onBack: onBack, end: end, below: below))
    }
    /// Reports how far the scroll view named [space] has scrolled.
    func readScroll(_ space: String, _ y: Binding<CGFloat>) -> some View {
        background(GeometryReader { g in Color.clear.preference(key: ScrollYKey.self, value: -g.frame(in: .named(space)).minY) })
            .onPreferenceChange(ScrollYKey.self) { y.wrappedValue = $0 }
    }
}

/// Room at the top of a page while the refresh wheel spins; it eases away when the wheel is done.
private struct PullHold: View {
    @ObservedObject var st: PullState
    var body: some View {
        // Deeper, so the wheel has room above and below it (Krishna, 12-22).
        Color.clear.frame(height: st.busy ? 104 : 0)
            .animation(st.busy ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.3), value: st.busy)
    }
}

/// A page that comes back from under a sliding page is already in place: no rise as it appears.
@MainActor enum PageRise {
    private static var until = Date.distantPast
    static func skip() { until = Date().addingTimeInterval(0.6) }
    static var skipping: Bool { Date() < until }
}

/// A scrolling page under the status bar with the tab bar's room at the bottom. Its PageHead sticks, small, once it scrolls.
struct Page<Content: View>: View {
    let bottom: CGFloat
    @ViewBuilder var content: () -> Content
    @State private var y: CGFloat = 0
    @State private var risen = false
    @Environment(\.w) private var c
    @Environment(\.pull) private var pull
    @Environment(\.barFold) private var fold

    init(bottom: CGFloat, @ViewBuilder content: @escaping () -> Content) { self.bottom = bottom; self.content = content }

    var body: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: 0) {
                // While the pull wheel spins, the page stays pulled down under it (Krishna, 12-13).
                if let pull { PullHold(st: pull) }
                content()
            }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16).padding(.top, 20).padding(.bottom, bottom + 40)
                .offset(y: risen ? 0 : 10)
                .readScroll("page", $y)
        }
        .coordinateSpace(name: "page")
        .trackScroll($y)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .overlayPreferenceValue(StickyKey.self) { head in StickyBar(head: head, stuck: y > 6) }
        .onAppear { if PageRise.skipping { risen = true } else { withAnimation(Motion.spring(550)) { risen = true } } }
        .onChange(of: y) { _, v in pull?.report(-v); fold?.report(v) }
    }
}

/// .pagehead.stuck: once the page scrolls 6 pt, the header sits over it on the page colour with a hairline under it, the title down to 22.
struct StickyBar: View {
    let head: StickyHead?
    let stuck: Bool
    @Environment(\.w) private var c
    @Environment(\.barBack) private var barBack
    var body: some View {
        VStack(spacing: 0) {
            if let head, stuck {
                VStack(alignment: .leading, spacing: 0) {
                    if let back = head.onBack, !barBack {
                        HStack { CircleBtn("back", "Back", action: back); Spacer(); head.end }.frame(height: 44)
                        if let t = head.title { Txt(t, T.title.with(size: 22, lineHeight: 26), c.ink, maxLines: 1).padding(.top, 6).padding(.leading, 12) }
                    } else if let t = head.title {
                        // The stuck title keeps the big title's line: 16 inside the card edge, 32 from the screen (Krishna, 12-19).
                        HStack { Txt(t, T.title.with(size: 22, lineHeight: 26), c.ink, maxLines: 1).padding(.leading, 12); Spacer(minLength: 0); head.end }.frame(minHeight: 44)
                    }
                    if let below = head.below { below.padding(.top, 8) }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(alignment: .bottom) {
                    ZStack(alignment: .bottom) { c.bg; c.inkA(0.09).frame(height: 0.5) }.ignoresSafeArea(edges: .top)
                }
                .transition(.opacity.animation(.linear(duration: Motion.still ? 0 : 0.25)))
            }
            Spacer(minLength: 0)
        }
        .animation(.linear(duration: Motion.still ? 0 : 0.25), value: stuck)
    }
}

/// .pagehead: optional back and action circles, then the title and its grey subtitle.
struct PageHead<Action: View>: View {
    let title: String
    let sub: String?
    var onBack: (() -> Void)? = nil
    var hasAction: Bool
    @ViewBuilder var action: () -> Action
    @Environment(\.w) private var c
    @Environment(\.barBack) private var barBack

    init(_ title: String, sub: String?, onBack: (() -> Void)? = nil, @ViewBuilder action: @escaping () -> Action) {
        self.title = title; self.sub = sub; self.onBack = onBack; self.action = action; self.hasAction = Action.self != EmptyView.self
    }

    var body: some View {
        // Widgets header (r35, Krishna 2026-12-13): a small grey line over the title, the page's one action on the right.
        VStack(alignment: .leading, spacing: 0) {
            if let onBack, !barBack {
                CircleBtn("back", "Back", action: onBack).padding(.bottom, 14)
            }
            HStack(alignment: .center, spacing: 6) {
                // No grey line over the title on tab and sub pages (Krishna, 12-13); only Today keeps its date line.
                VStack(alignment: .leading, spacing: 3) {
                    Txt(title, T.title.with(size: 26, lineHeight: 31), c.ink).accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                action()
            }
            // The row is as tall as the title, so a round action never pushes the cards down: every page has the same title-to-card gap (Krishna, 12-13).
            .frame(height: 31)
            // Title starts where card content starts, 16 inside the card edge (Krishna, 12-13).
            .padding(.leading, 16).padding(.trailing, 6)
            Spacer().frame(height: 20)
        }
        .stickyInfo(title, onBack: onBack, end: hasAction ? AnyView(action()) : nil)
    }
}

extension PageHead where Action == EmptyView {
    init(_ title: String, sub: String?, onBack: (() -> Void)? = nil) { self.init(title, sub: sub, onBack: onBack) { EmptyView() } }
}

/// Space between page sections (.section margin-top: 30px).
struct SectionGap: View { var body: some View { Spacer().frame(height: 30) } }

struct Gap: View {
    let h: CGFloat
    init(_ h: CGFloat) { self.h = h }
    var body: some View { Color.clear.frame(width: 0, height: h) }
}

/// A hairline divider, inset from the left like .row + .row::before.
struct Hairline: View {
    var start: CGFloat = 0
    @Environment(\.w) private var c
    @Environment(\.wRows) private var wRows
    // Dashed and lighter inside cards (Krishna, 2026-12-13).
    var body: some View {
        DashLine().stroke(c.line.opacity(0.75), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            .frame(height: 1).padding(.leading, wRows ? 0 : start)
    }
}

/// A horizontal line through the middle of its frame, for dashed rules.
struct DashLine: Shape {
    var vertical = false
    func path(in r: CGRect) -> Path {
        var p = Path()
        if vertical { p.move(to: CGPoint(x: r.midX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY)) }
        else { p.move(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)) }
        return p
    }
}

/// .list / .rows: a card whose children are separated by inset hairlines.
struct ListCard<Content: View>: View {
    var flat = false
    /// r35 widget card (.w + .w-rows): 16 inside, an optional grey title, rows flush with full-width dashed lines.
    var rows = false
    var title: String? = nil
    @ViewBuilder var content: () -> Content
    @Environment(\.w) private var c
    init(flat: Bool = false, rows: Bool = false, title: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.flat = flat; self.rows = rows || title != nil; self.title = title; self.content = content
    }
    var body: some View {
        if rows {
            VStack(alignment: .leading, spacing: 0) {
                // The title's 10 below plus a row's 11 on top would be 21; the mock has 10.
                if let title { CardTitle(title).padding(.bottom, -11) } // the band's 14 below, less a row's 11 on top
                content()
            }
            .padding(.horizontal, 16).padding(.vertical, 5)
            .padding(.top, title == nil ? 0 : 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.wRows, true)
            .card(flat ? 16 : 20)
        } else {
            let v = VStack(alignment: .leading, spacing: 0) { content() }.frame(maxWidth: .infinity, alignment: .leading)
            // Flat lists (in sheets) look like every other card now: soft fill from the sheet colour and a faint line.
            v.card(flat ? 16 : 20)
        }
    }
}

private struct WRowsKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Inside an r35 rows card: rows lose their side padding and lines run the full width.
    var wRows: Bool { get { self[WRowsKey.self] } set { self[WRowsKey.self] = newValue } }
}

/// .li: icon tile, title and description, and an end value with a chevron.
/// One icon tile size across the app (Krishna, 12-13): every row's grey tile is 44 with a 21 icon.
enum Tile {
    static let size: CGFloat = 44
    static let radius: CGFloat = 13
    static let icon: CGFloat = 21
}

struct ListRow<Trailing: View>: View {
    let title: String
    var desc: String? = nil
    var icon: String? = nil
    var end: String? = nil
    var danger = false
    var chevron = true
    var compact = false
    var onClick: (() -> Void)? = nil
    /// A colour for the icon tile (tinted fill, coloured icon), like iPhone Settings.
    var tone: Color? = nil
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.w) private var c
    @Environment(\.bigRowIcons) private var big
    @Environment(\.wRows) private var wRows

    init(_ title: String, desc: String? = nil, icon: String? = nil, end: String? = nil, danger: Bool = false, chevron: Bool = true,
         compact: Bool = false, tone: Color? = nil, onClick: (() -> Void)? = nil, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title; self.desc = desc; self.icon = icon; self.end = end; self.danger = danger; self.chevron = chevron
        self.compact = compact; self.tone = tone; self.onClick = onClick; self.trailing = trailing
    }

    var body: some View {
        if wRows { wRow } else { classic }
    }

    /// Widget rows: the same tile, type and spacing as the classic rows, so every list card reads alike (Krishna, 12-13:
    /// the Recent card looked odd beside the card above it); only the card's own 16 side padding differs.
    @ViewBuilder private var wRow: some View {
        let row = HStack(spacing: 0) {
            if let icon {
                IconTile(icon, size: Tile.size, radius: Tile.radius, iconSize: Tile.icon, bg: danger ? c.tintRed : c.inkA(0.06), tint: danger ? c.red : c.ink2)
                Spacer().frame(width: 14)
            }
            VStack(alignment: .leading, spacing: 0) {
                Txt(title, T.body.with(lineHeight: 22.4), danger ? c.red : c.ink, maxLines: 2)
                if let desc { Txt(desc, T.row.with(lineHeight: 20.3), c.ink3, maxLines: 2).padding(.top, 3) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                if let end { Txt(end, T.row.with(size: 15), c.ink3, maxLines: 1).padding(.leading, 8) }
                trailing()
                if onClick != nil && chevron { Ic("chev", size: 15, tint: c.ink3) }
            }
        }
        .frame(minHeight: 36)
        .padding(.vertical, 12)
        if let onClick { row.rowPress(label: title, action: onClick) } else { row }
    }

    @ViewBuilder private var classic: some View {
        let row = HStack(spacing: 0) {
            if let icon {
                // With a second line, the tile is as tall as the two lines of text, so the row looks balanced (Krishna, 2026-12-12).
                // A little bigger in Settings (Krishna, 12-13): 42 for one line, 46 with a second.
                IconTile(icon, size: Tile.size, radius: Tile.radius, iconSize: Tile.icon,
                         bg: danger ? c.tintRed : c.inkA(0.06), tint: danger ? c.red : c.ink2) // grey icons on cards (Krishna, 2026-12-13)
                Spacer().frame(width: 14)
            }
            VStack(alignment: .leading, spacing: 0) {
                Txt(title, compact ? T.body.with(size: 15, lineHeight: 21) : T.body.with(lineHeight: 22.4), danger ? c.red : c.ink, maxLines: 2)
                if let desc {
                    Txt(desc, compact ? T.row.with(size: 13, lineHeight: 18.5) : T.row.with(lineHeight: 20.3), c.ink3, maxLines: 2).padding(.top, 3)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let end { Txt(end, T.row.with(size: 15), c.ink3, maxLines: 1).padding(.leading, 8) }
            trailing()
            if onClick != nil && chevron { Ic("chev", size: 15, tint: c.ink3).padding(.leading, 6) }
        }
        .frame(minHeight: 36)
        .padding(.horizontal, 16).padding(.vertical, 13)
        if let onClick { row.rowPress(label: title, action: onClick) } else { row }
    }
}

extension ListRow where Trailing == EmptyView {
    init(_ title: String, desc: String? = nil, icon: String? = nil, end: String? = nil, danger: Bool = false, chevron: Bool = true,
         compact: Bool = false, tone: Color? = nil, onClick: (() -> Void)? = nil) {
        self.init(title, desc: desc, icon: icon, end: end, danger: danger, chevron: chevron, compact: compact, tone: tone, onClick: onClick) { EmptyView() }
    }
}

/// .chip: a 38 tall pill. [on] fills it with ink.
struct Chip: View {
    let text: String
    var icon: String? = nil
    var on = false
    let action: () -> Void
    @Environment(\.w) private var c
    init(_ text: String, icon: String? = nil, on: Bool = false, action: @escaping () -> Void) {
        self.text = text; self.icon = icon; self.on = on; self.action = action
    }
    var body: some View {
        HStack(spacing: 6) {
            if let icon { Ic(icon, size: 14, tint: on ? c.bg : c.ink) }
            Txt(text, T.row.with(size: 14.5), on ? c.bg : c.ink, maxLines: 1)
        }
        .padding(.horizontal, 15).frame(height: 38)
        .background(on ? c.ink : c.raised, in: Capsule())
        .overlay { if !on { Capsule().strokeBorder(c.line, lineWidth: 1) } }
        .pressable(label: text, scale: 0.95, action: action)
    }
}

/// .opill: the small red "Overdue" tag.
struct Opill: View {
    var text = "Overdue"
    @Environment(\.w) private var c
    var body: some View {
        Txt(text, T.chip.with(size: 11.5, lineHeight: 17), c.red).padding(.horizontal, 7).padding(.vertical, 1).background(c.tintRed, in: Capsule())
    }
}

/// .check: a round tick box.
struct CheckCircle: View {
    let on: Bool
    let label: String
    let action: () -> Void
    @Environment(\.w) private var c
    var body: some View {
        ZStack {
            if on { Circle().fill(c.ink); Ic("check", size: 13, tint: c.bg) } else { Circle().strokeBorder(c.ink4, lineWidth: 1.5) }
        }
        .frame(width: 24, height: 24)
        .pressable(label: label, action: action)
        .accessibilityValue(on ? "Done" : "Not done")
    }
}

/// .switch: 50 × 30 at 95 %, radius 10; a white 24 pt thumb with radius 8 slides 20 pt.
struct WSwitch: View {
    let on: Bool
    let label: String
    var enabled = true
    let action: () -> Void
    @Environment(\.w) private var c
    init(on: Bool, label: String, enabled: Bool = true, action: @escaping () -> Void) {
        self.on = on; self.label = label; self.enabled = enabled; self.action = action
    }
    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? c.accent : c.segOff)
                .animation(.linear(duration: Motion.still ? 0 : 0.25), value: on)
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white).shadow(color: .black.opacity(0.18), radius: 1.5, y: 0.5)
                if on { RoundedRectangle(cornerRadius: 2).fill(c.accent).frame(width: 2.5, height: 9) }
                else { Circle().strokeBorder(Color(argb: 0xFFA29C92), lineWidth: 2).frame(width: 8, height: 8) }
            }
            .frame(width: 24, height: 24)
            .offset(x: 3 + (on ? 20 : 0), y: 3)
            .animation(Motion.spring(320), value: on)
        }
        .frame(width: 50, height: 30)
        .scaleEffect(0.95)
        .opacity(enabled ? 1 : 0.4)
        .pressable(label: label, enabled: enabled, action: action)
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}

/// A labelled field (.field): grey label, then the input.
struct Field<Content: View>: View {
    let label: String
    var top: CGFloat = 0
    @ViewBuilder var content: () -> Content
    @Environment(\.w) private var c
    init(_ label: String, top: CGFloat = 0, @ViewBuilder content: @escaping () -> Content) { self.label = label; self.top = top; self.content = content }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // The label starts where the field's text starts, 16 in (Krishna, 12-19).
            Txt(label, T.eyebrow, c.ink3).noteInset()
            content()
        }
        .padding(.top, top)
    }
}

/// A labelled field with the web's spacing (.field margin-top: 18px).
func FormField<C: View>(_ label: String, @ViewBuilder _ content: @escaping () -> C) -> Field<C> { Field(label, top: 18, content: content) }

/// .hint: small grey help under a field.
struct Hint: View {
    let text: String
    @Environment(\.w) private var c
    init(_ text: String) { self.text = text }
    var body: some View { Txt(text, T.row.with(size: 13.5, lineHeight: 21), c.ink3).noteInset().padding(.top, 10) }
}

/// Two fields side by side (.two).
struct Two<L: View, R: View>: View {
    @ViewBuilder var left: () -> L
    @ViewBuilder var right: () -> R
    var body: some View {
        HStack(alignment: .top, spacing: 10) { left().frame(maxWidth: .infinity); right().frame(maxWidth: .infinity) }
    }
}

enum InputKind { case text, number, decimal, phone, email, url }
enum InputCaps { case sentences, words, chars, none }

/// .input: 52 tall, 16 radius, raised paper with a hairline ring that darkens on focus.
struct Input: View {
    @Binding var value: String
    var placeholder = ""
    var suffix: String? = nil
    var label: String? = nil
    var kind: InputKind = .text
    var caps: InputCaps = .sentences
    var maxLength = 60
    var multiline = false
    var onDone: (() -> Void)? = nil
    @FocusState private var focused: Bool
    @Environment(\.w) private var c

    init(_ value: Binding<String>, placeholder: String = "", suffix: String? = nil, label: String? = nil, kind: InputKind = .text,
         caps: InputCaps = .sentences, maxLength: Int = 60, multiline: Bool = false, onDone: (() -> Void)? = nil) {
        _value = value; self.placeholder = placeholder; self.suffix = suffix; self.label = label; self.kind = kind
        self.caps = caps; self.maxLength = maxLength; self.multiline = multiline; self.onDone = onDone
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        HStack(alignment: multiline ? .top : .center, spacing: 8) {
            ZStack(alignment: .topLeading) {
                if value.isEmpty { Txt(placeholder, T.input, c.ink4, maxLines: multiline ? nil : 1).allowsHitTesting(false) }
                field
                    .tstyle(T.input.with(lineHeight: multiline ? 24.75 : nil))
                    .foregroundStyle(c.ink)
                    .tint(c.accent)
                    .focused($focused)
                    .keyboardType(keyboard)
                    .textInputAutocapitalization(autocap)
                    .autocorrectionDisabled(kind != .text)
                    .submitLabel(onDone != nil ? .done : .next)
                    .onSubmit { onDone?() }
                    .onChange(of: value) { _, v in if v.count > maxLength { value = String(v.prefix(maxLength)) } }
                    .accessibilityLabel(label ?? placeholder)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let suffix { Txt(suffix, T.row, c.ink3) }
        }
        .padding(.horizontal, 16).padding(.vertical, multiline ? 14 : 0)
        .frame(minHeight: multiline ? 96 : 52, alignment: multiline ? .top : .center)
        .frame(height: multiline ? nil : 52)
        .background(c.raised, in: shape)
        .overlay(shape.strokeBorder(focused ? c.ink.opacity(0.55) : c.line, lineWidth: focused ? 1.5 : 1))
        .contentShape(shape)
        .onTapGesture { focused = true }
    }

    @ViewBuilder private var field: some View {
        if multiline { TextField("", text: $value, axis: .vertical).lineLimit(3...12) } else { TextField("", text: $value) }
    }

    private var keyboard: UIKeyboardType {
        switch kind { case .number: .numberPad; case .decimal: .decimalPad; case .phone: .phonePad; case .email: .emailAddress; case .url: .URL; case .text: .default }
    }
    private var autocap: TextInputAutocapitalization {
        switch caps { case .sentences: .sentences; case .words: .words; case .chars: .characters; case .none: .never }
    }
}

/// A select (.input with a chevron down, or [icon] for date fields). Tapping it opens [onOpen], usually a picker sheet.
struct Select: View {
    let text: String
    var label: String? = nil
    var icon: String? = nil
    let onOpen: () -> Void
    @Environment(\.w) private var c
    init(_ text: String, label: String? = nil, icon: String? = nil, onOpen: @escaping () -> Void) {
        self.text = text; self.label = label; self.icon = icon; self.onOpen = onOpen
    }
    var body: some View {
        SelectFace(text: text, icon: icon).pressable(label: label ?? text, action: onOpen)
    }
}

struct SelectFace: View {
    let text: String
    var icon: String? = nil
    @Environment(\.w) private var c
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        HStack(spacing: 0) {
            Txt(text, T.input, c.ink, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
            if let icon { Ic(icon, size: 21, tint: c.ink2) } else { Ic("chev", size: 14, tint: c.ink3).rotationEffect(.degrees(90)) }
        }
        .padding(.leading, 16).padding(.trailing, 14).frame(height: 52)
        .background(c.raised, in: shape)
        .overlay(shape.strokeBorder(c.line, lineWidth: 1))
    }
}

/// Rows for a picker sheet; the chosen one carries a check.
struct PickerList: View {
    let options: [(String, String)]
    let selected: String
    let onPick: (String) -> Void
    @Environment(\.w) private var c
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                if i > 0 { Hairline(start: 16) }
                HStack {
                    Txt(o.1, T.body, c.ink, maxLines: 1).frame(maxWidth: .infinity, alignment: .leading)
                    if o.0 == selected {
                        Ic("check", size: 12, tint: c.bg).frame(width: 20, height: 20).background(c.ink, in: Circle())
                    } else { Spacer().frame(width: 20) }
                }
                .padding(.horizontal, 16).padding(.vertical, 14)
                .pressable(label: o.1) { onPick(o.0) }
            }
        }
        .card(20, color: c.raised)
        .padding(.top, 12)
    }
}

/// A date input: looks like the other inputs; a tap anywhere on it (the date or the calendar icon) opens the system
/// calendar in a popover. The old invisible compact picker over it missed most taps (Krishna, 12-19).
struct DateField: View {
    let value: Int
    let onChange: (Int) -> Void
    var label = "Date"
    var max: Int? = nil
    var withTime = false
    @State private var open = false
    @Environment(\.w) private var c

    init(_ value: Int, label: String = "Date", max: Int? = nil, withTime: Bool = false, onChange: @escaping (Int) -> Void) {
        self.value = value; self.label = label; self.max = max; self.withTime = withTime; self.onChange = onChange
    }

    var body: some View {
        let d = Date(timeIntervalSince1970: Double(value) / 1000)
        let text = withTime ? "\(dFull(value)), \(clockText(d))" : dFull(value)
        let binding = Binding<Date>(get: { d }, set: { onChange(Int($0.timeIntervalSince1970 * 1000)) })
        SelectFace(text: text, icon: "cal")
            .pressable(label: "\(label), \(text)", scale: 0.985) { open = true }
            .popover(isPresented: $open, arrowEdge: .bottom) {
                VStack(spacing: 8) {
                    Group {
                        if let max {
                            DatePicker("", selection: binding, in: ...Date(timeIntervalSince1970: Double(max) / 1000), displayedComponents: withTime ? [.date, .hourAndMinute] : [.date])
                        } else {
                            DatePicker("", selection: binding, displayedComponents: withTime ? [.date, .hourAndMinute] : [.date])
                        }
                    }
                    .labelsHidden().datePickerStyle(.graphical).tint(c.accent)
                    Btn("Done", fill: true) { open = false }
                }
                .padding(16)
                .frame(width: 340)
                .presentationCompactAdaptation(.popover)
            }
    }

    private func clockText(_ d: Date) -> String {
        let cal = Calendar.current
        let h = cal.component(.hour, from: d), m = cal.component(.minute, from: d)
        return String(format: "%d:%02d %@", (h + 11) % 12 + 1, m, h < 12 ? "am" : "pm")
    }
}

/// Parses a number typed by hand; commas and spaces are ignored.
func parseNum(_ s: String) -> Double? {
    guard let d = Double(s.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")), d.isFinite else { return nil }
    return d
}

/// A whole number for an input, without ".0".
func numText(_ n: Double?) -> String {
    guard let n else { return "" }
    if n == n.rounded(.down) && abs(n) < 1e15 { return String(Int64(n)) }
    return String(n)
}

/// A text binding that passes every edit through [f] (digits only, a length cap).
func filtered(_ b: Binding<String>, _ f: @escaping (String) -> String) -> Binding<String> {
    Binding(get: { b.wrappedValue }, set: { b.wrappedValue = f($0) })
}
func digitsOnly(_ n: Int) -> (String) -> String { { String($0.filter(\.isNumber).prefix(n)) } }
func decimalOnly(_ n: Int) -> (String) -> String { { String($0.filter { $0.isNumber || $0 == "." }.prefix(n)) } }

/// The iOS swipe from the left edge, standing in for Android's back gesture: the view follows the finger a little and
/// goes back once it's dragged a quarter of the way (or flicked).
private struct EdgeBack: ViewModifier {
    let enabled: Bool
    let action: () -> Void
    @GestureState private var dx: CGFloat = 0
    func body(content: Content) -> some View {
        content
            .offset(x: enabled ? dx * 0.35 : 0)
            .overlay(alignment: .leading) {
                if enabled {
                    Color.clear.frame(width: 22).contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 8, coordinateSpace: .global)
                                .updating($dx) { v, st, _ in if v.translation.width > abs(v.translation.height) { st = max(0, v.translation.width) } }
                                .onEnded { v in
                                    let w = UIScreen.main.bounds.width
                                    if v.translation.width > w * 0.25 || v.predictedEndTranslation.width > w * 0.45 {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        action()
                                    }
                                }
                        )
                        .accessibilityHidden(true)
                }
            }
            .animation(Motion.spring(300), value: dx == 0)
    }
}

extension View {
    func edgeBack(_ enabled: Bool, _ action: @escaping () -> Void) -> some View { modifier(EdgeBack(enabled: enabled, action: action)) }

    /// Keeps [y] at the scroll offset. iOS 18+ reads it from the scroll view itself, which stays exact while scrolling;
    /// iOS 17 relies on the GeometryReader in readScroll.
    @ViewBuilder func trackScroll(_ y: Binding<CGFloat>) -> some View {
        if #available(iOS 18.0, *) {
            onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y + $0.contentInsets.top }) { _, v in y.wrappedValue = v }
        } else { self }
    }
}

extension View {
    /// Text above or below a rounded card starts where the card's corner ends, not at its outer edge.
    /// 16: notes start where card content starts (Krishna, 12-13).
    func noteInset() -> some View { padding(.horizontal, 16) }
}

/// The tinted tray at a card's foot (r35): full width, square on top under a dashed line; the card rounds its bottom.
private struct TrayBg: ViewModifier {
    @Environment(\.w) private var c
    func body(content: Content) -> some View {
        content
            // An explicit square shape: a bare colour background came out with rounded top corners on the phone.
            .background(Rectangle().fill(c.inkA(0.045)))
            .overlay(alignment: .top) { DashLine().stroke(c.inkA(0.07), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1) }
    }
}
extension View {
    func trayBg() -> some View { modifier(TrayBg()) }
}
