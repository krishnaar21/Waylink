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
            Themed().environmentObject(m)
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
                guard let shot = Launch.shot else { return }
                m.hideSplash()
                m.live.ask = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { NotificationCenter.default.post(name: .waylinkShot, object: shot) }
            }
    }
}

extension Notification.Name { static let waylinkShot = Notification.Name("waylink-shot") }
