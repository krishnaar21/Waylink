import SwiftUI
import UIKit
import WaylinkCore

/// The classic app's colour slots filled with the system's own grouped colours, so shared sheets sit naturally
/// on system backgrounds. Only the accent is the rider's own.
enum NativePalette {
    static func colors(accent: String, dark: Bool) -> WColors {
        let a = Accent.of(accent)
        func ui(_ c: UIColor) -> Color { Color(uiColor: c) }
        let green = ui(.systemGreen), orange = ui(.systemOrange), red = ui(.systemRed)
        let (ac, on): (Color, Color) = dark ? a.night : (a.light, .white)
        return WColors(
            dark: dark,
            // Cards in shared sheets are frosted layers on the sheet's glass, not solid grey slabs.
            bg: GK.base(dark), card: Color.white.opacity(dark ? 0.08 : 0.62),
            sheet: GK.base(dark).opacity(0.6), raised: Color.white.opacity(dark ? 0.13 : 0.85),
            ink: ui(.label), ink2: ui(.label).opacity(0.8), ink3: ui(.secondaryLabel), ink4: ui(.tertiaryLabel),
            line: ui(.separator), segOff: Color.primary.opacity(0.08),
            sage: green, sageInk: green, amber: orange, red: red,
            tintSage: green.opacity(0.16), tintAmber: orange.opacity(0.16), tintRed: red.opacity(0.14),
            heroOk: [green.opacity(0.18), green.opacity(0.05)], heroSoon: [orange.opacity(0.2), orange.opacity(0.05)],
            heroBad: [red.opacity(0.18), red.opacity(0.05)], heroOff: [ui(.tertiarySystemFill), ui(.quaternarySystemFill)],
            accent: ac, onAccent: on, backdrop: Color.black.opacity(0.35))
    }
}

/// SF Symbols for the app's icon names. Anything not listed falls back to the classic line icon.
enum Sym {
    static let map: [String: String] = [
        "today": "sun.max", "route": "map", "trips": "road.lanes", "alerts": "bell", "settings": "gearshape",
        "logbookIc": "book.closed", "chev": "chevron.right", "edit": "pencil", "plus": "plus", "check": "checkmark", "x": "xmark",
        "fuel": "fuelpump", "chain": "link", "brake": "circle.circle", "drop": "drop", "gauge": "gauge.with.needle", "wind": "wind",
        "wrench": "wrench.and.screwdriver", "folder": "folder", "sos": "sos", "phone": "phone", "missed": "phone.arrow.down.left",
        "chat": "message", "lock": "lock", "phoneDev": "iphone", "bt": "dot.radiowaves.left.and.right", "btSearch": "dot.radiowaves.left.and.right",
        "btOn": "dot.radiowaves.left.and.right", "play": "play.fill", "stop": "stop.fill", "pin": "mappin", "map": "map",
        "down": "square.and.arrow.down", "up": "square.and.arrow.up", "copy": "doc.on.doc", "trash": "trash", "cal": "calendar",
        "user": "person", "userEdit": "person.crop.circle", "heart": "heart", "love": "heart.fill", "doc": "doc.text",
        "palette": "paintpalette", "code": "chevron.left.forwardslash.chevron.right", "list": "list.bullet", "hand": "hand.tap",
        "bolt": "bolt", "speed": "speedometer", "bike": "motorcycle", "battery": "battery.75percent", "eye": "eye",
        "garage": "door.garage.closed", "swap": "arrow.left.arrow.right", "image": "photo", "camera": "camera", "mail": "envelope",
        "idcard": "person.text.rectangle", "home": "house", "nav": "location.north.line", "timer": "timer", "info": "info.circle",
        "alert": "exclamationmark.triangle", "sparkles": "sparkles", "ok": "checkmark.circle", "parking": "parkingsign",
        "siren": "light.beacon.max", "hospital": "cross.case", "ambulance": "cross", "shield": "checkmark.shield", "badge": "rosette",
        "wallet": "wallet.bifold", "rupee": "indianrupeesign", "flag": "flag", "more": "ellipsis", "profile": "person.crop.circle",
        "signal": "cellularbars", "bell": "bell", "layers": "square.3.layers.3d", "thermo": "thermometer.medium", "clock": "clock",
        "flask": "flask", "grid": "desktopcomputer", "images": "photo.on.rectangle", "volume": "speaker.wave.2",
        "refresh": "arrow.clockwise", "tea": "cup.and.saucer", "coffee": "mug", "progress": "point.topleft.down.to.point.bottomright.curvepath",
        "globe": "globe", "font": "textformat", "spec": "list.clipboard", "tire": "circle.dashed", "btMsgs": "waveform",
        "protocol": "chevron.left.forwardslash.chevron.right", "waCall": "phone.bubble", "turnRight": "arrow.turn.up.right",
        "turnLeft": "arrow.turn.up.left", "turnU": "arrow.uturn.down", "straight": "arrow.up", "bearRight": "arrow.up.right",
        "pinSimple": "mappin", "curvy": "point.topleft.down.to.point.bottomright.curvepath", "signpost": "signpost.right",
        "compass": "safari", "navArrow": "location.fill", "routeIc": "map", "updown": "chevron.up.chevron.down",
        "wxSun": "sun.max", "wxPart": "cloud.sun", "wxCloud": "cloud", "wxFog": "cloud.fog", "wxDrizzle": "cloud.drizzle",
        "wxRain": "cloud.rain", "wxStorm": "cloud.bolt.rain", "wxSnow": "cloud.snow", "wxMoon": "moon", "wxPartNight": "cloud.moon",
        "drops": "drop.triangle",
    ]
    static func of(_ key: String) -> String? { map[key] }
}

