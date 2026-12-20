import SwiftUI
import UIKit

/*
 * Type, the same as the Android app's Type.kt (from the web app's computed styles at 390 px wide; 1 CSS px = 1 pt).
 * Display: the title face picked in Settings > Fonts. Body: the phone's own sans (SF Pro) or a bundled body face.
 * Mono: JetBrains Mono, for number plates and small tags.
 */
enum Face { case display, body, mono }

struct TStyle {
    var face: Face
    var size: CGFloat
    /// nil: the face's own weight (display titles use Fonts.titleWeight).
    var weight: CGFloat? = nil
    var lineHeight: CGFloat? = nil
    /// Letter spacing in em; nil: the face's default (display titles use the title tracking).
    var tracking: CGFloat? = nil
    /// Trim the half-leading off the first and last line (Compose LineHeightStyle.Trim.Both), for big readings.
    var tight = false

    func with(size: CGFloat? = nil, weight: CGFloat? = nil, lineHeight: CGFloat? = nil, tracking: CGFloat? = nil) -> TStyle {
        var s = self
        if let size { s.size = size }
        if let weight { s.weight = weight }
        if let lineHeight { s.lineHeight = lineHeight }
        if let tracking { s.tracking = tracking }
        return s
    }
}

enum Fonts {
    static let TITLES = ["system", "geist", "onest", "garamond", "crimson", "fraunces"]
    static let TITLE_NAMES = ["system": "System", "onest": "Onest", "geist": "Geist", "garamond": "EB Garamond", "crimson": "Crimson", "fraunces": "Fraunces"]
    static let BODIES = [("system", "System"), ("atkinson", "Atkinson"), ("public", "Public Sans")]
    static func titleTracking(_ k: String) -> CGFloat {
        switch k { case "onest": -0.035; case "garamond", "crimson": -0.01; case "fraunces": -0.02; case "geist": -0.04; default: -0.025 }
    }
    /// web --dw: system titles are 700, the rest 600 (the bundled title files carry their own weight).
    static func titleWeight(_ k: String) -> CGFloat { k == "system" ? 600 : 520 } // 15% lighter (Krishna, 12-20)

    private static var cache: [String: UIFont] = [:]

    /// Readable sizes (Krishna, 12-13: text read as tiny). Body and mono text under 18 grows by up to 1.5 pt,
    /// less as it nears 18, so 13 becomes 14.5, 15 becomes 16.5, 16 becomes 17 and 18+ stays. Display faces keep their size.
    static func readable(_ size: CGFloat, _ face: Face) -> CGFloat {
        if face == .display { return size }
        if size < 10 { return size + 1 }
        return size + min(1.5, max(0, 1.5 - max(0, size - 15) * 0.5))
    }

    static func uiFont(_ s: TStyle, looks: Looks) -> UIFont {
        let weight: CGFloat
        switch s.face {
        case .display: weight = s.weight ?? titleWeight(looks.titleFont)
        default: weight = s.weight ?? 400
        }
        var s = s
        s.size = readable(s.size, s.face)
        let key = "\(s.face)|\(looks.titleFont)|\(looks.bodyFont)|\(s.size)|\(weight)"
        if let f = cache[key] { return f }
        let f: UIFont
        switch s.face {
        case .display:
            switch looks.titleFont {
            case "geist": f = named(weight >= 550 ? "Geist-SemiBold" : "Geist-Regular", s.size)
            case "onest": f = named("Onest-Regular", s.size)
            case "garamond": f = named("EBGaramond-Regular", s.size)
            case "crimson": f = named("CrimsonPro-Regular", s.size)
            case "fraunces": f = named("Fraunces-9ptBlack", s.size)
            default: f = .systemFont(ofSize: s.size, weight: uiWeight(weight))
            }
        case .body:
            switch looks.bodyFont {
            case "atkinson": f = variable("AtkinsonHyperlegibleNext-Regular", s.size, weight == 400 ? 450 : weight)
            case "public": f = variable("PublicSans-Thin", s.size, weight == 400 ? 450 : weight)
            default: f = .systemFont(ofSize: s.size, weight: uiWeight(weight))
            }
        case .mono:
            f = named(weight >= 500 ? "JetBrainsMono-Medium" : "JetBrainsMono-Regular", s.size)
        }
        cache[key] = f
        return f
    }

    private static func named(_ n: String, _ size: CGFloat) -> UIFont { UIFont(name: n, size: size) ?? .systemFont(ofSize: size) }

