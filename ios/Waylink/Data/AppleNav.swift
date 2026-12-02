import CoreLocation
import MapKit
import WaylinkCore

/// Waylink's own turn-by-turn on iPhone. iOS doesn't let one app read another's turns, so instead of following Google
/// Maps, Waylink asks Apple Maps for the route (free, no key), follows the rider's GPS along it and sends each turn to
/// the cluster, rerouting when the rider leaves the line.
@MainActor
final class AppleNav {
    struct Step { let maneuver: String; let exit: Int; let say: String; let street: String; let at: Double; var lat = 0.0, lng = 0.0 }

    enum Progress { case on(step: Int, stepMeters: Double, totalMeters: Double), off, arrived }

    let dest: CLLocationCoordinate2D
    let name: String
    private(set) var steps: [Step] = []
    private(set) var total: Double = 0
    private(set) var seconds: Double = 0
    private var pts: [(Double, Double)] = []
    private var cum: [Double] = []
    private var seg = 0
    private var along: Double = 0
    private var offCount = 0

    private init(dest: CLLocationCoordinate2D, name: String) { self.dest = dest; self.name = name }

    /// Finds a place by name near [near] with Apple's search; nil when nothing matches.
    static func find(_ query: String, near: CLLocationCoordinate2D?) async -> (CLLocationCoordinate2D, String)? {
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = query
        if let near { r.region = MKCoordinateRegion(center: near, latitudinalMeters: 60_000, longitudinalMeters: 60_000) }
        guard let res = try? await MKLocalSearch(request: r).start(), let item = res.mapItems.first else { return nil }
        return (item.placemark.coordinate, item.name ?? query)
    }

    /// Riding routes from where the phone is to [dest], quickest first: Apple's pick and up to two others, timed for
    /// leaving now so traffic counts where Apple has it.
    static func plan(to dest: CLLocationCoordinate2D, name: String, leftHand: Bool = true) async throws -> [AppleNav] {
        let req = MKDirections.Request()
        req.source = MKMapItem.forCurrentLocation()
        req.destination = MKMapItem(placemark: MKPlacemark(coordinate: dest))
        req.transportType = .automobile
        req.requestsAlternateRoutes = true
        req.departureDate = Date()
        let res = try await MKDirections(request: req).calculate()
        guard !res.routes.isEmpty else { throw CocoaError(.featureUnsupported) }
        return res.routes.prefix(3).map { r in
            let n = AppleNav(dest: dest, name: name)
            n.leftHand = leftHand
            n.build(r)
            return n
        }.sorted { $0.seconds < $1.seconds }
    }

    /// The road the route mostly takes, as Apple names it ("NH 65").
    private(set) var via = ""
    private var leftHand = true

