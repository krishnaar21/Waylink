import SwiftUI
import WaylinkCore

/// The tab bar, blended into the page: no bar behind it, the content fades out under the icons, and the chosen tab
/// sits in a small glass pill that slides (and stretches a little) from tab to tab.
struct BlendBar: View {
    let current: Tab
    let badge: Int
    let select: (Tab) -> Void
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let items: [(Tab, String, String)] = [
        (.today, "sun.max", "Today"), (.route, "map", "Route"), (.trips, "road.lanes", "Rides"),
        (.alerts, "bell", "Alerts"), (.settings, "gearshape", "Settings"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Self.items, id: \.0) { t, icon, label in
                let on = t == current
                Button { select(t) } label: {
                    ZStack {
                        if on {
                            Capsule()
                                .fill(.clear)
                                .glassEffect(.regular.interactive(), in: Capsule())
                                .matchedGeometryEffect(id: "pill", in: pill)
                                .frame(width: 64, height: 44)
                        }
                        Image(systemName: on && icon != "road.lanes" ? icon + ".fill" : icon)
                            .font(.system(size: 21, weight: on ? .semibold : .regular))
                            .foregroundStyle(on ? Color.primary : Color.secondary.opacity(0.75))
                            .contentTransition(.symbolEffect(.replace))
                            .overlay(alignment: .topTrailing) {
                                if t == .alerts && badge > 0 {
                                    Circle().fill(Color.red).frame(width: 9, height: 9).offset(x: 4, y: -2)
                                }
                            }
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t == .alerts && badge > 0 ? "\(label), \(badge) new" : label)
                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
                .accessibilityIdentifier("tab-\(t.rawValue)")
            }
        }
        .padding(.horizontal, 12)
        .animation(reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.38, dampingFraction: 0.72), value: current)
        .sensoryFeedback(.selection, trigger: current)
    }
}

/// The page fading into the background under the tab bar, so the icons sit on the content without a bar.
struct BlendFade: View {
    var body: some View {
        LinearGradient(stops: [
            .init(color: Color(uiColor: .systemGroupedBackground).opacity(0), location: 0),
            .init(color: Color(uiColor: .systemGroupedBackground).opacity(0.82), location: 0.45),
            .init(color: Color(uiColor: .systemGroupedBackground), location: 1),
        ], startPoint: .top, endPoint: .bottom)
        .allowsHitTesting(false)
    }
}
