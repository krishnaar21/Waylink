import SwiftUI
import WaylinkCore

/// Launch arguments for the screenshot run on CI: `-shot today|page:fuel|sheet:garage -theme sketch -dark 1 -sample 1`.
enum Launch {
    static let args = UserDefaults.standard
    static var shot: String? { args.string(forKey: "shot") }
    static var theme: String? { args.string(forKey: "theme") }
    static var dark: Bool? { args.object(forKey: "dark") == nil ? nil : args.bool(forKey: "dark") }
    static var sample: Bool { args.bool(forKey: "sample") }
    static var fresh: Bool { args.bool(forKey: "fresh") }
    /// UI tests: no nudges popping over what the test taps.
    static var uitest: Bool { args.bool(forKey: "uitest") }
}

@main
struct WaylinkApp: App {
    @StateObject private var m: AppModel

    init() {
        if Launch.shot != nil { Motion.still = true }
        var preview: AppState? = nil
        if Launch.sample || Launch.fresh || Launch.shot != nil {
            var s = Launch.fresh ? freshState() : Sample.seed(freshState())
            if let t = Launch.theme { s.settings.theme = t; if PREMIUM_THEMES.contains(t) { s.settings.supporter = true } }
            preview = s
        }
        _m = StateObject(wrappedValue: AppModel(preview: preview))
    }

    var body: some Scene {
        WindowGroup {
            if Launch.shot == "liveturn" { LiveTurnPreview() } else { Themed().environmentObject(m) }
        }
    }
}

/// Puts the colours and looks picked in Settings into the environment, following the phone's light or dark setting.
private struct Themed: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let st = m.s.settings
        let sysDark = Launch.dark ?? (scheme == .dark)
        let (c, scene) = colorsFor(st.theme, accent: st.accent, supporter: st.supporter, sysDark: sysDark)
        RootView()
            .environment(\.w, c)
            .environment(\.looks, Looks(progress: st.progress, icons: st.icons, scene: scene, titleFont: st.font, bodyFont: st.bodyFont))
            // Auto leaves the scheme to the phone: forcing one made the scheme read back the forced value, so Auto stuck
            // on whatever it first picked (Krishna, 12-13).
            .preferredColorScheme(st.theme == "auto" ? nil : (c.dark ? .dark : .light))
            .tint(c.accent)
            .onAppear {
                guard let shot = Launch.shot else {
                    // iOS only changes icons once the app is on screen.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { AppIcon.dropRetired(accent: m.s.settings.accent) }
                    return
                }
                m.hideSplash()
                m.live.ask = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { NotificationCenter.default.post(name: .waylinkShot, object: shot) }
            }
    }
}

extension Notification.Name { static let waylinkShot = Notification.Name("waylink-shot") }

/// CI screenshot of the lock screen's live turn and Dynamic Island pieces, drawn with the widget's own views.
private struct LiveTurnPreview: View {
    private let rows: [LiveTurnAttributes.ContentState] = [
        .init(glyph: "left", exit: 0, dist: "340", unit: "m", lead: "Turn left onto", road: "7th Cross Road",
              arrive: Date().addingTimeInterval(19 * 60), left: "5.4 km", paused: false, bike: true, progress: 0.62),
        .init(glyph: "roundabout-right", exit: 3, dist: "1.2", unit: "km", lead: "Exit 3 onto", road: "Hosur Road",
              arrive: Date().addingTimeInterval(42 * 60), left: "23 km", paused: false, bike: true, progress: 0.2),
        .init(glyph: "keep-right", exit: 0, dist: "80", unit: "m", lead: "Keep right onto", road: "Hebbal Flyover",
              arrive: Date().addingTimeInterval(8 * 60), left: "2.1 km", paused: true, bike: false, progress: 0.85),
        .init(glyph: "destination", exit: 0, dist: "0", unit: "m", lead: "", road: "",
              arrive: Date(), left: "0 m", paused: false, bike: true, progress: 1, arrived: true),
    ]
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.16, green: 0.2, blue: 0.3), Color(red: 0.05, green: 0.06, blue: 0.1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("9:41").font(.system(size: 84, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.9)).padding(.top, 40)
                ForEach(rows, id: \.self) { r in
                    LiveTurnCard(s: r, dest: "HSR Layout").background(liveTurnTint.opacity(0.92), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                HStack(spacing: 10) {
                    PlainTurnArrow(glyph: "left", color: .white, sw: 14).frame(width: 18, height: 22)
                    Spacer()
                    Text("340 m").font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                }
                .padding(.horizontal, 16).frame(width: 250, height: 37).background(.black, in: Capsule())
                Spacer()
            }
            .padding(.horizontal, 12)
        }
    }
}
