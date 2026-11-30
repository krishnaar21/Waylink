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
    func testAttention() {
        XCTAssertEqual(ShortTurn.attention(maneuver: "ROUNDABOUT_RIGHT", exit: 3, name: "Gowrelly Rd", meters: 250), .init(lead: "Take exit 3", name: "for Gowrelly Rd"))
        XCTAssertNil(ShortTurn.attention(maneuver: "ROUNDABOUT_RIGHT", exit: 3, name: "", meters: 900))
        XCTAssertEqual(ShortTurn.attention(maneuver: "KEEP_LEFT", exit: 0, name: "NH 65", meters: 300), .init(lead: "Keep left", name: "for NH 65"))
        XCTAssertNil(ShortTurn.attention(maneuver: "TURN_LEFT", exit: 0, name: "", meters: 300))
        XCTAssertEqual(ShortTurn.attention(maneuver: "TURN_LEFT", exit: 0, name: "", meters: 100), .init(lead: "Turn left now", name: ""))
    }
    func testFlyover() {
        XCTAssertEqual(ShortTurn.attention(maneuver: "KEEP_RIGHT", exit: 0, name: "Mehdipatnam Flyover", meters: 300, say: "Keep right onto Mehdipatnam Flyover"),
                       .init(lead: "Take the flyover", name: "Keep right to go up"))
        XCTAssertEqual(ShortTurn.attention(maneuver: "KEEP_LEFT", exit: 0, name: "NH 44 Service Rd", meters: 300, say: "Keep left onto NH 44 Service Road"),
                       .init(lead: "Stay below", name: "Keep left for the service road"))
        XCTAssertEqual(ShortTurn.attention(maneuver: "STRAIGHT", exit: 0, name: "", meters: 200, say: "Continue onto the flyover"),
                       .init(lead: "Take the flyover", name: "Stay in the lane going up"))
    }
}
