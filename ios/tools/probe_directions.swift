// Prints Apple's directions for two short Bengaluru rides, so we can see whether a step's words describe the turn
// at the START of its line or at the END. Run on a Mac: swift ios/tools/probe_directions.swift
import Foundation
import MapKit

func bearing(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
    let r = Double.pi / 180
    let y = sin((b.longitude - a.longitude) * r) * cos(b.latitude * r)
    let x = cos(a.latitude * r) * sin(b.latitude * r) - sin(a.latitude * r) * cos(b.latitude * r) * cos((b.longitude - a.longitude) * r)
    return (atan2(y, x) / r + 360).truncatingRemainder(dividingBy: 360)
}
func delta(_ i: Double, _ o: Double) -> Double { var d = (o - i).truncatingRemainder(dividingBy: 360); if d > 180 { d -= 360 }; if d < -180 { d += 360 }; return d }
func pts(_ p: MKPolyline) -> [CLLocationCoordinate2D] {
    var c = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: p.pointCount)
    p.getCoordinates(&c, range: NSRange(location: 0, length: p.pointCount)); return c
}
func fmt(_ c: CLLocationCoordinate2D?) -> String { c.map { String(format: "%.5f,%.5f", $0.latitude, $0.longitude) } ?? "-" }

let rides: [(String, CLLocationCoordinate2D, CLLocationCoordinate2D)] = [
    ("MG Road -> Indiranagar", .init(latitude: 12.97560, longitude: 77.60660), .init(latitude: 12.97840, longitude: 77.64080)),
    ("Koramangala -> HSR", .init(latitude: 12.93520, longitude: 77.62450), .init(latitude: 12.91160, longitude: 77.64470)),
]
for (name, a, b) in rides {
    let r = MKDirections.Request()
    r.source = MKMapItem(placemark: MKPlacemark(coordinate: a))
    r.destination = MKMapItem(placemark: MKPlacemark(coordinate: b))
    r.transportType = .automobile
    do {
        let res = try await MKDirections(request: r).calculate()
        guard let route = res.routes.first else { print("PROBE \(name): no route"); continue }
        print("PROBE ===== \(name): \(Int(route.distance)) m, \(route.steps.count) steps")
        let lines = route.steps.map { pts($0.polyline) }
        for (i, s) in route.steps.enumerated() {
            let l = lines[i]
            // Turn angle where this step's line STARTS (from the previous line) and where it ENDS (into the next line).
            var atStart = "-", atEnd = "-"
            if i > 0, let p = lines[i - 1].suffix(3).first, let q = lines[i - 1].last, l.count > 1 {
                atStart = String(format: "%+.0f", delta(bearing(p, q), bearing(l[0], l[min(2, l.count - 1)])))
            }
            if i + 1 < lines.count, l.count > 1, lines[i + 1].count > 1 {
                let n = lines[i + 1]
                atEnd = String(format: "%+.0f", delta(bearing(l[max(0, l.count - 3)], l[l.count - 1]), bearing(n[0], n[min(2, n.count - 1)])))
            }
            print("PROBE \(i) | \(Int(s.distance)) m | \"\(s.instructions)\" | notice: \(s.notice ?? "") | start \(fmt(l.first)) end \(fmt(l.last)) | turn at start \(atStart) at end \(atEnd)")
        }
    } catch { print("PROBE \(name): error \(error)") }
}
