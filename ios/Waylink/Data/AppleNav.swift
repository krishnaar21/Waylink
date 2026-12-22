import CoreLocation
import MapKit
import WaylinkCore

/// Waylink's own turn-by-turn on iPhone. iOS doesn't let one app read another's turns, so instead of following Google
/// Maps, Waylink asks Apple Maps for the route (free, no key), follows the rider's GPS along it and sends each turn to
/// the cluster, rerouting when the rider leaves the line.
@MainActor
final class AppleNav {
    struct Step { let maneuver: String; let exit: Int; let say: String; let street: String; let at: Double; var lat = 0.0, lng = 0.0 }

    let dest: CLLocationCoordinate2D
    let name: String
    private(set) var steps: [Step] = []
    private(set) var total: Double = 0
    private(set) var seconds: Double = 0
    private var follower = RouteFollower([])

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
    /// [from] is the ride's latest fix; without it Apple finds the phone itself, which is slower with the phone locked.
    static func plan(to dest: CLLocationCoordinate2D, name: String, leftHand: Bool = true, from: CLLocationCoordinate2D? = nil) async throws -> [AppleNav] {
        let req = MKDirections.Request()
        req.source = from.map { MKMapItem(placemark: MKPlacemark(coordinate: $0)) } ?? MKMapItem.forCurrentLocation()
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
        let pts = coords(route.polyline)
        var cum = [0.0]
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
        turns = out.map(\.at)
        follower = RouteFollower(pts)
    }

    private var turns: [Double] = []

    /// Where the rider is on the route and which turn is next (RouteFollower).
    func update(_ p: (Double, Double), accuracy: Double, course: Double?, still: Bool) -> RouteFollower.Next {
        follower.next(p, accuracy: accuracy, course: course, still: still, turns: turns)
    }

    /// How far along the route the rider is, in metres.
    var progress: Double { follower.along }

    /// The point [m] metres along the route, for the demo ride.
    func point(at m: Double) -> (Double, Double)? { follower.point(at: m) }
}
