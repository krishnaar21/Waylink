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

    private func build(_ route: MKRoute) {
        pts = coords(route.polyline)
        cum = [0]
        for i in 1..<max(1, pts.count) { cum.append(cum[i - 1] + TurnShape.meters(pts[i - 1], pts[i])) }
        total = cum.last ?? route.distance
        seconds = route.expectedTravelTime
        via = route.name
        // Apple's words are the turn at the END of each step's line (AppleSteps explains).
        let placed = AppleSteps.place(route.steps.map { AppleSteps.In(words: $0.instructions, meters: $0.distance, line: coords($0.polyline)) },
                                      route: pts, cum: cum, leftHand: leftHand)
        var out = placed.map { Step(maneuver: $0.maneuver, exit: $0.exit, say: $0.say, street: $0.street, at: $0.at, lat: $0.lat, lng: $0.lng) }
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
