import SwiftUI
import UIKit
import WaylinkCore

// Waylink 27's own glass kit. Every screen sits on an ambient backdrop of soft colour, so the Liquid Glass panels,
// rows and controls on top have something to bend and tint. Built from `glassEffect`, not stock list chrome.

enum GK {
    static let radius: CGFloat = 28
    static let rowRadius: CGFloat = 22
    static let spring = Animation.spring(response: 0.38, dampingFraction: 0.74)
    static func base(_ dark: Bool) -> Color { dark ? Color(red: 0.02, green: 0.024, blue: 0.035) : Color(red: 0.945, green: 0.949, blue: 0.965) }
}

/// Soft blobs of the accent, indigo and teal, drifting slowly on a near-black (or near-white) base.
struct GlassBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.w) private var c
    @State private var drift = false
    var body: some View {
        let dark = scheme == .dark
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                GK.base(dark)
                blob(c.accent, dark ? 0.55 : 0.32, 0.95 * w).position(x: w * (drift ? 0.12 : 0.2), y: h * (drift ? 0.08 : 0.13))
                blob(Color(red: 0.36, green: 0.33, blue: 0.95), dark ? 0.42 : 0.22, 0.9 * w).position(x: w * (drift ? 0.98 : 0.88), y: h * (drift ? 0.42 : 0.36))
                blob(Color(red: 0.1, green: 0.72, blue: 0.7), dark ? 0.3 : 0.18, 0.8 * w).position(x: w * (drift ? 0.2 : 0.1), y: h * (drift ? 0.86 : 0.8))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear {
            guard !reduce, !Motion.still else { return }
            withAnimation(.easeInOut(duration: 18).repeatForever(autoreverses: true)) { drift = true }
        }
    }
    private func blob(_ col: Color, _ a: Double, _ d: CGFloat) -> some View {
        Circle().fill(RadialGradient(colors: [col.opacity(a), col.opacity(0)], center: .center, startRadius: 0, endRadius: d / 2))
            .frame(width: d, height: d)
            .blur(radius: 30)
    }
}

/// A screen: backdrop, a big custom header that scrolls with the page, then the content in a column.
struct GScreen<Trailing: View, Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content
    var refresh: (() async -> Void)? = nil

    init(_ title: String, subtitle: String? = nil, refresh: (() async -> Void)? = nil,
         @ViewBuilder trailing: @escaping () -> Trailing, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.subtitle = subtitle; self.refresh = refresh; self.trailing = trailing; self.content = content
    }

    var body: some View {
        let scroll = ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.system(size: 36, weight: .bold)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.7)
                            .accessibilityAddTraits(.isHeader)
                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 8)
                    trailing()
                }
                .padding(.top, 6)
                content()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background { GlassBackdrop() }
        .toolbar(.hidden, for: .navigationBar)
        if let refresh { scroll.refreshable { await refresh() } } else { scroll }
    }
}

extension GScreen where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil, refresh: (() async -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.init(title, subtitle: subtitle, refresh: refresh, trailing: { EmptyView() }, content: content)
    }
}

/// A pushed page: the same, with a glass back button and actions in the top row.
struct GPage<Trailing: View, Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss

    init(_ title: String, subtitle: String? = nil, @ViewBuilder trailing: @escaping () -> Trailing, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.subtitle = subtitle; self.trailing = trailing; self.content = content
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !title.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.system(size: 34, weight: .bold)).tracking(-0.6).lineLimit(1).minimumScaleFactor(0.7)
                            .accessibilityAddTraits(.isHeader)
                        if let subtitle { Text(subtitle).font(.subheadline.weight(.medium)).foregroundStyle(.secondary).lineLimit(1) }
                    }
                }
                content()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background { GlassBackdrop() }
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItemGroup(placement: .topBarTrailing) { trailing() } }
    }
}

extension GPage where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.init(title, subtitle: subtitle, trailing: { EmptyView() }, content: content)
    }
}