    private func coords(_ pl: MKPolyline) -> [(Double, Double)] {
        var c = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: pl.pointCount)
        pl.getCoordinates(&c, range: NSRange(location: 0, length: pl.pointCount))
        return c.map { ($0.latitude, $0.longitude) }
    }

    /// A point about [m] metres from the start of [line] (or its end when [fromEnd]), for a steady bearing.
    private func reach(_ line: [(Double, Double)], _ m: Double, fromEnd: Bool) -> (Double, Double)? {
        let l = fromEnd ? Array(line.reversed()) : line
        guard let first = l.first else { return nil }
        for p in l.dropFirst() where TurnShape.meters(first, p) >= m { return p }
        return l.count > 1 ? l.last : nil
    }

    private func build(_ route: MKRoute) {
        pts = coords(route.polyline)
        cum = [0]
        for i in 1..<max(1, pts.count) { cum.append(cum[i - 1] + TurnShape.meters(pts[i - 1], pts[i])) }
        total = cum.last ?? route.distance
        seconds = route.expectedTravelTime
        via = route.name
        var at = 0.0
        var cursor = 0
        var prevLine: [(Double, Double)] = []
        var out: [Step] = []
        for st in route.steps {
            let line = coords(st.polyline)
            let words = st.instructions.trimmingCharacters(in: .whitespaces)
            // Where this step starts on the whole route's line, searching forward, so distances match the GPS.
            if let s0 = line.first, pts.count > 1 {
                var best = (d: Double.infinity, i: cursor)
                for i in cursor..<min(pts.count, cursor + 4000) {
                    let d = TurnShape.meters(pts[i], s0)
                    if d < best.d { best = (d, i) }
                    if d < 1 { break }
                }
                if best.d < 60 { cursor = best.i; at = cum[best.i] }
            }
            if !words.isEmpty, !prevLine.isEmpty, let a = reach(prevLine, 25, fromEnd: true), let b = prevLine.last, let o = reach(line, 25, fromEnd: false), let s0 = line.first {
                let d = TurnShape.delta(TurnShape.bearing(a, b), TurnShape.bearing(s0, o))
                let (man, exit) = TurnShape.maneuver(words, turn: d, leftHand: leftHand)
                out.append(Step(maneuver: man, exit: exit, say: words, street: TurnShape.street(words), at: min(at, total), lat: s0.0, lng: s0.1))
            }
            at += st.distance
            prevLine = line
        }
        if out.last?.maneuver != "DESTINATION_REACHED" {
            out.append(Step(maneuver: "DESTINATION_REACHED", exit: 0, say: "Arrive at \(name)", street: "", at: total, lat: dest.latitude, lng: dest.longitude))
        }
        steps = out
    }

    /// Where the rider is on the route. Off the line for four fixes in a row (about 50 m away) asks for a new route.
    func update(_ p: (Double, Double), accuracy: Double) -> Progress {
        guard pts.count > 1 else { return .arrived }
        var best = (d: Double.infinity, i: seg, along: along)
        let lo = max(0, seg - 4), hi = min(pts.count - 2, seg + 80)
        for i in lo...hi {
            let (d, t) = project(p, pts[i], pts[i + 1])
            if d < best.d { best = (d, i, cum[i] + t * (cum[i + 1] - cum[i])) }
        }
        let slack = max(50, min(accuracy, 100))
        if best.d > slack {
            offCount += 1
            if offCount >= 4 { offCount = 0; return .off }
        } else {
            offCount = 0
            seg = best.i
            along = max(along, best.along)
        }
        let left = max(0, total - along)
        if left < 25 { return .arrived }
        let i = steps.firstIndex { $0.at > along + 8 } ?? (steps.count - 1)
        return .on(step: i, stepMeters: max(0, steps[i].at - along), totalMeters: left)
    }

    /// How far along the route the rider is, in metres.
    var progress: Double { along }

    /// The point [m] metres along the route, for the demo ride.
    func point(at m: Double) -> (Double, Double)? {
        guard pts.count > 1 else { return pts.first }
        let d = min(max(0, m), total)
        var i = 0
        while i < cum.count - 2 && cum[i + 1] < d { i += 1 }
        let seg = cum[i + 1] - cum[i]
        let t = seg > 0 ? (d - cum[i]) / seg : 0
        return (pts[i].0 + (pts[i + 1].0 - pts[i].0) * t, pts[i].1 + (pts[i + 1].1 - pts[i].1) * t)
    }

    /// Distance from p to the segment a–b in metres, and how far along it (0–1) the closest point is.
    private func project(_ p: (Double, Double), _ a: (Double, Double), _ b: (Double, Double)) -> (Double, Double) {
        let k = cos(a.0 * .pi / 180) * 111_320.0, m = 110_540.0
        let ax = 0.0, ay = 0.0
        let bx = (b.1 - a.1) * k, by = (b.0 - a.0) * m
        let px = (p.1 - a.1) * k, py = (p.0 - a.0) * m
        let len2 = bx * bx + by * by
        let t = len2 > 0 ? min(1, max(0, ((px - ax) * bx + (py - ay) * by) / len2)) : 0
        let dx = px - t * bx, dy = py - t * by
        return ((dx * dx + dy * dy).squareRoot(), t)
    }
}
