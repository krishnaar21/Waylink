import Foundation

/// Turns a cut-out (a photo plus how sure the segmenter is that each pixel is the bike) into a die-cut sticker:
/// the bike, a thin white border that follows its outline, holes filled white, and a soft shadow underneath.
/// Plain arrays, a line-for-line port of the Android core's Sticker.kt, so both apps make the same sticker.
public enum Sticker {
    /// ARGB pixels, row by row.
    public struct Img { public let w, h: Int; public var px: [UInt32]
        public init(w: Int, h: Int, px: [UInt32]) { self.w = w; self.h = h; self.px = px }
    }

    static let MIN_SUBJECT = 0.01

    /// `mask` holds 0…1 per pixel of `src`. Nil when there's no clear subject, so the caller keeps the photo.
    public static func make(_ src: Img, _ mask: [Float]) -> Img? {
        let w = src.w, h = src.h
        guard mask.count == w * h else { return nil }
        let solid = mask.map { $0 >= 0.5 }
        guard let kept = keepBigPieces(solid, w, h) else { return nil }
        if Double(kept.filter { $0 }.count) < Double(w * h) * MIN_SUBJECT { return nil }
        var x0 = w, y0 = h, x1 = -1, y1 = -1
        for y in 0..<h { for x in 0..<w where kept[y * w + x] { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
        let size = max(x1 - x0 + 1, y1 - y0 + 1)
        let border = max(3, Float(size) * 0.018)
        let blur = border * 1.6
        let drop = border * 0.8
        let pad = Int((border + blur * 2 + drop).rounded(.up)) + 2
        let cw = x1 - x0 + 1 + pad * 2, ch = y1 - y0 + 1 + pad * 2
        let ox = x0 - pad, oy = y0 - pad
        var bike = [Bool](repeating: false, count: cw * ch)
        for y in 0..<ch { for x in 0..<cw {
            let sx = x + ox, sy = y + oy
            if sx >= 0 && sx < w && sy >= 0 && sy < h && kept[sy * w + sx] { bike[y * cw + x] = true }
        } }
        let dist = distance(bike, cw, ch)
        var back = dist.map { (border + 0.5 - $0).clamped(0, 1) }
        fillHoles(&back, cw, ch)
        let shadow = blurred(back, cw, ch, blur)
        var out = [UInt32](repeating: 0, count: cw * ch)
        let dy = Int(drop.rounded())
        for y in 0..<ch { for x in 0..<cw {
            let i = y * cw + x
            let sh: Float = y - dy >= 0 ? shadow[(y - dy) * cw + x] * 0.26 : 0
            var a = sh, r: Float = 0, g: Float = 0, b: Float = 0
            let wa = back[i]
            if wa > 0 { let na = wa + a * (1 - wa); r = (wa + r * a * (1 - wa)) / na; g = (wa + g * a * (1 - wa)) / na; b = (wa + b * a * (1 - wa)) / na; a = na }
            let sx = x + ox, sy = y + oy
            if sx >= 0 && sx < w && sy >= 0 && sy < h && dist[i] <= 2.5 {
                let p = src.px[sy * w + sx]
                let fa = mask[sy * w + sx].clamped(0, 1) * (Float(p >> 24) / 255)
                if fa > 0 {
                    let pr = Float((p >> 16) & 255) / 255, pg = Float((p >> 8) & 255) / 255, pb = Float(p & 255) / 255
                    let na = fa + a * (1 - fa)
                    r = (pr * fa + r * a * (1 - fa)) / na; g = (pg * fa + g * a * (1 - fa)) / na; b = (pb * fa + b * a * (1 - fa)) / na; a = na
                }
            }
            out[i] = (to8(a) << 24) | (to8(r) << 16) | (to8(g) << 8) | to8(b)
        } }
        return Img(w: cw, h: ch, px: out)
    }

    private static func to8(_ v: Float) -> UInt32 { UInt32(v.clamped(0, 1) * 255 + 0.5) }

    /// 4-connected pieces; keeps every piece at least 15% the size of the biggest. Nil when there are none.
    static func keepBigPieces(_ on: [Bool], _ w: Int, _ h: Int) -> [Bool]? {
        var label = [Int](repeating: -1, count: w * h)
        var sizes: [Int] = []
        var stack = [Int](repeating: 0, count: w * h)
        for start in 0..<(w * h) where on[start] && label[start] < 0 {
            let id = sizes.count; var n = 0, top = 0
            stack[top] = start; top += 1; label[start] = id
            while top > 0 {
                top -= 1; let i = stack[top]; n += 1
                let x = i % w, y = i / w
                if x > 0 && on[i - 1] && label[i - 1] < 0 { label[i - 1] = id; stack[top] = i - 1; top += 1 }
                if x < w - 1 && on[i + 1] && label[i + 1] < 0 { label[i + 1] = id; stack[top] = i + 1; top += 1 }
                if y > 0 && on[i - w] && label[i - w] < 0 { label[i - w] = id; stack[top] = i - w; top += 1 }
                if y < h - 1 && on[i + w] && label[i + w] < 0 { label[i + w] = id; stack[top] = i + w; top += 1 }
            }
            sizes.append(n)
        }
        guard let mx = sizes.max() else { return nil }
        let big = Double(mx) * 0.15
        return label.map { $0 >= 0 && Double(sizes[$0]) >= big }
    }

    /// Euclidean distance to the nearest `true` pixel (Felzenszwalb & Huttenlocher, linear time).
    static func distance(_ on: [Bool], _ w: Int, _ h: Int) -> [Float] {
        let inf: Float = 1e12
        var g = on.map { $0 ? Float(0) : inf }
        let n = max(w, h)
        var f = [Float](repeating: 0, count: n), d = [Float](repeating: 0, count: n), v = [Int](repeating: 0, count: n), z = [Float](repeating: 0, count: n + 1)
        func pass(_ len: Int) {
            var k = 0; v[0] = 0; z[0] = -inf; z[1] = inf
            if len > 1 { for q in 1..<len {
                var s: Float
                while true {
                    let p = v[k]
                    s = ((f[q] + Float(q * q)) - (f[p] + Float(p * p))) / (2 * Float(q - p))
                    if s <= z[k] && k > 0 { k -= 1 } else { break }
                }
                if s <= z[k] { v[0] = q; z[0] = -inf; z[1] = inf; k = 0 } else { k += 1; v[k] = q; z[k] = s; z[k + 1] = inf }
            } }
            k = 0
            for q in 0..<len { while z[k + 1] < Float(q) { k += 1 }; let p = v[k]; d[q] = Float(q - p) * Float(q - p) + f[p] }
        }
        for x in 0..<w { for y in 0..<h { f[y] = g[y * w + x] }; pass(h); for y in 0..<h { g[y * w + x] = d[y] } }
        for y in 0..<h { for x in 0..<w { f[x] = g[y * w + x] }; pass(w); for x in 0..<w { g[y * w + x] = d[x].squareRoot() } }
        return g
    }

    /// Background that the border fully encloses becomes white too.
    static func fillHoles(_ a: inout [Float], _ w: Int, _ h: Int) {
        var outside = [Bool](repeating: false, count: w * h)
        var stack: [Int] = []
        func seed(_ i: Int) { if !outside[i] && a[i] < 0.5 { outside[i] = true; stack.append(i) } }
        for x in 0..<w { seed(x); seed((h - 1) * w + x) }
        for y in 0..<h { seed(y * w); seed(y * w + w - 1) }
        while let i = stack.popLast() {
            let x = i % w, y = i / w
            if x > 0 { seed(i - 1) }; if x < w - 1 { seed(i + 1) }; if y > 0 { seed(i - w) }; if y < h - 1 { seed(i + w) }
        }
        for i in a.indices where !outside[i] { a[i] = 1 }
    }

    /// Close to a Gaussian of this radius: three box blurs each way.
    static func blurred(_ src: [Float], _ w: Int, _ h: Int, _ radius: Float) -> [Float] {
        let r = max(1, Int((radius / 1.7).rounded()))
        var a = src, b = [Float](repeating: 0, count: w * h)
        for _ in 0..<3 { box(a, &b, w, h, r, true); box(b, &a, w, h, r, false) }
        return a
    }

    private static func box(_ src: [Float], _ dst: inout [Float], _ w: Int, _ h: Int, _ r: Int, _ horizontal: Bool) {
        let len = horizontal ? w : h, lines = horizontal ? h : w
        let norm = 1 / Float(2 * r + 1)
        for l in 0..<lines {
            func at(_ k: Int) -> Float { let c = k.clamped(0, len - 1); return horizontal ? src[l * w + c] : src[c * w + l] }
            var sum: Float = 0
            for k in -r...r { sum += at(k) }
            for k in 0..<len {
                if horizontal { dst[l * w + k] = sum * norm } else { dst[k * w + l] = sum * norm }
                sum += at(k + r + 1) - at(k - r)
            }
        }
    }
}
