import SwiftUI

/// A small SVG path-data parser (M L H V C S Q T A Z, absolute and relative), for the shapes drawn in code.
enum SVGPath {
    private static var cache: [String: Path] = [:]

    static func parse(_ d: String) -> Path {
        if let p = cache[d] { return p }
        let p = build(d)
        cache[d] = p
        return p
    }

    private static func tokens(_ d: String) -> [String] {
        var out: [String] = []
        var cur = ""
        let chars = Array(d)
        var i = 0
        func flush() { if !cur.isEmpty { out.append(cur); cur = "" } }
        while i < chars.count {
            let ch = chars[i]
            if ch.isLetter && ch != "e" && ch != "E" { flush(); out.append(String(ch)) }
            else if ch == "," || ch == " " || ch == "\n" || ch == "\t" { flush() }
            else if ch == "-" && !cur.isEmpty && !(cur.last == "e" || cur.last == "E") { flush(); cur = "-" }
            else if ch == "." && cur.contains(".") && !(cur.contains("e") || cur.contains("E")) { flush(); cur = "." }
            else { cur.append(ch) }
            i += 1
        }
        flush()
        return out
    }

    private static func build(_ d: String) -> Path {
        var p = Path()
        let t = tokens(d)
        var i = 0
        var cmd: Character = "M"
        var cur = CGPoint.zero, start = CGPoint.zero
        var lastCtl: CGPoint? = nil
        var lastQ: CGPoint? = nil
        func num() -> CGFloat { defer { i += 1 }; return i < t.count ? CGFloat(Double(t[i]) ?? 0) : 0 }
        func isNum() -> Bool { i < t.count && !(t[i].first?.isLetter ?? false) }
        while i < t.count {
            if let c = t[i].first, c.isLetter { cmd = c; i += 1 }
            let rel = cmd.isLowercase
            func pt() -> CGPoint { let x = num(), y = num(); return rel ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y) }
            switch cmd {
            case "M", "m":
                cur = pt(); start = cur; p.move(to: cur); lastCtl = nil; lastQ = nil
                cmd = rel ? "l" : "L"
            case "L", "l": cur = pt(); p.addLine(to: cur); lastCtl = nil; lastQ = nil
            case "H", "h": let x = num(); cur = CGPoint(x: rel ? cur.x + x : x, y: cur.y); p.addLine(to: cur); lastCtl = nil; lastQ = nil
            case "V", "v": let y = num(); cur = CGPoint(x: cur.x, y: rel ? cur.y + y : y); p.addLine(to: cur); lastCtl = nil; lastQ = nil
            case "C", "c":
                let c1 = pt(), c2 = pt(), e = pt()
                p.addCurve(to: e, control1: c1, control2: c2); cur = e; lastCtl = c2; lastQ = nil
            case "S", "s":
                let c1 = lastCtl.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                let c2 = pt(), e = pt()
                p.addCurve(to: e, control1: c1, control2: c2); cur = e; lastCtl = c2; lastQ = nil
            case "Q", "q":
                let c = pt(), e = pt()
                p.addQuadCurve(to: e, control: c); cur = e; lastQ = c; lastCtl = nil
            case "T", "t":
                let c = lastQ.map { CGPoint(x: 2 * cur.x - $0.x, y: 2 * cur.y - $0.y) } ?? cur
                let e = pt()
                p.addQuadCurve(to: e, control: c); cur = e; lastQ = c; lastCtl = nil
            case "A", "a":
                let rx = num(), ry = num(), rot = num(), large = num() != 0, sweep = num() != 0
                let e = pt()
                arc(&p, from: cur, to: e, rx: rx, ry: ry, rot: rot, large: large, sweep: sweep)
                cur = e; lastCtl = nil; lastQ = nil
            case "Z", "z": p.closeSubpath(); cur = start; lastCtl = nil; lastQ = nil
            default: i += 1
            }
            if !isNum() && i < t.count && !(t[i].first?.isLetter ?? false) { i += 1 }
        }
        return p
    }

    /// SVG endpoint arc → centre parameterisation → cubic segments.
    private static func arc(_ p: inout Path, from p0: CGPoint, to p1: CGPoint, rx rx0: CGFloat, ry ry0: CGFloat, rot: CGFloat, large: Bool, sweep: Bool) {
        var rx = abs(rx0), ry = abs(ry0)
        if rx == 0 || ry == 0 { p.addLine(to: p1); return }
        let phi = rot * .pi / 180, cp = cos(phi), sp = sin(phi)
        let dx = (p0.x - p1.x) / 2, dy = (p0.y - p1.y) / 2
        let x1 = cp * dx + sp * dy, y1 = -sp * dx + cp * dy
        let lam = (x1 * x1) / (rx * rx) + (y1 * y1) / (ry * ry)
        if lam > 1 { rx *= sqrt(lam); ry *= sqrt(lam) }
        let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
        let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
        var co = sqrt(max(0, num / den))
        if large == sweep { co = -co }
        let cx1 = co * rx * y1 / ry, cy1 = -co * ry * x1 / rx
        let cx = cp * cx1 - sp * cy1 + (p0.x + p1.x) / 2, cy = sp * cx1 + cp * cy1 + (p0.y + p1.y) / 2
        func ang(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let a = atan2(ux * vy - uy * vx, ux * vx + uy * vy)
            return a
        }
        let th1 = ang(1, 0, (x1 - cx1) / rx, (y1 - cy1) / ry)
        var dth = ang((x1 - cx1) / rx, (y1 - cy1) / ry, (-x1 - cx1) / rx, (-y1 - cy1) / ry)
        if !sweep && dth > 0 { dth -= 2 * .pi } else if sweep && dth < 0 { dth += 2 * .pi }
        let segs = Int(ceil(abs(dth) / (.pi / 2)))
        let delta = dth / CGFloat(segs)
        let k = 4.0 / 3.0 * tan(delta / 4)
        var th = th1
        for _ in 0..<segs {
            let c1 = cos(th), s1 = sin(th), c2 = cos(th + delta), s2 = sin(th + delta)
            func map(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: cx + cp * rx * x - sp * ry * y, y: cy + sp * rx * x + cp * ry * y) }
            let a = map(c1 - k * s1, s1 + k * c1), b = map(c2 + k * s2, s2 - k * c2), e = map(c2, s2)
            p.addCurve(to: e, control1: a, control2: b)
            th += delta
        }
    }
}
