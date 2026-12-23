import AVFoundation
import SwiftUI
import UIKit

/// A full-screen camera that reads one QR code (Android QrScan, which uses Google's code scanner).
/// AVFoundation only, so nothing extra ships with the app.
struct QRScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onError: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerVC { ScannerVC(onCode: onCode, onError: onError) }
    func updateUIViewController(_ vc: ScannerVC, context: Context) {}

    final class ScannerVC: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
        private let session = AVCaptureSession()
        private let onCode: (String) -> Void
        private let onError: (String) -> Void
        private var done = false
        private var preview: AVCaptureVideoPreviewLayer?

        init(onCode: @escaping (String) -> Void, onError: @escaping (String) -> Void) {
            self.onCode = onCode; self.onError = onError
            super.init(nibName: nil, bundle: nil)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .black
            AVCaptureDevice.requestAccess(for: .video) { ok in
                DispatchQueue.main.async { ok ? self.setUp() : self.fail("Allow the camera in iOS Settings to scan the code.") }
            }
        }

        private func setUp() {
            guard let cam = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: cam), session.canAddInput(input) else {
                fail("This phone’s camera can’t scan right now."); return
            }
            session.addInput(input)
            let out = AVCaptureMetadataOutput()
            guard session.canAddOutput(out) else { fail("This phone’s camera can’t scan right now."); return }
            session.addOutput(out)
            out.setMetadataObjectsDelegate(self, queue: .main)
            out.metadataObjectTypes = [.qr]
            let layer = AVCaptureVideoPreviewLayer(session: session)
            layer.videoGravity = .resizeAspectFill
            layer.frame = view.bounds
            view.layer.addSublayer(layer)
            preview = layer
            DispatchQueue.global(qos: .userInitiated).async { self.session.startRunning() }
        }

        override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); preview?.frame = view.bounds }
        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            if session.isRunning { DispatchQueue.global(qos: .userInitiated).async { self.session.stopRunning() } }
        }

        private func fail(_ why: String) { guard !done else { return }; done = true; onError(why) }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard !done, let code = objects.compactMap({ $0 as? AVMetadataMachineReadableCodeObject }).first?.stringValue else { return }
            done = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onCode(code)
        }
    }
}

/// The scanner as a sheet over the app: the camera, a frame to aim with, and Cancel.
struct QRScanSheet: View {
    let title: String
    let onCode: (String) -> Void
    let onError: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ZStack {
            QRScanner(onCode: { c in dismiss(); onCode(c) }, onError: { e in dismiss(); onError(e) }).ignoresSafeArea()
            RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 3).frame(width: 240, height: 240)
                .accessibilityHidden(true)
            VStack {
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundColor(.white).padding(.top, 24)
                Spacer()
                Button("Cancel") { dismiss() }
                    .font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                    .padding(.horizontal, 28).frame(height: 50)
                    .background(.black.opacity(0.5), in: Capsule())
                    .padding(.bottom, 32)
            }
        }
    }
}
