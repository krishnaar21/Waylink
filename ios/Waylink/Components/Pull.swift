import SwiftUI

private let TRIGGER: CGFloat = 112

/// The tyre's tread blocks (web PTR_MARK), in a 100 × 100 box.
private let TREAD: [[CGFloat]] = "83.5 50.0 91.9 57.2,82.1 59.4 88.2 68.7,78.2 68.1 81.4 78.7,71.9 75.3 72.0 86.4,63.9 80.5 60.9 91.1,54.8 83.2 48.8 92.5,45.2 83.2 36.9 90.4,36.1 80.5 26.1 85.1,28.1 75.3 17.1 76.9,21.8 68.1 10.9 66.6,17.9 59.4 7.8 54.9,16.5 50.0 8.1 42.8,17.9 40.6 11.8 31.3,21.8 31.9 18.6 21.3,28.1 24.7 28.0 13.6,36.1 19.5 39.1 8.9,45.2 16.8 51.2 7.5,54.8 16.8 63.1 9.6,63.9 19.5 73.9 14.9,71.9 24.7 82.9 23.1,78.2 31.9 89.1 33.4,82.1 40.6 92.2 45.1"
    .split(separator: ",").map { $0.split(separator: " ").map { CGFloat(Double($0) ?? 0) } }

/// What a page's scroll view tells the pull-to-refresh wheel: how far it is pulled past the top.
@MainActor
final class PullState: ObservableObject {
    @Published var over: CGFloat = 0
    @Published var busy = false
    var enabled = true
    var onRefresh: () -> Void = {}
    private var armed = false
    private var peak: CGFloat = 0

    func report(_ y: CGFloat) {
        let d = max(0, y)
        if d == over { return }
        over = d
        guard enabled, !busy else { return }
        if d >= TRIGGER && !armed { armed = true; peak = d; UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        if armed { peak = max(peak, d) }
        // The finger let go: the bounce starts taking the page back up.
        if armed && d < peak - 6 {
            armed = false; peak = 0
            busy = true
            onRefresh()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in withAnimation(.easeOut(duration: 0.3)) { self?.busy = false } }
        }
        if d < 1 && !busy { armed = false; peak = 0 }
    }
}

private struct PullKey: EnvironmentKey { static let defaultValue: PullState? = nil }
extension EnvironmentValues {
    var pull: PullState? { get { self[PullKey.self] } set { self[PullKey.self] = newValue } }
}

/// Pull down at the top of a tab: a motorcycle wheel draws its tyre and rolls as you pull, then spins while it
/// refreshes (at least .9 s), like the web app's #ptr. The page's own bounce gives the rubber-band feel.
struct PullToRefresh<Content: View>: View {
    let enabled: Bool
    let onRefresh: () -> Void
    @ViewBuilder var content: () -> Content
    @StateObject private var st = PullState()
    @Environment(\.w) private var c

    var body: some View {
        ZStack(alignment: .top) {
            content().environment(\.pull, st)
            let d = st.over
            if d > 0.5 || st.busy {
                let p = min(1, d / TRIGGER)
                let draw: CGFloat = st.busy ? 1 : p
                TimelineView(.animation(paused: !st.busy || Motion.still)) { tl in
                    let spin = st.busy ? tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.7) / 0.7 * 360 : 0
                    Wheel(draw: draw, roll: Double(d) * 3 + spin, ink: c.ink, rim: c.accent)
                        .frame(width: 46, height: 46)
                        // Centred in the open band, with room above and below (Krishna, 12-22).
                        .offset(y: st.busy ? 39 : d * 0.5 - 23 + 8)
                        .opacity(st.busy ? 1 : Double(min(1, p * 1.4)))
                }
                .allowsHitTesting(false)
            }
        }
        .onAppear { st.enabled = enabled; st.onRefresh = onRefresh }
        .onChange(of: enabled) { _, v in st.enabled = v }
    }
}

private struct Wheel: View {
    let draw: CGFloat
    let roll: Double
    let ink: Color, rim: Color
    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 100
            ctx.scaleBy(x: k, y: k)
            ctx.translateBy(x: 50, y: 50); ctx.rotate(by: .degrees(roll)); ctx.translateBy(x: -50, y: -50)
            ctx.stroke(Path(ellipseIn: CGRect(x: 12, y: 12, width: 76, height: 76)), with: .color(ink.opacity(0.22 * Double(draw))), lineWidth: 12)
            var a = Path()
            a.addArc(center: CGPoint(x: 50, y: 50), radius: 44.5, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * Double(draw)), clockwise: false)
            ctx.stroke(a, with: .color(ink), lineWidth: 4.5)
            ctx.stroke(Path(ellipseIn: CGRect(x: 18.5, y: 18.5, width: 63, height: 63)), with: .color(rim), lineWidth: 3.5)
            for t in TREAD {
                var l = Path(); l.move(to: CGPoint(x: t[0], y: t[1])); l.addLine(to: CGPoint(x: t[2], y: t[3]))
                ctx.stroke(l, with: .color(ink.opacity(Double(draw))), style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
            }
        }
    }
}

/// Floating tab bar only: pages report how they scroll, and the bar folds to one circle on the way down. It opens
/// again on a tap, or by itself 5 s after the scrolling stops (Krishna, 2026-12-12), like iOS 26's tab bar minimize.
@MainActor
final class BarFold: ObservableObject {
    @Published var folded = false
    private var run: CGFloat = 0
    private var last: CGFloat = 0
    private var reopen: Task<Void, Never>?

    func report(_ y: CGFloat) {
        let dy = y - last
        last = y
        // Back at the top of the page: the tabs open again (Krishna, 2026-12-12).
        if y <= 2 { run = 0; if folded { set(false) }; return }
        if dy == 0 { return }
        // Count travel in one direction; a change of direction starts the count again.
        run = (dy > 0) == (run > 0) ? run + dy : dy
        if run > 40 && y > 4 { set(true) }
        if folded {
            reopen?.cancel()
            reopen = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard !Task.isCancelled else { return }
                self?.set(false)
            }
        }
    }

    func set(_ on: Bool) {
        if !on { reopen?.cancel(); reopen = nil }
        guard on != folded else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) { folded = on }
    }
}

private struct BarFoldKey: EnvironmentKey { static let defaultValue: BarFold? = nil }
extension EnvironmentValues {
    var barFold: BarFold? { get { self[BarFoldKey.self] } set { self[BarFoldKey.self] = newValue } }
}
