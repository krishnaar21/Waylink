import Foundation

/// Where each of Apple's direction steps happens on the route.
///
/// Apple's words describe the turn at the END of a step's line: "Turn left onto 7th Cross Road" with 792 m means ride
/// 792 m, then turn left (checked on real Bengaluru routes, see ios/tools/probe_directions.swift). The first step is
/// empty and 0 m long; the last says "Arrive at the destination". Placing a step's words at the START of its line
/// shows each turn one step early, so while riding up to a left the bike already showed the right after it.
public enum AppleSteps {
    /// One step as Apple gives it: its words, length and line (lat, lng).
    public struct In: Sendable {
        public let words: String
        public let meters: Double
        public let line: [(Double, Double)]
        public init(words: String, meters: Double, line: [(Double, Double)]) { self.words = words; self.meters = meters; self.line = line }
    }

    /// A turn on the route: the cluster arrow, its words, how far along the route it is and where.
    public struct Out: Sendable, Equatable {
        public let maneuver: String
        public let exit: Int
        public let say: String
        public let street: String
        public let at: Double
        public let lat: Double, lng: Double
    }

    /// [route] is the whole route's line and [cum] the distance along it at each point, so a turn's distance matches
    /// what the GPS follower measures.
    public static func place(_ steps: [In], route: [(Double, Double)], cum: [Double], leftHand: Bool = true) -> [Out] {
        let total = cum.last ?? steps.reduce(0) { $0 + $1.meters }
        var cursor = 0
        var at = 0.0
        var out: [Out] = []
        /// The nearest route point to p, searching forward from the last match; nil when it isn't near the route.
        func locate(_ p: (Double, Double)) -> Int? {
            guard route.count > 1 else { return nil }
            var best = (d: Double.infinity, i: cursor)
            for i in cursor..<min(route.count, cursor + 4000) {
                let d = TurnShape.meters(route[i], p)
                if d < best.d { best = (d, i) }
                if d < 1 { break }
            }
            return best.d < 60 ? best.i : nil
        }
        for (k, st) in steps.enumerated() {
            if let s0 = st.line.first, let i = locate(s0) { cursor = i; at = cum[i] }
            var end = at + st.meters
            if let e = st.line.last, let i = locate(e) { end = max(at, cum[i]) }
            let words = st.words.trimmingCharacters(in: .whitespaces)
            defer { at = end }
            guard !words.isEmpty, let point = st.line.last else { continue }
            // The angle where this line meets the next one: the road in, then the road out.
            var turn: Double? = nil
            if k + 1 < steps.count, let a = reach(st.line, 25, fromEnd: true), let b = st.line.last,
               let s1 = steps[k + 1].line.first, let o = reach(steps[k + 1].line, 25, fromEnd: false),
               TurnShape.meters(a, b) > 3, TurnShape.meters(s1, o) > 3 {
                turn = TurnShape.delta(TurnShape.bearing(a, b), TurnShape.bearing(s1, o))
            }
            let (man, exit) = TurnShape.maneuver(words, turn: turn, leftHand: leftHand)
            out.append(Out(maneuver: man, exit: exit, say: words, street: TurnShape.street(words), at: min(end, total), lat: point.0, lng: point.1))
        }
        return out
    }

    /// A point about [m] metres from the start of [line] (or its end when [fromEnd]), for a steady bearing.
    static func reach(_ line: [(Double, Double)], _ m: Double, fromEnd: Bool) -> (Double, Double)? {
        let l = fromEnd ? Array(line.reversed()) : line
        guard let first = l.first else { return nil }
        for p in l.dropFirst() where TurnShape.meters(first, p) >= m { return p }
        return l.count > 1 ? l.last : nil
    }
}
