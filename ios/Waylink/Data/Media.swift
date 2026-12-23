import CoreImage
import Foundation
import UIKit
import Vision
import WaylinkCore

extension Photos {
    /// Saves a picture in the app's own files (Application Support/photos) and returns its stored name.
    static func save(_ img: UIImage, prefix: String, max side: CGFloat, quality: CGFloat) -> String? {
        guard let small = img.scaled(maxSide: side), let d = small.jpegData(compressionQuality: quality) else { return nil }
        let name = "\(prefix)-\(nowMs()).jpg"
        do { try d.write(to: dir.appendingPathComponent(name), options: .atomic) } catch { return nil }
        return name
    }

    static func savePNG(_ img: UIImage, prefix: String) -> String? {
        guard let d = img.pngData() else { return nil }
        let name = "\(prefix)-\(nowMs()).png"
        do { try d.write(to: dir.appendingPathComponent(name), options: .atomic) } catch { return nil }
        return name
    }
}

extension UIImage {
    /// Drawn the right way up (camera photos store their turn separately).
    func upright() -> UIImage {
        if imageOrientation == .up { return self }
        return UIGraphicsImageRenderer(size: size, format: fmt1()).image { _ in draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// At most [maxSide] pixels on its long side.
    func scaled(maxSide: CGFloat) -> UIImage? {
        let px = CGSize(width: size.width * scale, height: size.height * scale)
        let k = min(1, maxSide / max(px.width, px.height))
        let out = CGSize(width: max(1, (px.width * k).rounded()), height: max(1, (px.height * k).rounded()))
        return UIGraphicsImageRenderer(size: out, format: fmt1()).image { _ in draw(in: CGRect(origin: .zero, size: out)) }
    }

    /// A centred square, [side] pixels.
    func squareCropped(_ side: CGFloat) -> UIImage? {
        let u = upright()
        let s = min(u.size.width, u.size.height)
        let target = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: target, format: fmt1()).image { _ in
            let k = side / s
            u.draw(in: CGRect(x: -(u.size.width - s) / 2 * k, y: -(u.size.height - s) / 2 * k, width: u.size.width * k, height: u.size.height * k))
        }
    }

    private func fmt1() -> UIGraphicsImageRendererFormat { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }
}

/// Turns a bike photo into a sticker, on the phone: Apple's subject lifting (Vision) finds the bike, then the shared
/// Sticker steps add the white border and shadow, the same as the Android app's ML Kit cut-out.
enum StickerMaker {
    static func make(_ img: UIImage) async -> String? {
        await Task.detached(priority: .userInitiated) { () -> String? in
            guard let cg = img.upright().cgImage else { return nil }
            let w = cg.width, h = cg.height
            guard let mask = subjectMask(cg, w, h) else { return nil }
            var px = [UInt32](repeating: 0, count: w * h)
            let ok = px.withUnsafeMutableBytes { buf -> Bool in
                guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue) else { return false }
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
                return true
            }
            guard ok, let out = Sticker.make(Sticker.Img(w: w, h: h, px: px), mask) else { return nil }
            var res = out.px
            let data = Data(bytes: &res, count: res.count * 4)
            guard let provider = CGDataProvider(data: data as CFData),
                  let outCg = CGImage(width: out.w, height: out.h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: out.w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGBitmapInfo(rawValue: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.first.rawValue),
                                      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
            return Photos.savePNG(UIImage(cgImage: outCg), prefix: "sticker")
        }.value
    }

    /// How sure Vision is that each pixel belongs to the foreground subject, 0…1, image-sized. Nil when there's none.
    private static func subjectMask(_ cg: CGImage, _ w: Int, _ h: Int) -> [Float]? {
        let req = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        do { try handler.perform([req]) } catch { return nil }
        guard let obs = req.results?.first, !obs.allInstances.isEmpty,
              let buf = try? obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler) else { return nil }
        // Read it as one float channel at the image's size, whatever format Vision handed back.
        let ci = CIImage(cvPixelBuffer: buf)
        let sx = CGFloat(w) / ci.extent.width, sy = CGFloat(h) / ci.extent.height
        let scaled = ci.transformed(by: CGAffineTransform(scaleX: sx, y: sy))
        var out = [Float](repeating: 0, count: w * h)
        let ctx = CIContext(options: [.workingColorSpace: NSNull()])
        out.withUnsafeMutableBytes { b in
            ctx.render(scaled, toBitmap: b.baseAddress!, rowBytes: w * 4, bounds: CGRect(x: 0, y: 0, width: w, height: h), format: .Rf, colorSpace: nil)
        }
        return out
    }
}

/// Switches the Home Screen icon, like the web app's icon choice (ICON_STYLES). "classic" follows the accent colour.
enum AppIcon {
    static let STYLES = [("classic", "Classic"), ("chrome", "Chrome"), ("leather", "Leather"), ("ascii", "ASCII"), ("wool", "Wool"), ("stitch", "Stitch"), ("road", "Road"), ("carbon", "Carbon")]
    private static let ACCENTS = ["rust", "wine", "blue", "slate", "amber", "mint"]

    /// The icon key for a style and accent: "chrome", or "classic_wine".
    static func key(_ style: String, _ accent: String) -> String {
        if style == "classic" || !STYLES.contains(where: { $0.0 == style }) { return "classic_" + (ACCENTS.contains(accent) ? accent : "wine") }
        return style
    }

    /// Retro and Oil slick left the picker: a phone still showing one goes back to Classic.
    @MainActor
    static func dropRetired(accent: String) {
        guard let now = UIApplication.shared.alternateIconName, ["AppIcon-retro", "AppIcon-oil"].contains(now) else { return }
        apply("classic", accent: accent)
    }

    @MainActor
    static func apply(_ style: String, accent: String) {
        guard UIApplication.shared.supportsAlternateIcons else { return }
        let k = key(style, accent)
        let name: String? = k == "classic_wine" ? nil : "AppIcon-\(k)"
        if UIApplication.shared.alternateIconName == name { return }
        UIApplication.shared.setAlternateIconName(name) { _ in }
    }
}
