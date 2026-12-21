import MapKit
import SwiftUI
import UIKit

/// A small map with a pin (Android MapPeek): pinch to zoom, drag to look around (Krishna, 2026-12-13). Apple Maps tiles, no key needed.
struct MapPeek: View {
    let lat: Double
    let lng: Double
    var height: CGFloat = 170
    /// Set to let the rider drag the map under a fixed centre pin to mark the exact spot (Krishna, 12-20).
    var onMove: ((Double, Double) -> Void)? = nil
    /// A round button in the top left grows the map to 40% of the screen and back (Krishna, 12-19 / 12-21).
    var expandable = true
    @Environment(\.w) private var c
    @State private var tall = false
    var body: some View {
        let at = CLLocationCoordinate2D(latitude: lat, longitude: lng)
        Map(initialPosition: .region(MKCoordinateRegion(center: at, latitudinalMeters: 350, longitudinalMeters: 350)), interactionModes: [.zoom, .pan]) {
            if onMove == nil { Annotation("", coordinate: at, anchor: .bottom) { MapPin() } }
            UserAnnotation()
        }
        // A button back to where you are, once you've panned away (Krishna, 12-13).
        .mapControls { MapUserLocationButton() }
        .onMapCameraChange(frequency: .onEnd) { ctx in onMove?(ctx.region.center.latitude, ctx.region.center.longitude) }
        .overlay {
            // The pin's tip sits on the map's centre while the map moves under it.
            if onMove != nil { MapPin().offset(y: -MapPin.tall / 2).allowsHitTesting(false) }
        }
        .overlay(alignment: .topLeading) {
            if expandable {
                Ic(tall ? "collapse" : "expand", size: 18, tint: c.ink)
                    .frame(width: 40, height: 40)
                    .background(c.raised, in: Circle())
                    .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
                    .padding(10)
                    .pressable(label: tall ? "Smaller map" : "Bigger map", scale: 0.9) { withAnimation(Motion.spring(420)) { tall.toggle() } }
            }
        }
        .frame(maxWidth: .infinity).frame(height: tall ? max(height, (UIScreen.main.bounds.height * 0.40).rounded()) : height)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityLabel(onMove == nil ? "Map of the spot" : "Map of the spot. Drag the map to move the pin.")
    }
}

/// The location pin (Krishna, 12-21): a teardrop with a white dot, and a soft ring that keeps pulsing out from its tip.
struct MapPin: View {
    static let tall: CGFloat = 40
    @Environment(\.w) private var c
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var pulse = false
    var body: some View {
        ZStack(alignment: .bottom) {
            Circle().fill(c.accent.opacity(pulse ? 0 : 0.35))
                .frame(width: 44, height: 44).scaleEffect(pulse ? 1 : 0.2)
                .offset(y: 22)
            Ellipse().fill(.black.opacity(0.22)).frame(width: 12, height: 5).offset(y: 2.5)
            Teardrop().fill(c.accent)
                .overlay(Teardrop().stroke(.white, lineWidth: 2))
                .overlay(alignment: .top) { Circle().fill(.white).frame(width: 9, height: 9).padding(.top, 9) }
                .frame(width: 28, height: MapPin.tall)
                .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
        }
        .frame(width: 44, height: MapPin.tall, alignment: .bottom)
        .accessibilityHidden(true)
        .onAppear {
            guard !still else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}

/// A map pin's outline: a round head tapering to a point at the bottom centre.
struct Teardrop: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, rad = w / 2, cx = r.midX, head = r.minY + rad, tip = CGPoint(x: cx, y: r.maxY)
        var p = Path()
        p.move(to: tip)
        p.addCurve(to: CGPoint(x: r.minX, y: head), control1: CGPoint(x: cx - rad * 0.55, y: r.maxY - rad * 0.9), control2: CGPoint(x: r.minX, y: head + rad * 0.75))
        p.addArc(center: CGPoint(x: cx, y: head), radius: rad, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addCurve(to: tip, control1: CGPoint(x: r.maxX, y: head + rad * 0.75), control2: CGPoint(x: cx + rad * 0.55, y: r.maxY - rad * 0.9))
        p.closeSubpath()
        return p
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
            // The route is drawn over the map, following the camera.
            MapReader { proxy in
                Map(initialPosition: .rect(RouteMap.fit(cs)), interactionModes: interactive ? [.zoom, .pan] : []) {
                    if interactive { UserAnnotation() }
                }
                // A road map like the navigation apps (Krishna, 12-13): Apple's muted style keeps the roads clear and the
                // land quiet, so the blue ride stands out; no shops or traffic.
                .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
                .mapControls { if interactive { MapUserLocationButton() } }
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
                        // The end: a dark location pin with a white dot, its tip on the spot (Krishna, 12-13: not a thumbtack).
                        let r: CGFloat = 8, head = CGPoint(x: b.x, y: b.y - r * 2.2)
                        var pin = Path()
                        pin.move(to: b)
                        pin.addCurve(to: CGPoint(x: head.x - r, y: head.y), control1: CGPoint(x: b.x - r * 0.9, y: b.y - r * 1.1), control2: CGPoint(x: head.x - r, y: head.y + r * 0.6))
                        pin.addArc(center: head, radius: r, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                        pin.addCurve(to: b, control1: CGPoint(x: head.x + r, y: head.y + r * 0.6), control2: CGPoint(x: b.x + r * 0.9, y: b.y - r * 1.1))
                        pin.closeSubpath()
                        let dark = Color(red: 0.12, green: 0.11, blue: 0.1)
                        ctx.fill(pin, with: .color(dark))
                        ctx.stroke(pin, with: .color(.white), lineWidth: 1.5)
                        ctx.fill(Path(ellipseIn: CGRect(x: head.x - r * 0.38, y: head.y - r * 0.38, width: r * 0.76, height: r * 0.76)), with: .color(.white))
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
