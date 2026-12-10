import XCTest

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
        for t in ["route", "trips", "alerts", "settings", "today"] {
            let tab = el(app, "tab-\(t)")
            need(tab.waitForExistence(timeout: 20), "\(t) tab missing", app)
            need(tab.isHittable, "\(t) tab not hittable", app)
            tab.tap()
            need(el(app, "tab-\(t)").isSelected, "\(t) tab didn't select", app)
        }
        let fab = el(app, "fab")
        need(fab.waitForExistence(timeout: 5), "+ button missing", app)
        need(fab.isHittable, "+ button not hittable", app)
        fab.tap()
        let ride = app.staticTexts["Ride mode"].firstMatch
        need(ride.waitForExistence(timeout: 5), "Quick actions sheet didn't open", app)
        ride.tap()
        need(el(app, "ride-leave").waitForExistence(timeout: 5), "Ride mode didn't open", app)
    }

    /// Settings groups open their own page, and the back button returns to Settings.
    func testSettingsGroups() {
        let app = launch()
        let tab = el(app, "tab-settings")
        need(tab.waitForExistence(timeout: 20), "settings tab missing", app)
        tab.tap()
        let riding = app.staticTexts["Riding"].firstMatch
        need(riding.waitForExistence(timeout: 5), "Riding row missing", app)
        riding.tap()
        need(app.staticTexts["Crash detection"].firstMatch.waitForExistence(timeout: 5), "Riding page didn't open", app)
        app.buttons["Back"].firstMatch.tap()
        need(app.staticTexts["Look & sound"].firstMatch.waitForExistence(timeout: 5), "Back didn't return to Settings", app)
    }
}
