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
    var body: some View {
        let cs = pts.filter { $0.count >= 2 }.map { CLLocationCoordinate2D(latitude: $0[0], longitude: $0[1]) }
        let blue = Color(red: 47 / 255, green: 111 / 255, blue: 214 / 255)
        if cs.count >= 2 {
            Map(initialPosition: .rect(RouteMap.fit(cs)), interactionModes: interactive ? [.zoom, .pan] : []) {
                MapPolyline(coordinates: cs).stroke(blue, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                Annotation("", coordinate: cs[0]) {
                    Circle().fill(.white).frame(width: 14, height: 14).overlay(Circle().strokeBorder(blue, lineWidth: 3.5))
                }
                Annotation("", coordinate: cs[cs.count - 1], anchor: .bottom) {
                    Image(systemName: "mappin").font(.system(size: 22, weight: .bold)).foregroundStyle(Color(red: 0.12, green: 0.11, blue: 0.1))
                }
                if interactive { UserAnnotation() }
            }
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .mapControls { if interactive { MapUserLocationButton() } }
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
