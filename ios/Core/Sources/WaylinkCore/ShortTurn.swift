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

    private static func drop(_ s: String, prefixes: [String]) -> String {
        for p in prefixes where s.lowercased().hasPrefix(p.lowercased()) { return String(s.dropFirst(p.count)) }
        return s
    }
}
