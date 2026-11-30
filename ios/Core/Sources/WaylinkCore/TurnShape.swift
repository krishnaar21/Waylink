import Foundation

/// Turns for Waylink's own navigation on iPhone. Apple's directions give each step as words ("Turn right onto MG
/// Road") and a line on the map, but no turn type, so the cluster arrow is read from the words first and, when they
/// don't say, from the angle between the road in and the road out.
public enum TurnShape {
    /// Compass bearing from a to b, 0–360°.
    public static func bearing(_ a: (Double, Double), _ b: (Double, Double)) -> Double {
        let r = Double.pi / 180
        let la1 = a.0 * r, la2 = b.0 * r, dl = (b.1 - a.1) * r
        let y = sin(dl) * cos(la2)
        let x = cos(la1) * sin(la2) - sin(la1) * cos(la2) * cos(dl)
        let d = atan2(y, x) / r
        return (d + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Great-circle distance in metres.
    public static func meters(_ a: (Double, Double), _ b: (Double, Double)) -> Double {
        let r = Double.pi / 180
        let dLa = (b.0 - a.0) * r, dLo = (b.1 - a.1) * r
        let h = sin(dLa / 2) * sin(dLa / 2) + cos(a.0 * r) * cos(b.0 * r) * sin(dLo / 2) * sin(dLo / 2)
        return 6_371_000 * 2 * atan2(sqrt(h), sqrt(1 - h))
    }

    /// Signed turn from one bearing to the next: positive is to the right, -180…180.
    public static func delta(_ inB: Double, _ outB: Double) -> Double {
        var d = (outB - inB).truncatingRemainder(dividingBy: 360)
        if d > 180 { d -= 360 }
        if d < -180 { d += 360 }
        return d
    }

    /// The cluster maneuver key and roundabout exit (0 when not a roundabout) for one step.
    public static func maneuver(_ words: String, turn d: Double?) -> (String, Int) {
        let t = words.lowercased()
        let side: String? = t.contains("right") ? "RIGHT" : t.contains("left") ? "LEFT" : d.map { $0 >= 0 ? "RIGHT" : "LEFT" }
        if t.contains("arrive") || t.contains("destination") { return ("DESTINATION_REACHED", 0) }
        if t.contains("roundabout") || t.contains("rotary") || t.contains("traffic circle") {
            return ("ROUNDABOUT_\(side ?? "LEFT")", exitNumber(t) ?? 1)
        }
        if t.contains("u-turn") || t.contains("u turn") || t.contains("make a u") { return ("U_TURN_\(side ?? "RIGHT")", 0) }
        if t.contains("ferry") { return ("FERRY", 0) }
        if t.contains("merge") { return ("MERGE", 0) }
        if let s = side {
            if t.contains("keep") || t.contains("stay") { return ("KEEP_\(s)", 0) }
            if t.contains("fork") { return ("FORK_\(s)", 0) }
            if t.contains("ramp") || t.contains("take exit") || t.contains("take the exit") { return ("RAMP_\(s)", 0) }
            if t.contains("slight") || t.contains("bear") { return ("TURN_SLIGHT_\(s)", 0) }
            if t.contains("sharp") { return ("TURN_SHARP_\(s)", 0) }
            if t.contains("turn") { return ("TURN_\(s)", 0) }
        }
        guard let d else { return ("STRAIGHT", 0) }
        let a = abs(d), s = d >= 0 ? "RIGHT" : "LEFT"
        switch a {
        case ..<20: return ("STRAIGHT", 0)
        case ..<45: return ("TURN_SLIGHT_\(s)", 0)
        case ..<135: return ("TURN_\(s)", 0)
        case ..<170: return ("TURN_SHARP_\(s)", 0)
        default: return ("U_TURN_\(s)", 0)
        }
    }

    /// The street a step goes onto: the words after "onto", "on" or "toward", without a trailing full stop.
    public static func street(_ words: String) -> String {
        for k in [" onto ", " on ", " toward ", " towards "] {
            if let r = words.range(of: k, options: .caseInsensitive) {
                var s = String(words[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                if s.hasSuffix(".") { s.removeLast() }
                return String(s.prefix(31))
            }
        }
        return ""
    }

    private static func exitNumber(_ t: String) -> Int? {
        let words = ["first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7]
        for (w, n) in words where t.contains("\(w) exit") { return n }
        if let r = t.range(of: #"(\d)(st|nd|rd|th) exit"#, options: .regularExpression), let n = Int(t[r].prefix(1)) { return min(max(n, 1), 7) }
        return nil
    }
}
