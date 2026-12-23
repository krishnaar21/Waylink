import QuickLook
import UIKit
import UniformTypeIdentifiers
import WaylinkCore

/// Opens the system share sheet (the Android chooser) over whatever is on screen.
/// The screen on top, for presenting system sheets (share, consent) from SwiftUI.
@MainActor
func topViewController() -> UIViewController? {
    guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive })
            ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
          var top = scene.windows.first(where: \.isKeyWindow)?.rootViewController ?? scene.windows.first?.rootViewController else { return nil }
    while let next = top.presentedViewController { top = next }
    return top
}

enum Share {
    @MainActor
    static func present(_ items: [Any]) -> Bool {
        guard let top = topViewController() else { return false }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let pop = vc.popoverPresentationController { pop.sourceView = top.view; pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 80, width: 1, height: 1) }
        top.present(vc, animated: true)
        return true
    }

    /// Files made for sharing and papers opened for viewing are copies: they go the next time the app starts.
    static func clear() {
        for d in ["share", "papers"] { try? FileManager.default.removeItem(at: FileManager.default.temporaryDirectory.appendingPathComponent(d, isDirectory: true)) }
    }

    /// Writes [data] to a temporary file named [name] and shares it, so "Save to Files" keeps the name.
    @MainActor
    static func file(_ data: Data, name: String) -> Bool {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("share", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent(name)
            try data.write(to: url, options: .atomic)
            return present([url])
        } catch { return false }
    }
}

/// A picture of one ride to share (Android RideCard): the route on paper, four numbers, the bike and the date, 1080 × 1350.
/// No map tiles, so nothing about where you live leaves the phone unless the route shows it.
enum RideCard {
    @MainActor
    static func share(_ t: Trip, bike: String, f: Fmt, accent: UIColor) -> Bool {
        guard let png = draw(t, bike: bike, f: f, accent: accent).pngData() else { return false }
        return Share.file(png, name: "waylink-ride-\(t.n).png")
    }

    static func draw(_ t: Trip, bike: String, f: Fmt, accent: UIColor) -> UIImage {
        let w: CGFloat = 1080, h: CGFloat = 1350
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1
        let ink = UIColor(red: 0x1C / 255, green: 0x1A / 255, blue: 0x17 / 255, alpha: 1)
        let ink3 = UIColor(red: 0x7A / 255, green: 0x73 / 255, blue: 0x68 / 255, alpha: 1)
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: fmt).image { r in
            let cg = r.cgContext
            UIColor(red: 0xF3 / 255, green: 0xEE / 255, blue: 0xE4 / 255, alpha: 1).setFill(); cg.fill(CGRect(x: 0, y: 0, width: w, height: h))
            let box = CGRect(x: 60, y: 60, width: w - 120, height: 700)
            UIColor.white.withAlphaComponent(150 / 255).setFill(); UIBezierPath(roundedRect: box, cornerRadius: 48).fill()
            let pts = t.pts.filter { $0.count >= 2 }
            if pts.count >= 2 {
                let lat0 = pts.reduce(0) { $0 + $1[0] } / Double(pts.count)
                let k = cos(lat0 * .pi / 180)
                let xs = pts.map { $0[1] * k }, ys = pts.map { -$0[0] }
                let minX = xs.min()!, maxX = xs.max()!, minY = ys.min()!, maxY = ys.max()!
                let inner = box.insetBy(dx: 80, dy: 80)
                let s = min(inner.width / CGFloat(Swift.max(maxX - minX, 1e-9)), inner.height / CGFloat(Swift.max(maxY - minY, 1e-9)))
                let ox = inner.minX + (inner.width - CGFloat(maxX - minX) * s) / 2, oy = inner.minY + (inner.height - CGFloat(maxY - minY) * s) / 2
                func at(_ i: Int) -> CGPoint { CGPoint(x: ox + CGFloat(xs[i] - minX) * s, y: oy + CGFloat(ys[i] - minY) * s) }
                let path = UIBezierPath()
                for i in xs.indices { if i == 0 { path.move(to: at(i)) } else { path.addLine(to: at(i)) } }
                path.lineCapStyle = .round; path.lineJoinStyle = .round
                UIColor(white: 0, alpha: 40 / 255).setStroke(); path.lineWidth = 26; path.stroke()
                accent.setStroke(); path.lineWidth = 14; path.stroke()
                func dot(_ i: Int, _ fill: UIColor) {
                    let p = at(i)
                    UIColor.white.setFill(); UIBezierPath(ovalIn: CGRect(x: p.x - 22, y: p.y - 22, width: 44, height: 44)).fill()
                    fill.setFill(); UIBezierPath(ovalIn: CGRect(x: p.x - 14, y: p.y - 14, width: 28, height: 28)).fill()
                }
                dot(0, ink); dot(xs.count - 1, accent)
            } else {
                let para = NSMutableParagraphStyle(); para.alignment = .center
                let a: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 40), .foregroundColor: ink3, .paragraphStyle: para]
                ("No route recorded" as NSString).draw(in: CGRect(x: box.minX, y: box.midY - 26, width: box.width, height: 60), withAttributes: a)
            }
            func text(_ s: String, _ x: CGFloat, _ baseline: CGFloat, _ size: CGFloat, _ bold: Bool, _ color: UIColor) {
                let font = bold ? UIFont.boldSystemFont(ofSize: size) : UIFont.systemFont(ofSize: size)
                (s as NSString).draw(at: CGPoint(x: x, y: baseline - font.ascender), withAttributes: [.font: font, .foregroundColor: color])
            }
            text(t.title.take(28), 72, 870, 64, true, ink)
            let df = DateFormatter(); df.dateFormat = "d MMM yyyy"
            text("\(df.string(from: Date(timeIntervalSince1970: Double(t.start) / 1000))) · \(bike)".take(48), 72, 930, 36, false, ink3)
            let mins = Int((t.sec / 60).rounded())
            let time = mins < 60 ? "\(mins) min" : "\(mins / 60) h \(mins % 60) min"
            let stats = [("Distance", "\(f.num(t.km, 1)) km"), ("Time", time), ("Average", "\(f.num(t.avg)) km/h"), ("Top speed", "\(f.num(t.top)) km/h")]
            for (i, st) in stats.enumerated() {
                let x: CGFloat = 72 + CGFloat(i % 2) * 480, y: CGFloat = 1050 + CGFloat(i / 2) * 140
                text(st.0, x, y, 32, false, ink3)
                text(st.1, x, y + 64, 56, true, ink)
            }
            let brand = UIFont.boldSystemFont(ofSize: 34)
            let bw = ("Waylink" as NSString).size(withAttributes: [.font: brand]).width
            text("Waylink", w - 72 - bw, h - 56, 34, true, accent)
        }
    }
}


/// Opens a stored paper in Quick Look from the top screen (Krishna, 12-13: it didn't open from inside a sheet).
@MainActor
enum DocPreview {
    private final class Source: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(_ url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { url as NSURL }
    }
    private static var source: Source?

    /// Copies the stored file to a temp file with the right extension (Quick Look needs it), then shows it.
    static func open(slot: String, type: String, name: String) -> Bool {
        let ext = type == "application/pdf" ? "pdf" : (UTType(mimeType: type)?.preferredFilenameExtension ?? "jpg")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("papers", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(name).\(ext)")
        try? FileManager.default.removeItem(at: url)
        guard (try? FileManager.default.copyItem(at: AppModel.docFile(slot), to: url)) != nil, let top = topViewController() else { return false }
        let s = Source(url); source = s
        let vc = QLPreviewController(); vc.dataSource = s
        top.present(vc, animated: true)
        return true
    }
}