    /// A variable body face at a weight ('wght' axis), like Compose FontVariation.weight.
    private static func variable(_ n: String, _ size: CGFloat, _ w: CGFloat) -> UIFont {
        let wght: UInt32 = 0x7767_6874 // 'wght'
        let d = UIFontDescriptor(fontAttributes: [.name: n, kCTFontVariationAttribute as UIFontDescriptor.AttributeName: [wght: w]])
        return UIFont(descriptor: d, size: size)
    }

    static func uiWeight(_ w: CGFloat) -> UIFont.Weight {
        switch w {
        case ..<250: .thin
        case ..<350: .light
        case ..<450: .regular
        case ..<550: .medium
        case ..<650: .semibold
        case ..<750: .bold
        default: .heavy
        }
    }

    static func tracking(_ s: TStyle, looks: Looks) -> CGFloat {
        let em = s.tracking ?? (s.face == .display ? titleTracking(looks.titleFont) : 0)
        return em * readable(s.size, s.face)
    }
}

enum T {
    /// Page titles: "Friday", "Settings".
    static let title = TStyle(face: .display, size: 23, lineHeight: 27)
    static let onbTitle = title.with(size: 32, lineHeight: 35.8)
    static let slideTitle = title.with(size: 28, lineHeight: 32.2)
    static let sheetTitle = title.with(size: 24, lineHeight: 25.2)
    static let verdict = title.with(size: 28, lineHeight: 29.4)
    /// Big readings; size set per use.
    static func big(_ size: CGFloat) -> TStyle { TStyle(face: .display, size: size, lineHeight: size, tight: true) }
    static let cardTitle = title.with(size: 21, lineHeight: 24)
    static let tileTitle = title.with(size: 18, lineHeight: 19.8)

    static let subtitle = TStyle(face: .body, size: 15, lineHeight: 20)
    static let body = TStyle(face: .body, size: 16, lineHeight: 24)
    static let lead = TStyle(face: .body, size: 15.5, lineHeight: 24)
    static let sheetLead = TStyle(face: .body, size: 16, lineHeight: 25.6)
    static let onbP = TStyle(face: .body, size: 15, lineHeight: 23.25)
    /// Small grey captions over values ("Odometer", "Trip A", "Verdict").
    static let eyebrow = TStyle(face: .body, size: 13.5, weight: 500, lineHeight: 20)
    /// Section headings on a page ("Readings", "Do these first").
    static let section = TStyle(face: .body, size: 18, weight: 600, lineHeight: 27, tracking: -0.01)
    static let link = TStyle(face: .body, size: 13.5, weight: 500, lineHeight: 20)
    static let unit = TStyle(face: .body, size: 13, lineHeight: 19.5)
    /// .ms-t: small card titles ("Preview states", "App icon").
    static let msT = TStyle(face: .body, size: 17, weight: 650, lineHeight: 25.5)
    static let row = TStyle(face: .body, size: 14, lineHeight: 21)
    static let rowTitle = TStyle(face: .body, size: 15, weight: 600, lineHeight: 22.5)
    static let rowSub = TStyle(face: .body, size: 13, lineHeight: 19.5)
    static let note = TStyle(face: .body, size: 14, lineHeight: 21.7)
    static let button = TStyle(face: .body, size: 16, weight: 500, lineHeight: 24, tracking: -0.01)
    static let buttonSm = button.with(size: 14.5, lineHeight: 21.75)
    static let tab = TStyle(face: .body, size: 11.5, weight: 700, lineHeight: 17)
    static let chip = TStyle(face: .body, size: 12, weight: 600, lineHeight: 18)
    static let input = TStyle(face: .body, size: 16.5, lineHeight: 24.75)
    /// Number plates: mono, spaced, upper case.
    static let plate = TStyle(face: .mono, size: 11, lineHeight: 16.5, tracking: 0.1)
    /// The web's .serif text: the title face at regular weight ("You've ridden 382 km…").
    static let serif = TStyle(face: .display, size: 21, weight: 400, lineHeight: 28.35, tracking: -0.01)
}

extension View {
    /// Applies a type style with CSS line-height (half the leading above and below every line).
    func tstyle(_ s: TStyle) -> some View { modifier(TStyleMod(s: s)) }
}

struct TStyleMod: ViewModifier {
    let s: TStyle
    @Environment(\.looks) private var looks
    func body(content: Content) -> some View {
        let f = Fonts.uiFont(s, looks: looks)
        let lh = s.lineHeight.map { $0 * f.pointSize / max(1, s.size) } ?? f.lineHeight
        let extra = max(0, lh - f.lineHeight)
        content
            .font(Font(f))
            .tracking(Fonts.tracking(s, looks: looks))
            .lineSpacing(extra)
            .padding(.vertical, s.tight ? 0 : extra / 2)
    }
}
