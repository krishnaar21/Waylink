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
        }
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
