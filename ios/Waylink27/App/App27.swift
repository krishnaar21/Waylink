import SwiftUI
import WaylinkCore

/// Launch arguments for the screenshot run on CI: `-shot today|page:fuel|sheet:garage -dark 1 -sample 1`.
/// The same keys as the classic app, so its screens and sheets open the same way.
enum Launch {
    static let args = UserDefaults.standard
    static var shot: String? { args.string(forKey: "shot") }
    static var theme: String? { args.string(forKey: "theme") }
    static var dark: Bool? { args.object(forKey: "dark") == nil ? nil : args.bool(forKey: "dark") }
    static var sample: Bool { args.bool(forKey: "sample") }
    static var fresh: Bool { args.bool(forKey: "fresh") }
    static var uitest: Bool { args.bool(forKey: "uitest") }
}

extension Notification.Name { static let waylinkShot = Notification.Name("waylink-shot") }

/// Waylink 27: the same app and data model as the classic Waylink, drawn in the phone's own design language
/// (Liquid Glass bars and controls, system lists, sheets, SF Symbols and Dynamic Type).
@main
struct Waylink27App: App {
    @StateObject private var m: AppModel

    init() {
        if Launch.shot != nil { Motion.still = true }
        var preview: AppState? = nil
        if Launch.sample || Launch.fresh || Launch.shot != nil {
            var s = Launch.fresh ? freshState() : Sample.seed(freshState())
            if let t = Launch.theme { s.settings.theme = t }
            preview = s
        }
        _m = StateObject(wrappedValue: AppModel(preview: preview))
    }

    var body: some Scene {
        WindowGroup { NativeThemed().environmentObject(m) }
    }
}

/// Light, dark or the phone's choice, and the rider's accent colour. The shared screens and sheets read their colours
/// from `\.w`, so they get the system's own grouped colours here.
private struct NativeThemed: View {
    @EnvironmentObject var m: AppModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let st = m.s.settings
        let forced = Launch.dark ?? Appearance.forced(st.theme)
        let dark = forced ?? (scheme == .dark)
        let c = NativePalette.colors(accent: st.accent, dark: dark)
        Root27()
            .environment(\.w, c)
            .environment(\.looks, Looks(progress: st.progress, icons: "line", scene: dark ? "dark" : "light", titleFont: "system", bodyFont: "system"))
            .preferredColorScheme(forced.map { $0 ? .dark : .light })
            .tint(c.accent)
            .onAppear {
                guard let shot = Launch.shot else { return }
                m.hideSplash()
                m.live.ask = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NotificationCenter.default.post(name: .waylinkShot, object: shot) }
            }
    }
}

/// Waylink 27 keeps three looks: follow the phone, light or dark. The classic themes map onto them.
enum Appearance: String, CaseIterable, Identifiable {
    case auto, light, dark
    var id: String { rawValue }
    var label: String { switch self { case .auto: "Automatic"; case .light: "Light"; case .dark: "Dark" } }
    var theme: String { switch self { case .auto: "auto"; case .light: "paper"; case .dark: "obsidian" } }
    static func of(_ theme: String) -> Appearance {
        switch theme { case "paper", "sketch": .light; case "obsidian", "amoled", "sketchdark": .dark; default: .auto }
    }
    /// nil: follow the phone.
    static func forced(_ theme: String) -> Bool? {
        switch of(theme) { case .auto: nil; case .light: false; case .dark: true }
    }
}
