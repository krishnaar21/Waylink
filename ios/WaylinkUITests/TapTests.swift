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

    func testTabsAndQuickActions() {
        let app = launch()
        for name in ["Route", "Rides", "Alerts", "Settings", "Today"] {
            let tab = app.buttons[name].firstMatch
            XCTAssertTrue(tab.waitForExistence(timeout: 10), "\(name) tab missing")
            XCTAssertTrue(tab.isHittable, "\(name) tab not hittable")
            tab.tap()
            XCTAssertTrue(tab.isSelected || app.buttons[name].firstMatch.isSelected, "\(name) tab didn't select")
        }
        let fab = app.buttons["Quick actions"].firstMatch
        XCTAssertTrue(fab.waitForExistence(timeout: 5), "+ button missing")
        XCTAssertTrue(fab.isHittable, "+ button not hittable")
        fab.tap()
        XCTAssertTrue(app.staticTexts["Ride mode"].firstMatch.waitForExistence(timeout: 5), "Quick actions sheet didn't open")
        app.staticTexts["Ride mode"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Hold anywhere to leave"].firstMatch.waitForExistence(timeout: 5), "Ride mode didn't open")
    }
}
