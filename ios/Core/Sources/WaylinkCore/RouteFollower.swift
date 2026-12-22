import Foundation

/// Places the rider's GPS fixes on a planned route. Shared rules with Android (RouteFollower.kt); change both.
///
/// The first version took the nearest bit of line and never let the distance ridden go down. Before a U-turn the way
/// back runs metres away from the way there, so one ordinary GPS wobble jumped the rider past the turn, and the turn
/// and its distance then froze for the rest of the road (Krishna's ride, 12-22). So now:
///  - a bit of road only counts when it runs the way the rider is heading;
///  - it must be about as far along as the rider can have come since the last fix;
///  - a wrong match can be taken back, as the distance ridden may also go down;
///  - off the line, or riding against it, asks for a new route, and the distance keeps moving until that comes.
public final class RouteFollower {
    public typealias Point = (Double, Double)

    /// [along] is metres from the start; [astray] how far the rider has gone since leaving the line, 0 when on it.
    public struct Place: Equatable, Sendable {
        public let along: Double, astray: Double, reroute: Bool
        public var onRoute: Bool { astray == 0 && !reroute }
    }

    /// The turn to show: its index, how far it is, and what's left of the ride.
    public enum Next: Equatable, Sendable {
        /// [reroute]: the rider left the route. The distances keep counting (back to it) until a new one comes.
        case on(step: Int, stepMeters: Double, totalMeters: Double, reroute: Bool)
        case arrived
    }

    private let pts: [Point]
    private let cum: [Double]
    private let dirs: [Double]
    public let total: Double

    public private(set) var along = 0.0
    /// The way the rider is heading, 0–360 from north; nil until they have moved.
    public private(set) var heading: Double?
    private var headFrom: Point?
    /// The last fix that was on the line.
    private var lastOn: Point?
    private var offLine = 0
    private var against = 0
    private var againstFrom: Point?
    private var farHit: Double?

    private static let back = 60.0, ahead = 150.0, wobble = 12.0

    public init(_ pts: [Point]) {
        self.pts = pts
        var c = [0.0], d: [Double] = []
        for i in pts.indices.dropFirst() {
            c.append(c[i - 1] + TurnShape.meters(pts[i - 1], pts[i]))
            d.append(Self.direction(pts[i - 1], pts[i]))
        }
        cum = c; dirs = d; total = c.last ?? 0
    }

    /// One GPS fix, and the turn that comes next. [turns] is how far along the route each turn is.
    public func next(_ p: Point, accuracy: Double, course: Double? = nil, still: Bool = false, turns: [Double]) -> Next {
        guard pts.count > 1, !turns.isEmpty else { return .arrived }
        let w = update(p, accuracy: accuracy, course: course, still: still)
        let left = max(0, total - w.along)
        if left < 25 && w.onRoute { return .arrived }
        let i = turns.firstIndex { $0 > w.along + 8 } ?? (turns.count - 1)
        return .on(step: i, stepMeters: max(0, turns[i] - w.along) + w.astray, totalMeters: left + w.astray, reroute: w.reroute)
    }

