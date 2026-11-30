import Foundation

/// What the phone's platform can do. Every screen asks here instead of assuming, so the same UI hides or swaps
/// the parts iOS doesn't allow (the Android core's Caps.IOS).
public struct Caps: Sendable {
    /// Read another navigation app's turn notifications. iOS: never.
    public var readNavApps: Bool
    /// Talk to the bike over Bluetooth LE.
    public var bluetooth: Bool
    /// Change the home screen icon from inside the app.
    public var appIcons: Bool
    /// See who is calling (iOS keeps caller names from apps).
    public var callerNames: Bool
    /// Read WhatsApp and text notifications.
    public var readMessages: Bool
    public static let IOS = Caps(readNavApps: false, bluetooth: true, appIcons: true, callerNames: false, readMessages: false)
}

public enum Platform { nonisolated(unsafe) public static var caps: Caps = .IOS }

/// A navigation app Waylink can follow. On iPhone only "waylink" (rehearse, test a turn) is available.
public struct NavSource: Sendable, Hashable {
    public let key, name: String
    public let note: String
    public let readsNotifications: Bool
    public static let ALL: [NavSource] = [
        .init(key: "gmaps", name: "Google Maps", note: "Turn alerts while Maps navigates", readsNotifications: true),
        .init(key: "waze", name: "Waze", note: "Turn alerts while Waze navigates", readsNotifications: true),
        .init(key: "osmand", name: "OsmAnd", note: "Offline maps, turn alerts while it guides", readsNotifications: true),
        .init(key: "organic", name: "Organic Maps", note: "Offline maps, turn alerts while it guides", readsNotifications: true),
        .init(key: "waylink", name: "Waylink only", note: "Rehearse and test turns, no other app", readsNotifications: false),
    ]
    public static func of(_ key: String?) -> NavSource { ALL.first { $0.key == key } ?? ALL[0] }
    public static func available(_ caps: Caps = Platform.caps) -> [NavSource] { ALL.filter { caps.readNavApps || !$0.readsNotifications } }
}

/// One live turn (from Waylink's own route on iPhone).
public struct LiveTurn: Sendable, Hashable {
    public var maneuver: String
    public var stepMeters: Double
    public var street, say: String
    public var exit: Int = 0
    public var totalMeters: Double? = nil
    public var etaMin: Int? = nil
    public init(maneuver: String, stepMeters: Double, street: String, say: String, exit: Int = 0, totalMeters: Double? = nil, etaMin: Int? = nil) {
        self.maneuver = maneuver; self.stepMeters = stepMeters; self.street = street; self.say = say; self.exit = exit; self.totalMeters = totalMeters; self.etaMin = etaMin
    }
}

/// The speed alert: off at 0, else the limit in km/h, between 30 and 200.
public enum SpeedAlert {
    public static let PRESETS = [0, 60, 80, 100, 120]
    public static func clamp(_ k: Int) -> Int { k <= 0 ? 0 : k.clamped(30, 200) }
    /// Over the limit by more than a little, so GPS jitter at the limit stays quiet.
    public static func over(_ speed: Int, _ limit: Int) -> Bool { limit > 0 && speed >= limit + 2 }
    /// Back under, with room, before it can sound again.
    public static func under(_ speed: Int, _ limit: Int) -> Bool { speed <= limit - 3 }
}

/// A spot read from what a rider pastes: plain coordinates, a geo: link, or a maps link that carries them.
public enum GeoLink {
    static let N = "(-?\\d{1,3}(?:\\.\\d+)?)"
    static let PATTERNS = [
        "^\\s*\(N)\\s*[, ]\\s*\(N)\\s*$",
        "!3d\(N)!4d\(N)",
        "[?&](?:q|query|ll|destination|daddr|center|sll)=(?:loc:)?\(N)(?:,|%2C|\\+|%20)+\(N)",
        "^geo:\(N),\(N)",
        "[#&?]map=\\d+/\(N)/\(N)",
        "@\(N),\(N)",
    ]
    public static func parse(_ text: String?) -> (Double, Double)? {
        let t = (text ?? "").trimmed
        if t.isEmpty || t.count > 2000 { return nil }
        for (i, p) in PATTERNS.enumerated() {
            guard let g = t.groups(p, i == 2 || i == 3 ? [.caseInsensitive] : []), let la = Double(g[1]), let ln = Double(g[2]) else { continue }
            if !(-90...90).contains(la) || !(-180...180).contains(ln) || (la == 0 && ln == 0) { return nil }
            return (la, ln)
        }
        return nil
    }
    public static func isLink(_ text: String?) -> Bool { let t = (text ?? "").trimmed.lowercased(); return t.hasPrefix("http") || t.hasPrefix("geo:") }
    public static func isShortLink(_ text: String?) -> Bool { (text ?? "").trimmed.matches("^https?://(maps\\.app\\.goo\\.gl|goo\\.gl/maps|g\\.co/kgs)/", [.caseInsensitive]) }
}
