import SwiftUI

/// Design tokens, the same as the Android app's Theme.kt (from the web app's Paper and Paper dark themes).
struct WColors: Equatable {
    var dark: Bool
    var bg, card, sheet, raised, ink, ink2, ink3, ink4, line, segOff: Color
    var sage, sageInk, amber, red, tintSage, tintAmber, tintRed: Color
    var heroOk, heroSoon, heroBad, heroOff: [Color]
    var accent, onAccent, backdrop: Color
    func inkA(_ a: Double) -> Color { ink.opacity(a) }
}

extension Color {
    /// 0xAARRGGBB, like Compose's Color(0xFF…).
    init(argb: UInt32) {
        self.init(.sRGB, red: Double((argb >> 16) & 0xff) / 255, green: Double((argb >> 8) & 0xff) / 255, blue: Double(argb & 0xff) / 255, opacity: Double(argb >> 24) / 255)
    }
    /// "#RRGGBB" or "#AARRGGBB"; nil when it isn't one.
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard let v = UInt32(s, radix: 16) else { return nil }
        if s.count == 6 { self.init(argb: 0xFF00_0000 | v) } else if s.count == 8 { self.init(argb: v) } else { return nil }
    }
    static let white = Color(argb: 0xFFFFFFFF)
}

enum Accent: String, CaseIterable {
    case rust, wine, blue, slate, amber, mint
    var label: String { switch self { case .rust: "Rust"; case .wine: "Wine"; case .blue: "Blue"; case .slate: "Stealth"; case .amber: "Amber"; case .mint: "Mint" } }
    var light: Color { switch self {
        case .rust: Color(argb: 0xFFBF4128); case .wine: Color(argb: 0xFFA8162A); case .blue: Color(argb: 0xFF1D56CF)
        case .slate: Color(argb: 0xFF4E5A6E); case .amber: Color(argb: 0xFFA86610); case .mint: Color(argb: 0xFF24715F) } }
    var dark: Color { switch self {
        case .rust: Color(argb: 0xFFE46A48); case .wine: Color(argb: 0xFFDA4B5C); case .blue: Color(argb: 0xFF6A97EE)
        case .slate: Color(argb: 0xFFA7B1C2); case .amber: Color(argb: 0xFFE19A46); case .mint: Color(argb: 0xFF4FB396) } }
    var onDark: Color { switch self { case .slate, .amber, .mint: Color(argb: 0xFF1E1B17); default: .white } }
    /// Brighter accents on the Dark and Navy themes.
    var night: (Color, Color) { switch self {
        case .wine: (Color(argb: 0xFFEC3446), .white); case .rust: (Color(argb: 0xFFE8603F), .white); case .blue: (Color(argb: 0xFF4C8DFF), .white)
        case .slate: (Color(argb: 0xFF93A0B6), Color(argb: 0xFF111111)); case .amber: (Color(argb: 0xFFE8A93F), Color(argb: 0xFF111111)); case .mint: (Color(argb: 0xFF4FC3A1), Color(argb: 0xFF111111)) } }
    static func of(_ key: String?) -> Accent { Accent(rawValue: key ?? "") ?? .wine }
}

