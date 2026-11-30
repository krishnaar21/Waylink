import XCTest
@testable import WaylinkCore

/// Turn words cut down for a glance while riding.
final class ShortTurnTests: XCTestCase {
    func testRoundaboutKeepsTheRoad() {
        let p = ShortTurn.parts("At the traffic circle, turn right at Ambedkar Circle onto Gowrelly Pratap Singaram Road", maneuver: "ROUNDABOUT_RIGHT", exit: 3)
        XCTAssertEqual(p, .init(lead: "Exit 3 onto", name: "Gowrelly Pratap Singaram Rd"))
    }
    func testPlainTurns() {
        XCTAssertEqual(ShortTurn.parts("Turn left onto ORR Service Road", maneuver: "TURN_LEFT"), .init(lead: "Turn left onto", name: "ORR Service Rd"))
        XCTAssertEqual(ShortTurn.parts("Bear right", maneuver: "TURN_SLIGHT_RIGHT"), .init(lead: "Slight right", name: ""))
        XCTAssertEqual(ShortTurn.parts("Keep left toward National Highway 65", maneuver: "KEEP_LEFT"), .init(lead: "Keep left to", name: "NH 65"))
        XCTAssertEqual(ShortTurn.parts("Turn right at Ambedkar Circle", maneuver: "TURN_RIGHT"), .init(lead: "Turn right at", name: "Ambedkar Circle"))
    }
    func testArrival() {
        XCTAssertEqual(ShortTurn.parts("Arrive at Charminar", maneuver: "DESTINATION_REACHED"), .init(lead: "Arrive at", name: "Charminar"))
    }
}
