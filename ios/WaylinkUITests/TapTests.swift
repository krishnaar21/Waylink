import XCTest
import UIKit

/// Taps the things riders tap most, on a real simulator, so a layout change that leaves them dead fails CI.
final class TapTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-sample", "1", "-shot", "today", "-uitest", "1"]
        app.launch()
        return app
    }

    /// Any element with this identifier, whatever type SwiftUI gave it.
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// On a miss, prints what the app shows, between markers CI picks out of the log.
    private func need(_ ok: Bool, _ what: String, _ app: XCUIApplication) {
        if !ok { print("UITREE-BEGIN\n\(app.debugDescription)\nUITREE-END") }
        XCTAssertTrue(ok, what)
    }

    func testTabsAndQuickActions() {
        let app = launch()
        for t in ["ride", "bike", "today"] {
            let tab = el(app, "tab-\(t)")
            need(tab.waitForExistence(timeout: 20), "\(t) tab missing", app)
            need(tab.isHittable, "\(t) tab not hittable", app)
            tab.tap()
            need(el(app, "tab-\(t)").isSelected, "\(t) tab didn't select", app)
        }
        // Quick actions open from More in the bike card; Today's round button is search (2026-12-13).
        let all = el(app, "tray-more")
        need(all.waitForExistence(timeout: 5), "More tile missing", app)
        need(all.isHittable, "More tile not hittable", app)
        all.tap()
        need(app.staticTexts["Quick actions"].firstMatch.waitForExistence(timeout: 5), "Quick actions sheet didn't open", app)
        // Ride mode moved to Today's tray (2026-12-13); the sheet keeps the rest.
        need(el(app, "quick-sos").waitForExistence(timeout: 5), "SOS missing in the sheet", app)
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let img = app.screenshot().image
        let w: CGFloat = 480, h = img.size.height * w / img.size.width
        let small = UIGraphicsImageRenderer(size: CGSize(width: w, height: h)).image { _ in img.draw(in: CGRect(x: 0, y: 0, width: w, height: h)) }
        if let d = small.jpegData(compressionQuality: 0.7) { print("IMG \(name).png \(d.base64EncodedString())") }
    }

    /// Settings groups open their own page, and the back button returns to Settings.
    func testSettingsGroups() {
        let app = launch()
        // Settings sits in the round button at the bar's end on every tab but Today.
        let ride = el(app, "tab-ride")
        need(ride.waitForExistence(timeout: 20), "ride tab missing", app)
        ride.tap()
        let tab = el(app, "tab-settings")
        need(tab.waitForExistence(timeout: 20), "settings tab missing", app)
        tab.tap()
        let riding = app.staticTexts["Riding"].firstMatch
        need(riding.waitForExistence(timeout: 5), "Riding row missing", app)
        // The whole Settings page for review: the top, then scrolled to the end, as small JPEGs in the CI log.
        shot(app, "settings-top")
        app.swipeUp(); app.swipeUp()
        shot(app, "settings-end")
        app.swipeDown(); app.swipeDown()
        riding.tap()
        need(app.staticTexts["Crash detection"].firstMatch.waitForExistence(timeout: 5), "Riding page didn't open", app)
        app.buttons["Back"].firstMatch.tap()
        need(app.staticTexts["Data & region"].firstMatch.waitForExistence(timeout: 5), "Back didn't return to Settings", app)
    }
}