enum Palette {
    static func paper(_ a: Accent) -> WColors {
        WColors(dark: false,
                bg: Color(argb: 0xFFEEE7DA), card: Color(argb: 0xFFF7F1E6), sheet: Color(argb: 0xFFF4EEE2), raised: Color(argb: 0xFFFBF7EF),
                ink: Color(argb: 0xFF2A2620), ink2: Color(argb: 0xFF4B4539), ink3: Color(argb: 0xFF746C5E), ink4: Color(argb: 0xFFA49B8B),
                line: Color(argb: 0x1F3C301E), segOff: Color(argb: 0xFFDDD3C2),
                sage: Color(argb: 0xFF7F9C8A), sageInk: Color(argb: 0xFF3F6150), amber: Color(argb: 0xFFB86E10), red: Color(argb: 0xFFB8352A),
                tintSage: Color(argb: 0xFFE2E6D6), tintAmber: Color(argb: 0xFFF1E2C6), tintRed: Color(argb: 0xFFF2DDD4),
                heroOk: [Color(argb: 0xFFE3E6D3), Color(argb: 0xFFEEEADF)], heroSoon: [Color(argb: 0xFFF0E0C2), Color(argb: 0xFFF2EADB)],
                heroBad: [Color(argb: 0xFFEFD8CC), Color(argb: 0xFFF2E6DD)], heroOff: [Color(argb: 0xFFE7E0D3), Color(argb: 0xFFEEE8DE)],
                accent: a.light, onAccent: .white, backdrop: Color(argb: 0x523C3223))
    }
    static func paperDark(_ a: Accent) -> WColors {
        WColors(dark: true,
                bg: Color(argb: 0xFF1E1B17), card: Color(argb: 0xFF2A2621), sheet: Color(argb: 0xFF2C2823), raised: Color(argb: 0xFF35302A),
                ink: Color(argb: 0xFFEDE5D6), ink2: Color(argb: 0xFFCBC1AF), ink3: Color(argb: 0xFF9C9282), ink4: Color(argb: 0xFF6F675B),
                line: Color(argb: 0x1CF0E1C8), segOff: Color(argb: 0xFF3B352E),
                sage: Color(argb: 0xFF93A584), sageInk: Color(argb: 0xFFB8C9A8), amber: Color(argb: 0xFFE3A452), red: Color(argb: 0xFFEE8C72),
                tintSage: Color(argb: 0xFF2C3327), tintAmber: Color(argb: 0xFF3A2F1E), tintRed: Color(argb: 0xFF3A2722),
                heroOk: [Color(argb: 0xFF2E3529), Color(argb: 0xFF262520)], heroSoon: [Color(argb: 0xFF3B301F), Color(argb: 0xFF2A2620)],
                heroBad: [Color(argb: 0xFF3D2823), Color(argb: 0xFF2A2421)], heroOff: [Color(argb: 0xFF2E2A24), Color(argb: 0xFF262320)],
                accent: a.dark, onAccent: a.onDark, backdrop: Color(argb: 0x8C000000))
    }
    /// "Light": cool greys.
    static func cool(_ a: Accent) -> WColors {
        WColors(dark: false,
                bg: Color(argb: 0xFFEDEFF2), card: Color(argb: 0xFFF9FAFB), sheet: Color(argb: 0xFFF5F6F8), raised: Color(argb: 0xFFFFFFFF),
                ink: Color(argb: 0xFF12151A), ink2: Color(argb: 0xFF3C424B), ink3: Color(argb: 0xFF626973), ink4: Color(argb: 0xFF9AA0A9),
                line: Color(argb: 0x1112151A), segOff: Color(argb: 0xFFD9DDE2),
                sage: Color(argb: 0xFF7F9C8A), sageInk: Color(argb: 0xFF3F6150), amber: Color(argb: 0xFFB86E10), red: Color(argb: 0xFFB8352A),
                tintSage: Color(argb: 0xFFE1EAE4), tintAmber: Color(argb: 0xFFF4E9D6), tintRed: Color(argb: 0xFFF7E6E3),
                heroOk: [Color(argb: 0xFFD8E5DD), Color(argb: 0xFFE5EDE8), Color(argb: 0xFFEEF2EF)], heroSoon: [Color(argb: 0xFFF1E4CB), Color(argb: 0xFFF5EDDF), Color(argb: 0xFFF7F4EE)],
                heroBad: [Color(argb: 0xFFF1DAD5), Color(argb: 0xFFF5E7E4), Color(argb: 0xFFF7F0EF)], heroOff: [Color(argb: 0xFFE1E4E9), Color(argb: 0xFFE9EBEF), Color(argb: 0xFFF0F1F4)],
                accent: a.light, onAccent: .white, backdrop: Color(argb: 0x5719202C))
    }
    /// "Dark" (obsidian) and "Navy" (amoled).
    static func night(_ a: Accent, navy: Bool) -> WColors {
        let (ac, on) = a.night
        return WColors(dark: true,
                       bg: navy ? Color(argb: 0xFF0B1530) : Color(argb: 0xFF0E1013), card: navy ? Color(argb: 0xFF13203F) : Color(argb: 0xFF171A1F),
                       sheet: navy ? Color(argb: 0xFF15234A) : Color(argb: 0xFF1A1D22), raised: navy ? Color(argb: 0xFF1C2B55) : Color(argb: 0xFF23272D),
                       ink: navy ? Color(argb: 0xFFEAF0FF) : Color(argb: 0xFFEDEFF3), ink2: navy ? Color(argb: 0xFFB9C4E2) : Color(argb: 0xFFBCC2CB),
                       ink3: navy ? Color(argb: 0xFF8794B8) : Color(argb: 0xFF8C939D), ink4: navy ? Color(argb: 0xFF5B6890) : Color(argb: 0xFF5E656E),
                       line: navy ? Color(argb: 0x12C8D7FF) : Color(argb: 0x0FFFFFFF), segOff: navy ? Color(argb: 0xFF26365F) : Color(argb: 0xFF2D323A),
                       sage: Color(argb: 0xFF86A796), sageInk: Color(argb: 0xFFA9C9B8), amber: Color(argb: 0xFFE6A24E), red: Color(argb: 0xFFF08A7C),
                       tintSage: Color(argb: 0xFF1E2B25), tintAmber: Color(argb: 0xFF33291C), tintRed: Color(argb: 0xFF33211F),
                       heroOk: [Color(argb: 0xFF1F2D27), Color(argb: 0xFF1A2320), Color(argb: 0xFF171C1C)], heroSoon: [Color(argb: 0xFF342A1C), Color(argb: 0xFF28231D), Color(argb: 0xFF1E1D1C)],
                       heroBad: [Color(argb: 0xFF3A2322), Color(argb: 0xFF2B2021), Color(argb: 0xFF201C1F)], heroOff: [Color(argb: 0xFF22262C), Color(argb: 0xFF1B1E23)],
                       accent: ac, onAccent: on, backdrop: Color(argb: 0x99000000))
    }
}