/// An SF Symbol for an app icon name (classic line icon when there's no match), sized with Dynamic Type.
struct SymbolIcon: View {
    let key: String
    var color: Color? = nil
    init(_ key: String, color: Color? = nil) { self.key = key; self.color = color }
    var body: some View {
        if let s = Sym.of(key) {
            Image(systemName: s).foregroundStyle(color ?? .primary).accessibilityHidden(true)
        } else {
            Ic(key, size: 20, tint: color ?? Color(uiColor: .label))
        }
    }
}

/// The rounded square icon on a row: the glowing glass-kit icon.
struct RowIcon: View {
    let key: String
    var tint: Color = .accentColor
    var body: some View { GIcon(key: key, tint: tint) }
}

/// A row with a coloured icon, title, optional subtitle and trailing value: the glass-kit row.
struct NavRow: View {
    let title: String
    var sub: String? = nil
    let icon: String
    var tint: Color = .accentColor
    var value: String? = nil
    var destructive = false
    let action: () -> Void
    var body: some View { GRow(title: title, sub: sub, icon: icon, tint: tint, value: value, destructive: destructive, action: action) }
}

/// A toggle row with a coloured icon and the glass switch.
struct ToggleRow: View {
    let title: String
    var sub: String? = nil
    let icon: String
    var tint: Color = .accentColor
    let on: Bool
    let toggle: () -> Void
    var body: some View { GToggleRow(title: title, sub: sub, icon: icon, tint: tint, on: on, toggle: toggle) }
}

/// A big rounded number with a small unit, for readings.
struct Metric: View {
    let value: String
    var unit: String = ""
    var style: Font.TextStyle = .title
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value).font(.system(style, design: .rounded, weight: .semibold)).monospacedDigit()
                .contentTransition(.numericText())
            if !unit.isEmpty { Text(unit).font(.subheadline).foregroundStyle(.secondary) }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// A content card: a Liquid Glass panel over the backdrop.
struct CardBG: ViewModifier {
    var radius: CGFloat = 26
    var tint: Color? = nil
    func body(content: Content) -> some View {
        content.glassEffect(tint.map { Glass.regular.tint($0.opacity(0.22)) } ?? .regular, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}
extension View {
    func card27(_ radius: CGFloat = 26, tint: Color? = nil) -> some View { modifier(CardBG(radius: radius, tint: tint)) }
}

/// Status colours for service and fuel.
extension Due {
    var color: Color { switch self { case .OVERDUE: .red; case .SOON: .orange; case .OK: .green } }
    var label: String { switch self { case .OVERDUE: "Overdue"; case .SOON: "Due soon"; case .OK: "On track" } }
}

/// Section headers in the large, bold style of iOS 26 lists.
struct Header27: View {
    let text: String
    var trailing: AnyView? = nil
    init(_ text: String, trailing: AnyView? = nil) { self.text = text; self.trailing = trailing }
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.title3.weight(.bold)).foregroundStyle(.primary).textCase(nil)
            Spacer()
            if let trailing { trailing.font(.subheadline) }
        }
        .accessibilityAddTraits(.isHeader)
    }
}
