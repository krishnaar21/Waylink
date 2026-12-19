import XCTest
@testable import WaylinkCore

/// Apple's step words are the turn at the END of the step's line. Riding up to a left must show the left, not the
/// right after it (Krishna's ride, 12-19: "if I have to turn left it shows right").
final class AppleStepsTests: XCTestCase {
    private let lat0 = 12.9300, lng0 = 77.6200
    private func east(_ p: (Double, Double), _ m: Double) -> (Double, Double) { (p.0, p.1 + m / (111_195 * cos(p.0 * .pi / 180))) }
    private func north(_ p: (Double, Double), _ m: Double) -> (Double, Double) { (p.0 + m / 111_195, p.1) }
    private func line(_ a: (Double, Double), _ step: ((Double, Double), Double) -> (Double, Double), _ m: Double) -> [(Double, Double)] {
        (0...10).map { step(a, m * Double($0) / 10) }
    }

    /// East 500 m, left (north) 300 m, right (east) 200 m: shaped like Apple's answer for a real Bengaluru ride.
    private func ride(firstWords: String = "Turn left onto 7th Cross Road") -> ([AppleSteps.In], [(Double, Double)], [Double]) {
        let a = (lat0, lng0)
        let l1 = line(a, east, 500)
        let l2 = line(l1.last!, north, 300)
        let l3 = line(l2.last!, east, 200)
        let steps = [
            AppleSteps.In(words: "", meters: 0, line: [a]),
            AppleSteps.In(words: firstWords, meters: 500, line: l1),
            AppleSteps.In(words: "Turn right onto 1st Main Rd", meters: 300, line: l2),
            AppleSteps.In(words: "Arrive at the destination", meters: 200, line: l3),
        ]
        var route = l1; route += l2.dropFirst(); route += l3.dropFirst()
        var cum = [0.0]
        for i in 1..<route.count { cum.append(cum[i - 1] + TurnShape.meters(route[i - 1], route[i])) }
        return (steps, route, cum)
    }

    func testEachTurnSitsWhereItHappens() {
        let (steps, route, cum) = ride()
        let out = AppleSteps.place(steps, route: route, cum: cum)
        XCTAssertEqual(out.map(\.maneuver), ["TURN_LEFT", "TURN_RIGHT", "DESTINATION_REACHED"])
        XCTAssertEqual(out[0].at, 500, accuracy: 3)
        XCTAssertEqual(out[1].at, 800, accuracy: 3)
        XCTAssertEqual(out[2].at, 1000, accuracy: 3)
        XCTAssertEqual(out[0].street, "7th Cross Road")
        // The left is at the corner where the road turns north, not back at the start.
        XCTAssertEqual(out[0].lat, route[10].0, accuracy: 1e-6); XCTAssertEqual(out[0].lng, route[10].1, accuracy: 1e-6)
    }

    func testAngleIsReadAtTheEndOfTheStep() {
        // No side in the words: the road's own bend at the end of the line (east, then north) says left.
        let (steps, route, cum) = ride(firstWords: "Continue onto 7th Cross Road")
        XCTAssertEqual(AppleSteps.place(steps, route: route, cum: cum).first?.maneuver, "TURN_LEFT")
    }
}