/// Every theme the picker can show: key, label, page / card / ink colours for its little preview, and its subtitle.
let THEMES: [[String]] = [
    ["auto", "Auto", "#EEE7DA", "#F7F1E6", "#2A2620", "Follows phone"],
    ["paper", "Light", "#EDEFF2", "#F9FAFB", "#12151A", "Light"],
    ["obsidian", "Dark", "#0E1013", "#171A1F", "#EDEFF3", "Dark"],
    ["amoled", "Navy", "#0B1530", "#13203F", "#EAF0FF", "Dark"],
    ["sketch", "Paper", "#EEE7DA", "#F7F1E6", "#2A2620", "Light"],
    ["sketchdark", "Paper dark", "#1E1B17", "#2A2621", "#EDE5D6", "Dark"],
]

/// Themes only supporters can pick (Paper and Paper dark).
let PREMIUM_THEMES: Set<String> = ["sketch", "sketchdark"]
let SUPPORTER_PRICE = 120
let SUPPORTER_PRICE_TEXT = "₹\(SUPPORTER_PRICE) (GST included)"

/// The theme to actually draw. Auto follows the phone: Paper themes for supporters, Light and Dark for everyone else.
func resolveTheme(_ theme: String, supporter: Bool, sysDark: Bool) -> String {
    if theme == "auto" || (PREMIUM_THEMES.contains(theme) && !supporter) {
        return supporter ? (sysDark ? "sketchdark" : "sketch") : (sysDark ? "obsidian" : "paper")
    }
    return theme
}

func colorsFor(_ theme: String, accent: String, supporter: Bool, sysDark: Bool) -> (WColors, String) {
    let a = Accent.of(accent)
    let t = resolveTheme(theme, supporter: supporter, sysDark: sysDark)
    let c: WColors
    switch t {
    case "sketch": c = Palette.paper(a)
    case "sketchdark": c = Palette.paperDark(a)
    case "paper": c = Palette.cool(a)
    case "obsidian": c = Palette.night(a, navy: false)
    case "amoled": c = Palette.night(a, navy: true)
    default: c = sysDark ? Palette.paperDark(a) : Palette.paper(a)
    }
    let scene: String
    switch t { case "sketchdark": scene = "night"; case "obsidian", "amoled": scene = "dark"; default: scene = "light" }
    return (c, scene)
}

/// App-wide looks picked in Settings: the service progress style and how icons are drawn.
struct Looks: Equatable {
    static let PROGRESS = [("gauge", "Fuel gauge"), ("road", "On the road"), ("tread", "Tyre tread"), ("dipstick", "Dipstick")]
    static let ICONS = [("line", "Line"), ("duo", "Glow"), ("fill", "Duotone")]
    var progress = "gauge"
    var icons = "line"
    /// Which onboarding scene fits the theme: light, dark (Dark, Navy) or night (Paper dark).
    var scene = "light"
    var titleFont = "system"
    var bodyFont = "system"
}

private struct ColorsKey: EnvironmentKey { static let defaultValue = Palette.paper(.wine) }
private struct LooksKey: EnvironmentKey { static let defaultValue = Looks() }
extension EnvironmentValues {
    var w: WColors { get { self[ColorsKey.self] } set { self[ColorsKey.self] = newValue } }
    var looks: Looks { get { self[LooksKey.self] } set { self[LooksKey.self] = newValue } }
}

/// Motion curves, the same as the Android app's Motion.kt.
enum Motion {
    /// Android Motion.kt: Spring = CubicBezier(0.32, 0.72, 0, 1), EaseIn = (0.4, 0, 1, 1).
    nonisolated(unsafe) static var still = false
    static func spring(_ ms: Double) -> Animation { .timingCurve(0.32, 0.72, 0, 1, duration: still ? 0 : ms / 1000) }
    static func easeIn(_ ms: Double) -> Animation { .timingCurve(0.4, 0, 1, 1, duration: still ? 0 : ms / 1000) }
    static func ease(_ ms: Double) -> Animation { .timingCurve(0.25, 0.1, 0.25, 1, duration: ms / 1000) }
    static func tween(_ ms: Double) -> Animation { .timingCurve(0.4, 0, 0.2, 1, duration: ms / 1000) }
}

extension Color {
    /// Mixes two colours in sRGB, [t] of the way from [a] to [b].
    static func lerp(_ a: Color, _ b: Color, _ t: Double) -> Color {
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0, br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        UIColor(a).getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        UIColor(b).getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        let k = CGFloat(t)
        return Color(.sRGB, red: Double(ar + (br - ar) * k), green: Double(ag + (bg - ag) * k), blue: Double(ab + (bb - ab) * k), opacity: Double(aa + (ba - aa) * k))
    }
}