/// A glass panel.
struct GPanel<Content: View>: View {
    var radius: CGFloat = GK.radius
    var padding: CGFloat = 16
    var tint: Color? = nil
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(tint.map { Glass.regular.tint($0.opacity(0.28)) } ?? .regular, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Rows in one glass panel, with hairlines between them set in past the icon.
struct GGroup<Content: View>: View {
    var inset: CGFloat = 60
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content()) { subs in
                ForEach(Array(subs.enumerated()), id: \.element.id) { i, sv in
                    if i > 0 { Rectangle().fill(Color.primary.opacity(0.09)).frame(height: 0.5).padding(.leading, inset) }
                    sv
                }
            }
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: GK.rowRadius, style: .continuous))
    }
}

/// A section title over a panel, with an optional action on the right.
struct GTitle<Trailing: View>: View {
    let text: String
    @ViewBuilder var trailing: () -> Trailing
    init(_ text: String, @ViewBuilder trailing: @escaping () -> Trailing) { self.text = text; self.trailing = trailing }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
            Spacer()
            trailing().font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 4)
        .padding(.top, 10)
    }
}
extension GTitle where Trailing == EmptyView {
    init(_ text: String) { self.init(text, trailing: { EmptyView() }) }
}

/// The coloured icon of a row: a small glowing square of the tint.
struct GIcon: View {
    let key: String
    var tint: Color = .accentColor
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 32
    var body: some View {
        SymbolIcon(key, color: .white)
            .font(.system(size: side * 0.48, weight: .semibold))
            .frame(width: side, height: side)
            .background {
                RoundedRectangle(cornerRadius: side * 0.3, style: .continuous)
                    .fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: side * 0.3, style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
                    .shadow(color: tint.opacity(0.45), radius: 6, y: 2)
            }
    }
}

/// Rows highlight softly while pressed.
struct GPress: ButtonStyle {
    var highlight = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.primary.opacity(highlight && configuration.isPressed ? 0.08 : 0))
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// A tappable row: icon, title, a line under it, an optional value and a chevron.
struct GRow: View {
    let title: String
    var sub: String? = nil
    var icon: String? = nil
    var tint: Color = .accentColor
    var value: String? = nil
    var chevron = true
    var destructive = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            GRowBody(title: title, sub: sub, icon: icon, tint: destructive ? .red : tint, destructive: destructive) {
                if let value { Text(value).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                if chevron { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary) }
            }
        }
        .buttonStyle(GPress())
    }
}

