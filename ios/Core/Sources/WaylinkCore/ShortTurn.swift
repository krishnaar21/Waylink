import Foundation

/// A turn said in as few words as a rider can take in at a glance: a short grey lead ("Exit 3 onto", "Turn left onto")
/// and the one name that matters, shortened ("Gowrelly Pratap Singaram Rd"). Apple's full words stay for VoiceOver.
public enum ShortTurn {
    public struct Parts: Equatable, Sendable {
        public let lead: String
        public let name: String
        public var plain: String { name.isEmpty ? lead : "\(lead) \(name)" }
    }

    public static func parts(_ say: String, maneuver: String, exit: Int = 0) -> Parts {
        let words = say.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "."))
        if maneuver == "DESTINATION_REACHED" {
            let name = drop(words, prefixes: ["Arrive at ", "Arrive ", "The destination is "])
            return Parts(lead: "Arrive at", name: name == words ? shorten(words) : shorten(name))
        }
        let m = Maneuvers.of(maneuver)
        var action = m.label
        if maneuver.hasPrefix("ROUNDABOUT") { action = exit > 0 ? "Exit \(exit)" : "Roundabout" }
        if maneuver == "STRAIGHT" { action = "Straight" }
        // The road you turn onto matters most; failing that, where you're heading; failing that, the landmark you turn at.
        for (k, link) in [(" onto ", "onto"), (" toward ", "to"), (" towards ", "to"), (" on ", "on"), (" at ", "at")] {
            if let r = words.range(of: k, options: [.caseInsensitive, .backwards]) {
                var name = String(words[r.upperBound...]).trimmingCharacters(in: .whitespaces)
                if k == " at ", name.lowercased().hasPrefix("the ") { continue } // "at the traffic circle"
                name = shorten(drop(name, prefixes: ["the "]))
                if !name.isEmpty { return Parts(lead: "\(action) \(link)", name: name) }
            }
        }
        return Parts(lead: action, name: "")
    }

    /// Long road words to their usual short forms.
    public static func shorten(_ s: String) -> String {
        let swaps: [(String, String)] = [
            ("National Highway", "NH"), ("State Highway", "SH"), ("Outer Ring Road", "ORR"), ("Inner Ring Road", "IRR"),
            ("Service Road", "Service Rd"), ("Highway", "Hwy"), ("Road", "Rd"), ("Street", "St"), ("Avenue", "Ave"),
            ("Expressway", "Expy"), ("Junction", "Jn"),
        ]
        var out = s
        for (a, b) in swaps {
            out = out.replacingOccurrences(of: "\\b\(a)\\b", with: b, options: [.regularExpression, .caseInsensitive])
        }
        return out.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }

    /// What to do right now, for the half of the turn card that usually shows arrival and distance. Only when the
    /// turn is close and needs care: a roundabout, a lane choice, a ramp, a merge, a U-turn, or the finish (from
    /// 400 m), any other turn from 150 m. nil means show the usual figures.
    public static func attention(maneuver: String, exit: Int, name: String, meters: Double, say: String = "") -> Parts? {
        let side = maneuver == "STRAIGHT" ? "" : maneuver.hasSuffix("LEFT") ? "left" : maneuver.hasSuffix("RIGHT") ? "right" : ""
        let on = name.isEmpty ? "" : name
        // Up the flyover or along the road beneath it: Apple has no flag for this, but its words and the road names
        // usually say so ("Keep right to take the flyover", "Continue onto Mehdipatnam Flyover", "... Service Road").
        let lane = ["KEEP_LEFT", "KEEP_RIGHT", "FORK_LEFT", "FORK_RIGHT", "RAMP_LEFT", "RAMP_RIGHT", "STRAIGHT", "MERGE"].contains(maneuver)
        if lane, meters < 400, let f = flyover(say, side: side) { return f }
        switch maneuver {
        case "ROUNDABOUT_LEFT", "ROUNDABOUT_RIGHT":
            guard meters < 400 else { return nil }
            return exit > 0 ? Parts(lead: "Take exit \(exit)", name: on.isEmpty ? "Count the exits as you go round" : "for \(on)")
                            : Parts(lead: "Roundabout ahead", name: on.isEmpty ? "Slow down and give way" : "for \(on)")
        case "KEEP_LEFT", "KEEP_RIGHT", "FORK_LEFT", "FORK_RIGHT":
            guard meters < 400 else { return nil }
            return Parts(lead: "Keep \(side)", name: on.isEmpty ? "Move into the \(side) lane" : "for \(on)")
        case "RAMP_LEFT", "RAMP_RIGHT":
            guard meters < 400 else { return nil }
            return Parts(lead: "Exit on the \(side)", name: on.isEmpty ? "Move into the \(side) lane" : "for \(on)")
        case "MERGE":
            guard meters < 400 else { return nil }
            return Parts(lead: "Merge ahead", name: "Check your mirrors")
        case "U_TURN_LEFT", "U_TURN_RIGHT":
            guard meters < 400 else { return nil }
            return Parts(lead: "U-turn ahead", name: "Slow down")
        case "DESTINATION_REACHED":
            guard meters < 400 else { return nil }
            return Parts(lead: "Almost there", name: on.isEmpty ? "Your stop is ahead" : on)
        case "STRAIGHT": return nil
        default:
            guard meters < 150, !side.isEmpty else { return nil }
            return Parts(lead: "Turn \(side) now", name: on.isEmpty ? "" : "onto \(on)")
        }
    }

    /// "Take the flyover" or "Stay below" when the words name a flyover or the service road under one.
    public static func flyover(_ say: String, side: String) -> Parts? {
        let t = say.lowercased()
        let keep = side.isEmpty ? "" : "Keep \(side) "
        if ["service road", "service rd", "underpass", "below the flyover", "under the flyover"].contains(where: { t.contains($0) }) {
            return Parts(lead: "Stay below", name: side.isEmpty ? "Use the service road, not the flyover" : "\(keep)for the service road")
        }
        if ["flyover", "overpass", "elevated", "skyway", "fly over"].contains(where: { t.contains($0) }) {
            return Parts(lead: "Take the flyover", name: side.isEmpty ? "Stay in the lane going up" : "\(keep)to go up")
        }
        return nil
    }

    private static func drop(_ s: String, prefixes: [String]) -> String {
        for p in prefixes where s.lowercased().hasPrefix(p.lowercased()) { return String(s.dropFirst(p.count)) }
        return s
    }
}
