import MapKit
import SwiftUI
import UIKit

/// A small map with a pin (Android MapPeek): pinch to zoom, drag to look around (Krishna, 2026-12-13). Apple Maps tiles, no key needed.
struct MapPeek: View {
    let lat: Double
    let lng: Double
    var height: CGFloat = 170
    @Environment(\.w) private var c
    var body: some View {
        let at = CLLocationCoordinate2D(latitude: lat, longitude: lng)
        Map(initialPosition: .region(MKCoordinateRegion(center: at, latitudinalMeters: 350, longitudinalMeters: 350)), interactionModes: [.zoom, .pan]) {
            Marker("", coordinate: at).tint(c.accent)
            UserAnnotation()
        }
        // A button back to where you are, once you've panned away (Krishna, 12-13).
        .mapControls { MapUserLocationButton() }
        .frame(maxWidth: .infinity).frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityLabel("Map of the spot")
    }
}

/// The system camera, for one photo. Calls [onShot] with nil when the rider cancels.
struct CameraPicker: UIViewControllerRepresentable {
    let onShot: (UIImage?) -> Void
    static var available: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coord { Coord(onShot) }

    final class Coord: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onShot: (UIImage?) -> Void
        init(_ f: @escaping (UIImage?) -> Void) { onShot = f }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            onShot((info[.originalImage] as? UIImage)?.upright()); p.dismiss(animated: true)
        }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { onShot(nil); p.dismiss(animated: true) }
    }
}

/// A ride's track on a real map (r35): a blue line, a white start dot and a dark end pin (Krishna, 2026-12-13:
/// blue, since red reads as traffic). Fits the whole track; pinch to zoom when [interactive].
struct RouteMap: View {
    let pts: [[Double]]
    var interactive = false
    @Environment(\.w) private var c
    @State private var tick = 0
    var body: some View {
        let cs = pts.filter { $0.count >= 2 }.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) }
        let blue = Color(red: 47 / 255, green: 111 / 255, blue: 214 / 255)
        if cs.count >= 2 {
            // The map in black and white with only the ride in colour (Krishna, 12-13): the map is desaturated and the
            // route is drawn over it, following the camera.
            MapReader { proxy in
                Map(initialPosition: .rect(RouteMap.fit(cs)), interactionModes: interactive ? [.zoom, .pan] : []) {
                    if interactive { UserAnnotation() }
                }
                .mapStyle(.standard(pointsOfInterest: .excludingAll))
                .mapControls { if interactive { MapUserLocationButton() } }
                // One warm tone instead of plain grey (Krishna, 12-13: black and white looked odd).
                .saturation(0)
                .colorMultiply(Color(red: 0.98, green: 0.94, blue: 0.87))
                .onMapCameraChange(frequency: .continuous) { _ in tick &+= 1 }
                .overlay {
                    Canvas { ctx, _ in
                        _ = tick
                        let ps = cs.compactMap { proxy.convert($0, to: .local) }
                        guard ps.count >= 2 else { return }
                        var line = Path(); line.addLines(ps)
                        ctx.stroke(line, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))
                        ctx.stroke(line, with: .color(blue), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                        let a = ps[0]
                        ctx.fill(Path(ellipseIn: CGRect(x: a.x - 7, y: a.y - 7, width: 14, height: 14)), with: .color(.white))
                        ctx.stroke(Path(ellipseIn: CGRect(x: a.x - 5.25, y: a.y - 5.25, width: 10.5, height: 10.5)), with: .color(blue), lineWidth: 3.5)
                        let b = ps[ps.count - 1]
                        let pin = ctx.resolve(Image(systemName: "mappin"))
                        var pc = ctx; pc.addFilter(.colorMultiply(Color(red: 0.12, green: 0.11, blue: 0.1)))
                        pc.draw(pin, in: CGRect(x: b.x - 8, y: b.y - 26, width: 16, height: 26))
                    }
                    .allowsHitTesting(false)
                }
            }
            .accessibilityLabel("Map of the ride")
        } else {
            Sketch(pts: pts, large: true).background(c.inkA(0.05))
        }
    }

    static func fit(_ cs: [CLLocationCoordinate2D]) -> MKMapRect {
        var r = MKMapRect.null
        for c in cs { let p = MKMapPoint(c); r = r.union(MKMapRect(x: p.x, y: p.y, width: 0, height: 0)) }
        let pad = max(r.size.width, r.size.height) * 0.25 + 400
        return r.insetBy(dx: -pad, dy: -pad)
    }
}
