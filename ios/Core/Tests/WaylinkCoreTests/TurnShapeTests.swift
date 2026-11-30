import XCTest
@testable import WaylinkCore

/// Waylink's own iPhone navigation reads the cluster arrow from Apple's step words and the road's angle.
final class TurnShapeTests: XCTestCase {
    func testWordsWin() {
        XCTAssertEqual(TurnShape.maneuver("Turn right onto MG Road", turn: -80).0, "TURN_RIGHT")
        XCTAssertEqual(TurnShape.maneuver("Keep left at the fork", turn: nil).0, "KEEP_LEFT")
        XCTAssertEqual(TurnShape.maneuver("Slight left toward NH 44", turn: nil).0, "TURN_SLIGHT_LEFT")
        XCTAssertEqual(TurnShape.maneuver("Take the exit on the right", turn: nil).0, "RAMP_RIGHT")
        XCTAssertEqual(TurnShape.maneuver("Arrive at the destination", turn: 10).0, "DESTINATION_REACHED")
        XCTAssertEqual(TurnShape.maneuver("Make a U-turn", turn: nil).0, "U_TURN_RIGHT")
    }

    func testRoundaboutExit() {
        let a = TurnShape.maneuver("At the roundabout, take the 3rd exit onto Hosur Road", turn: 60)
        XCTAssertEqual(a.0, "ROUNDABOUT_RIGHT"); XCTAssertEqual(a.1, 3)
        let b = TurnShape.maneuver("At the roundabout, take the second exit", turn: -40)
        XCTAssertEqual(b.0, "ROUNDABOUT_LEFT"); XCTAssertEqual(b.1, 2)
        // No number in the words: keeping left, a right turn at a circle is the third exit.
        let c = TurnShape.maneuver("At the traffic circle, turn right at Ambedkar Circle onto Gowrelly Road", turn: 85)
        XCTAssertEqual(c.0, "ROUNDABOUT_RIGHT"); XCTAssertEqual(c.1, 3)
        XCTAssertEqual(TurnShape.maneuver("At the roundabout, turn left", turn: -80).1, 1)
        XCTAssertEqual(TurnShape.maneuver("At the roundabout, turn left", turn: -80, leftHand: false).1, 3)
    }

    func testStreetNamesDontSteer() {
        XCTAssertEqual(TurnShape.maneuver("Turn left onto Right Bank Road", turn: -90).0, "TURN_LEFT")
        XCTAssertEqual(TurnShape.maneuver("Turn right toward Leftbank", turn: 90).0, "TURN_RIGHT")
    }

    func testAngleWhenWordsDontSay() {
        XCTAssertEqual(TurnShape.maneuver("Continue on Ring Road", turn: 5).0, "STRAIGHT")
        XCTAssertEqual(TurnShape.maneuver("Proceed", turn: 30).0, "TURN_SLIGHT_RIGHT")
        XCTAssertEqual(TurnShape.maneuver("Proceed", turn: -90).0, "TURN_LEFT")
        XCTAssertEqual(TurnShape.maneuver("Proceed", turn: 150).0, "TURN_SHARP_RIGHT")
    }

    func testGeometry() {
        XCTAssertEqual(TurnShape.bearing((12.97, 77.59), (12.98, 77.59)), 0, accuracy: 0.5)
        XCTAssertEqual(TurnShape.bearing((12.97, 77.59), (12.97, 77.60)), 90, accuracy: 0.5)
        XCTAssertEqual(TurnShape.delta(350, 10), 20, accuracy: 0.001)
        XCTAssertEqual(TurnShape.delta(10, 350), -20, accuracy: 0.001)
        XCTAssertEqual(TurnShape.meters((12.97, 77.59), (12.98, 77.59)), 1112, accuracy: 3)
        XCTAssertEqual(TurnShape.street("Turn right onto MG Road."), "MG Road")
    }
}
