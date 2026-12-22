import XCTest
import UIKit

/// TEMPORARY diagnostic: what colour is behind the status bar with a sheet closed, open, half dragged, over a scrolled
/// page, with the keyboard up, and under Apple's own share sheet. Prints rows of pixels from the left edge plus a picture.
final class StripProbe: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func app(_ theme: String, _ dark: Bool, _ shot: String) -> XCUIApplication {
        let a = XCUIApplication()
        a.launchArguments += ["-sample", "1", "-shot", shot, "-uitest", "1", "-theme", theme, "-dark", dark ? "1" : "0"]
        a.launch(); sleep(3)
        return a
    }
    private func el(_ a: XCUIApplication, _ id: String) -> XCUIElement { a.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func report(_ name: String, _ image: UIImage) {
        guard let cg = image.cgImage else { print("PROBE \(name) no image"); return }
        let w = 240, h = Int(Double(cg.height) * 240 / Double(cg.width))
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { b in
            let x = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            x.interpolationQuality = .medium
            x.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        let rows = [1, 4, 8, 14, 20, 26, 30, 32, 34, 36, 38, 40, 44, 50, 60, 80]
        print("PROBE \(name) " + rows.map { y in let i = (y * w + 3) * 4; return "\(y):\(px[i]),\(px[i+1]),\(px[i+2])" }.joined(separator: " "))
        let small = UIGraphicsImageRenderer(size: CGSize(width: 120, height: 260)).image { _ in image.draw(in: CGRect(x: 0, y: 0, width: 120, height: 260)) }
        if let d = small.jpegData(compressionQuality: 0.6) { print("PIC \(name) \(d.base64EncodedString())") }
    }
    private func snap(_ name: String) { report(name, XCUIScreen.main.screenshot().image) }

    /// Drags the open sheet's header down and holds it there; the picture is taken from another thread meanwhile.
    private func halfDrag(_ a: XCUIApplication, _ name: String) {
        let t = a.staticTexts["Quick actions"].firstMatch
        guard t.exists else { print("PROBE \(name) no sheet title"); return }
        let from = t.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), to = from.withOffset(CGVector(dx: 0, dy: 150))
        var shots: [UIImage] = []
        let lock = NSLock(), done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            for _ in 0..<7 { usleep(600_000); let i = XCUIScreen.main.screenshot().image; lock.lock(); shots.append(i); lock.unlock() }
            done.signal()
        }
        from.press(forDuration: 0.1, thenDragTo: to, withVelocity: 200, thenHoldForDuration: 4)
        _ = done.wait(timeout: .now() + 10)
        lock.lock(); for (i, s) in shots.enumerated() where i % 2 == 0 { report("\(name)-\(i)", s) }; lock.unlock()
    }

    func testThemes() {
        for (t, d) in [("sketch", false), ("sketchdark", true), ("paper", false), ("obsidian", true), ("amoled", true)] {
            let a = app(t, d, "today")
            snap("\(t)-closed")
            let more = el(a, "tray-more")
            guard more.waitForExistence(timeout: 15) else { print("PROBE \(t) no tray"); continue }
            more.tap(); sleep(2)
            snap("\(t)-open")
            halfDrag(a, "\(t)-half")
            sleep(1); a.terminate()
            // The page scrolled a little under the sheet, so its stuck header is showing.
            let b = app(t, d, "today")
            let c = b.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            c.press(forDuration: 0.05, thenDragTo: c.withOffset(CGVector(dx: 0, dy: -70)), withVelocity: 150, thenHoldForDuration: 0.3)
            sleep(1); snap("\(t)-scrolled")
            let m2 = el(b, "tray-more")
            if m2.isHittable { m2.tap(); sleep(2); snap("\(t)-scrolled-open") } else { print("PROBE \(t) tray hidden") }
            b.terminate()
        }
    }

    func testKeyboardAndSystemSheets() {
        for (t, d) in [("sketch", false), ("sketchdark", true)] {
            let a = app(t, d, "sheet:odo")
            let f = a.textFields.firstMatch
            if f.waitForExistence(timeout: 8) { f.tap(); sleep(2); snap("\(t)-keyboard") } else { print("PROBE \(t) no field") }
            a.terminate()
            let b = app(t, d, "sheet:trip")
            let s = b.buttons["Share"].firstMatch
            if s.waitForExistence(timeout: 8) {
                s.tap(); sleep(4); snap("\(t)-share")
                b.swipeUp(); sleep(2); snap("\(t)-share-full")
            } else { print("PROBE \(t) no share") }
            b.terminate()
        }
    }
}