    /// One GPS fix. [course] is the phone's own heading, given only when moving fast enough to trust it; without it the
    /// heading comes from how the fixes move. [still] (stopped at a light) never asks for a new route: GPS drifts then.
    public func update(_ p: Point, accuracy: Double, course: Double? = nil, still: Bool = false) -> Place {
        guard pts.count > 1 else { return Place(along: 0, astray: 0, reroute: false) }
        head(p, accuracy, course)
        let slack = min(max(accuracy * 1.5, 40), 100)
        let moved = lastOn.map { TurnShape.meters($0, p) } ?? 0
        let near = best(p, slack, from: along - Self.back, to: along + Self.ahead + moved * 2, expected: along + moved, pull: 0.05)
        var at = near
        if near == nil {
            // Not where the rider should be: look along the whole route (a long GPS gap, or a shortcut that rejoins it).
            // Believed once two fixes in a row agree (or at once on the first fix).
            let far = best(p, slack, from: 0, to: total, expected: along + moved, pull: 0.002)
            let before = farHit
            farHit = far
            if let far, lastOn == nil || before.map({ abs(far - $0) < 80 }) == true { at = far }
        } else { farHit = nil }

        if let at {
            // A few metres back is GPS wobble, more is real.
            if at > along || along - at >= Self.wobble { along = at }
            lastOn = p; offLine = 0; against = 0; againstFrom = nil; farHit = nil
            return Place(along: along, astray: 0, reroute: false)
        }
        if still { return Place(along: along, astray: 0, reroute: false) }
        if best(p, slack, from: 0, to: total, expected: along, pull: 0, anyWay: true) == nil { offLine += 1; against = 0; againstFrom = nil }
        else { offLine = 0; against += 1; if againstFrom == nil { againstFrom = p } }
        let wrongWay = against >= 5 && againstFrom.map { TurnShape.meters($0, p) >= 40 } == true
        let lost = offLine >= 3 || wrongWay
        return Place(along: along, astray: lost ? max(1, moved) : 0, reroute: lost)
    }

    private func head(_ p: Point, _ accuracy: Double, _ course: Double?) {
        if let course { heading = course; headFrom = p; return }
        guard let from = headFrom else { headFrom = p; return }
        if TurnShape.meters(from, p) >= min(max(accuracy * 3, 24), 60) { heading = Self.direction(from, p); headFrom = p }
    }

    /// How far along the best bit of line is, between [lo] and [hi] metres, within [slack] of p and running the rider's way.
    private func best(_ p: Point, _ slack: Double, from lo: Double, to hi: Double, expected: Double, pull: Double, anyWay: Bool = false) -> Double? {
        var hit: (at: Double, score: Double)?
        for i in dirs.indices {
            if cum[i + 1] < lo { continue }
            if cum[i] > hi { break }
            let len = cum[i + 1] - cum[i]
            if len < 0.01 { continue }
            var cost = 0.0
            if let h = heading, !anyWay {
                let turn = Self.apart(h, dirs[i])
                if turn > 110 { continue }
                cost = max(0, turn - 50) * 0.3
            }
            let (d, t) = Self.project(p, pts[i], pts[i + 1])
            if d > slack { continue }
            let at = cum[i] + t * len
            if at < lo || at > hi { continue }
            let score = d + cost + abs(at - expected) * pull
            if hit == nil || score < hit!.score { hit = (at, score) }
        }
        return hit?.at
    }

    /// The point [m] metres along the route, for the demo ride.
    public func point(at m: Double) -> Point? {
        guard pts.count > 1 else { return pts.first }
        let d = min(max(0, m), total)
        var i = 0
        while i < cum.count - 2 && cum[i + 1] < d { i += 1 }
        let len = cum[i + 1] - cum[i]
        let t = len > 0 ? (d - cum[i]) / len : 0
        return (pts[i].0 + (pts[i + 1].0 - pts[i].0) * t, pts[i].1 + (pts[i + 1].1 - pts[i].1) * t)
    }

    /// Distance from p to the segment a–b in metres, and how far along it (0–1) the closest point is.
    private static func project(_ p: Point, _ a: Point, _ b: Point) -> (Double, Double) {
        let k = cos(a.0 * .pi / 180) * 111_320.0, m = 110_540.0
        let bx = (b.1 - a.1) * k, by = (b.0 - a.0) * m
        let px = (p.1 - a.1) * k, py = (p.0 - a.0) * m
        let len2 = bx * bx + by * by
        let t = len2 > 0 ? min(1, max(0, (px * bx + py * by) / len2)) : 0
        let dx = px - t * bx, dy = py - t * by
        return ((dx * dx + dy * dy).squareRoot(), t)
    }

    /// The compass direction from a to b, 0–360.
    public static func direction(_ a: Point, _ b: Point) -> Double {
        let e = (b.1 - a.1) * cos(a.0 * .pi / 180), n = b.0 - a.0
        return (atan2(e, n) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }

    /// The angle between two directions, 0–180.
    static func apart(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return d > 180 ? 360 - d : d
    }
}
