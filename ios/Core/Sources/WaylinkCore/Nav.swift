import Foundation

/// A turn the cluster can show. Mirrors MANEUVERS in web-v0/js/protocol.js (op is the cluster's code).
public struct Maneuver: Sendable, Hashable { public let key: String; public let op: Int; public let label, glyph: String }

public enum Maneuvers {
    public static let ALL: [Maneuver] = [
        .init(key: "STRAIGHT", op: 71, label: "Continue straight", glyph: "straight"),
        .init(key: "TURN_LEFT", op: 73, label: "Turn left", glyph: "left"),
        .init(key: "TURN_RIGHT", op: 74, label: "Turn right", glyph: "right"),
        .init(key: "TURN_SLIGHT_LEFT", op: 67, label: "Slight left", glyph: "slight-left"),
        .init(key: "TURN_SLIGHT_RIGHT", op: 68, label: "Slight right", glyph: "slight-right"),
        .init(key: "TURN_SHARP_LEFT", op: 69, label: "Sharp left", glyph: "sharp-left"),
        .init(key: "TURN_SHARP_RIGHT", op: 70, label: "Sharp right", glyph: "sharp-right"),
        .init(key: "KEEP_LEFT", op: 90, label: "Keep left", glyph: "keep-left"),
        .init(key: "KEEP_RIGHT", op: 88, label: "Keep right", glyph: "keep-right"),
        .init(key: "FORK_LEFT", op: 81, label: "Fork left", glyph: "fork-left"),
        .init(key: "FORK_RIGHT", op: 82, label: "Fork right", glyph: "fork-right"),
        .init(key: "RAMP_LEFT", op: 75, label: "Ramp left", glyph: "ramp-left"),
        .init(key: "RAMP_RIGHT", op: 76, label: "Ramp right", glyph: "ramp-right"),
        .init(key: "MERGE", op: 86, label: "Merge", glyph: "merge"),
        .init(key: "ROUNDABOUT_LEFT", op: 85, label: "Roundabout left", glyph: "roundabout-left"),
        .init(key: "ROUNDABOUT_RIGHT", op: 78, label: "Roundabout right", glyph: "roundabout-right"),
        .init(key: "U_TURN_LEFT", op: 79, label: "U-turn left", glyph: "uturn-left"),
        .init(key: "U_TURN_RIGHT", op: 80, label: "U-turn right", glyph: "uturn-right"),
        .init(key: "DESTINATION_REACHED", op: 72, label: "Destination", glyph: "destination"),
        .init(key: "FERRY", op: 89, label: "Ferry", glyph: "ferry"),
        .init(key: "FERRY_TRAIN", op: 84, label: "Ferry train", glyph: "train"),
        .init(key: "WRONG_WAY", op: 66, label: "Wrong way", glyph: "wrong-way"),
    ]
    public static func of(_ key: String?) -> Maneuver { ALL.first { $0.key == key } ?? ALL[0] }

    /// The groups on the "Test one turn" sheet.
    public static let GROUPS: [(String, [String])] = [
        ("Turns", ["TURN_LEFT", "TURN_RIGHT", "TURN_SLIGHT_LEFT", "TURN_SLIGHT_RIGHT", "TURN_SHARP_LEFT", "TURN_SHARP_RIGHT"]),
        ("Lanes", ["KEEP_LEFT", "KEEP_RIGHT", "FORK_LEFT", "FORK_RIGHT", "RAMP_LEFT", "RAMP_RIGHT", "MERGE"]),
        ("Roundabouts & U-turns", ["ROUNDABOUT_LEFT", "ROUNDABOUT_RIGHT", "U_TURN_LEFT", "U_TURN_RIGHT"]),
        ("Other", ["STRAIGHT", "DESTINATION_REACHED", "FERRY", "FERRY_TRAIN", "WRONG_WAY"]),
    ]
}

public struct RouteStep: Sendable, Hashable {
    public let maneuver: String; public let m: Double; public let street, say: String; public let exit: Int
    public init(_ maneuver: String, _ m: Double, _ street: String, _ say: String, _ exit: Int = 0) { self.maneuver = maneuver; self.m = m; self.street = street; self.say = say; self.exit = exit }
}

/// The sample ride used to rehearse turns. Mirrors REHEARSAL in web-v0/js/views.js.
public enum Rehearsal {
    public static let NAME = "Bengaluru → Nandi Hills"
    public static let STEPS: [RouteStep] = [
        RouteStep("STRAIGHT", 1400, "Ballari Road", "Continue on Ballari Road"),
        RouteStep("KEEP_LEFT", 800, "Hebbal Flyover", "Keep left onto Hebbal Flyover"),
        RouteStep("MERGE", 600, "NH 44", "Merge onto NH 44"),
        RouteStep("KEEP_RIGHT", 14200, "NH 44", "Keep right to stay on NH 44"),
        RouteStep("TURN_LEFT", 9600, "Devanahalli", "Turn left after Devanahalli"),
        RouteStep("ROUNDABOUT_RIGHT", 3400, "Karahalli Cross", "At Karahalli Cross, take the 2nd exit", 2),
        RouteStep("TURN_SLIGHT_RIGHT", 4800, "Nandi Hills Road", "Slight right onto Nandi Hills Road"),
        RouteStep("TURN_SHARP_LEFT", 1200, "Ghat Road", "Sharp left up the ghat road"),
        RouteStep("DESTINATION_REACHED", 300, "Nandi Hills", "Arrive at Nandi Hills"),
    ]
    public static var totalMeters: Double { STEPS.sumOf(\.m) }
}

/// A distance as the cluster shows it: "340" m (to 10 m) or "1.4" km (whole km from 10 km).
public func distText(_ m: Double, _ f: Fmt = Fmt()) -> (String, String) {
    m < 1000 ? (f.num(max(0, Double((m / 10).roundL) * 10)), "m") : (f.num(m / 1000, m < 10000 ? 1 : 0), "km")
}