/// The layout every row shares.
struct GRowBody<Trailing: View>: View {
    let title: String
    var sub: String? = nil
    var icon: String? = nil
    var tint: Color = .accentColor
    var destructive = false
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 14) {
            if let icon { GIcon(key: icon, tint: tint) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(destructive ? Color.red : Color.primary)
                if let sub { Text(sub).font(.footnote).foregroundStyle(.secondary).lineLimit(2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

/// A switch made of glass: a tinted track and a glass knob that slides with a spring.
struct GSwitch: View {
    let on: Bool
    var tint: Color = .accentColor
    let toggle: () -> Void
    var body: some View {
        Button(action: toggle) {
            ZStack(alignment: on ? .trailing : .leading) {
                Capsule()
                    .fill(on ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(Color.primary.opacity(0.14)))
                    .frame(width: 54, height: 32)
                Circle()
                    .fill(.white)
                    .frame(width: 26, height: 26)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    .padding(3)
            }
            .animation(GK.spring, value: on)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: on)
    }
}

/// A row with a glass switch; the whole row toggles.
struct GToggleRow: View {
    let title: String
    var sub: String? = nil
    var icon: String? = nil
    var tint: Color = .accentColor
    let on: Bool
    let toggle: () -> Void
    var body: some View {
        Button(action: toggle) {
            GRowBody(title: title, sub: sub, icon: icon, tint: tint) { GSwitch(on: on, tint: tint, toggle: toggle).allowsHitTesting(false) }
        }
        .buttonStyle(GPress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(sub ?? "")
    }
}

/// A segmented control: a glass capsule with a glass pill that slides to the chosen item.
struct GSegment<T: Hashable>: View {
    let items: [(T, String)]
    let selection: T
    let pick: (T) -> Void
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                let k = items[i].0, label = items[i].1
                let on = k == selection
                Button { pick(k) } label: {
                    Text(label).font(.subheadline.weight(on ? .semibold : .medium))
                        .foregroundStyle(on ? Color.primary : Color.secondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background {
                            if on {
                                Capsule().fill(Color.primary.opacity(0.1))
                                    .glassEffect(.regular.interactive(), in: Capsule())
                                    .matchedGeometryEffect(id: "seg", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(4)
        .glassEffect(.regular, in: Capsule())
        .animation(GK.spring, value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Glass buttons: tinted for the main action, clear for the rest.
struct GButton: View {
    enum Kind { case primary, secondary, danger }
    let title: String
    var icon: String? = nil
    var kind: Kind = .primary
    var full = false
    var small = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        let tint: Color? = kind == .primary ? .accentColor : kind == .danger ? .red : nil
        Button(action: action) {
            HStack(spacing: 7) {
                if let icon { Image(systemName: icon).font((small ? Font.subheadline : .body).weight(.semibold)) }
                Text(title).font((small ? Font.subheadline : .body).weight(.semibold)).lineLimit(1)
            }
            .foregroundStyle(tint == nil ? Color.primary : Color.white)
            .padding(.horizontal, small ? 14 : 20)
            .frame(maxWidth: full ? .infinity : nil, minHeight: small ? 36 : 50)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(tint.map { Glass.regular.tint($0).interactive() } ?? Glass.regular.interactive(), in: Capsule())
        .opacity(enabled ? 1 : 0.5)
    }
}

/// A round glass button with one symbol.
struct GCircle: View {
    let icon: String
    let label: String
    var tint: Color? = nil
    var size: CGFloat = 44
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(tint == nil ? Color.primary : Color.white)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(tint.map { Glass.regular.tint($0).interactive() } ?? Glass.regular.interactive(), in: Circle())
        .accessibilityLabel(label)
    }
}

/// A small glass label: a status or a count.
struct GChip: View {
    let text: String
    var icon: String? = nil
    var tint: Color? = nil
    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tint ?? Color.secondary)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .glassEffect(tint.map { Glass.regular.tint($0.opacity(0.25)) } ?? .regular, in: Capsule())
    }
}

/// A thin capsule meter, coloured by status.
struct GMeter: View {
    let value: Double
    var tint: Color = .accentColor
    var height: CGFloat = 6
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(LinearGradient(colors: [tint.opacity(0.75), tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, g.size.width * min(max(value, 0), 1)))
                    .shadow(color: tint.opacity(0.5), radius: 4)
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Labelled value on one line, for key/value lists inside a group.
struct GKV: View {
    let k: String
    let v: String
    var strong = false
    var body: some View {
        HStack {
            Text(k).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(v).fontWeight(strong ? .semibold : .regular).multilineTextAlignment(.trailing).lineLimit(2)
        }
        .font(.subheadline)
        .padding(.horizontal, 16).padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }
}

/// Empty state in a panel.
struct GEmpty: View {
    let title: String
    let text: String
    let icon: String
    var body: some View {
        GPanel {
            VStack(spacing: 8) {
                Image(systemName: icon).font(.largeTitle).foregroundStyle(.secondary).symbolRenderingMode(.hierarchical)
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 18)
        }
    }
}

/// A slider: a thin glowing track and a glass knob you drag. VoiceOver adjusts it in tenths.
struct GSlider: View {
    let value: Double
    var tint: Color = .accentColor
    let set: (Double) -> Void
    @State private var dragging = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, knob: CGFloat = 30
            let v = min(max(value, 0), 1)
            let x = (w - knob) * v
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1)).frame(height: 6)
                Capsule().fill(LinearGradient(colors: [tint.opacity(0.7), tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: x + knob / 2, height: 6)
                    .shadow(color: tint.opacity(0.5), radius: 4)
                Circle().fill(.white)
                    .frame(width: knob, height: knob)
                    .shadow(color: .black.opacity(0.22), radius: 4, y: 1)
                    .scaleEffect(dragging ? 1.15 : 1)
                    .offset(x: x)
            }
            .frame(height: 44)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { d in dragging = true; set(min(max((d.location.x - knob / 2) / max(w - knob, 1), 0), 1)) }
                .onEnded { _ in dragging = false })
            .animation(.spring(duration: 0.2), value: dragging)
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityValue("\(Int((min(max(value, 0), 1) * 100).rounded())) percent")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: set(min(value + 0.1, 1))
            case .decrement: set(max(value - 0.1, 0))
            @unknown default: break
            }
        }
    }
}
