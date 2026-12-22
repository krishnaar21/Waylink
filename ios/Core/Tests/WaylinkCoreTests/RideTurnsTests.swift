import XCTest
@testable import WaylinkCore

/// Whole rides with GPS noise: the turn shown and its distance must follow the road (Krishna's ride, 12-22).
/// The same rides as Android's RideTurnsTest.
final class RideTurnsTests: XCTestCase {
    private let lat0 = 12.93, lng0 = 77.62
    private func at(_ e: Double, _ n: Double) -> (Double, Double) { (lat0 + n / 110_540, lng0 + e / (111_320 * cos(lat0 * .pi / 180))) }
    private func line(_ a: (Double, Double), _ b: (Double, Double)) -> [(Double, Double)] {
        let n = max(1, Int(hypot(b.0 - a.0, b.1 - a.1) / 20))
        return (0...n).map { i in at(a.0 + (b.0 - a.0) * Double(i) / Double(n), a.1 + (b.1 - a.1) * Double(i) / Double(n)) }
    }

    /// A small seeded generator, so a failure repeats.
    private struct Noise {
        var x: UInt64
        mutating func unit() -> Double { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return Double(x % 1_000_000) / 1_000_000 }
        mutating func gauss() -> Double { (-2 * log(max(1e-9, unit()))).squareRoot() * cos(2 * .pi * unit()) }
    }

    /// East 1200 m, a U-turn, then back west on the other side of a divider [gap] m away.
    private func rideUTurn(gap: Double, seed: UInt64, course: Bool) {
        let r = RouteFollower(line((0, 0), (1200, 0)) + line((1200, gap), (200, gap)))
        let turns = [1200, r.total]
        var rnd = Noise(x: seed &* 0x9E37_79B9_7F4A_7C15)
        func fix(_ e: Double, _ n: Double, _ head: Double) -> RouteFollower.Next {
            let p = at(e + rnd.gauss() * 4, n + rnd.gauss() * 6)
            let c = (head + rnd.gauss() * 8 + 360).truncatingRemainder(dividingBy: 360)
            return r.next(p, accuracy: 8, course: course ? c : nil, turns: turns)
        }
        for s in stride(from: 0.0, through: 1170, by: 10) {
            guard case let .on(step, m, _, re) = fix(s, 0, 90) else { return XCTFail("arrived at \(s)") }
            XCTAssertEqual(step, 0, "gap \(gap) seed \(seed): the U-turn still shows at \(s) m")
            XCTAssertEqual(m, 1200 - s, accuracy: 35, "gap \(gap) seed \(seed) at \(s) m")
            XCTAssertFalse(re)
        }
        for s in stride(from: 1180.0, through: 300, by: -10) {
            guard case let .on(step, _, left, _) = fix(s, gap, 270) else { return XCTFail("arrived at \(s) coming back") }
            if s <= 1120 {
                XCTAssertEqual(step, 1, "gap \(gap) seed \(seed): after the U-turn, at \(s) m")
                XCTAssertEqual(left, s - 200, accuracy: 35, "gap \(gap) seed \(seed) coming back at \(s) m")
            }
        }
    }

    func testUTurnStaysUntilTaken() { for gap in [0.0, 8, 12, 20] { for seed in 1...20 { rideUTurn(gap: gap, seed: UInt64(seed), course: true) } } }
    func testUTurnWithoutThePhonesHeading() { for gap in [0.0, 12, 20] { for seed in 1...20 { rideUTurn(gap: gap, seed: UInt64(seed), course: false) } } }

    /// East 400, north 300, east 300: an ordinary ride.
    private func corners() -> RouteFollower { RouteFollower(line((0, 0), (400, 0)) + line((400, 0), (400, 300)).dropFirst() + line((400, 300), (700, 300)).dropFirst()) }
    private func go(_ r: RouteFollower, _ e: Double, _ n: Double, _ head: Double?, still: Bool = false) -> (step: Int, m: Double, left: Double, reroute: Bool)? {
        if case let .on(a, b, c, d) = r.next(at(e, n), accuracy: 6, course: head, still: still, turns: [400, 700, 1000]) { return (a, b, c, d) }
        return nil
    }

    func testTurnsChangeAsEachIsTaken() {
        let r = corners()
        for s in stride(from: 0.0, through: 380, by: 10) { XCTAssertEqual(go(r, s, 0, 90)?.step, 0) }
        for s in stride(from: 10.0, through: 280, by: 10) { XCTAssertEqual(go(r, 400, s, 0)?.step, 1) }
        for s in stride(from: 410.0, through: 670, by: 10) { XCTAssertEqual(go(r, s, 300, 90)?.step, 2) }
        XCTAssertNil(go(r, 690, 300, 90), "arrived")
    }

    func testMissedTurnAsksForANewRouteAndTheDistanceKeepsMoving() {
        let r = corners()
        for s in stride(from: 0.0, through: 390, by: 10) { _ = go(r, s, 0, 90) }
        let seen = stride(from: 400.0, through: 600, by: 10).compactMap { go(r, $0, 0, 90) }
        XCTAssertTrue((1...8).contains(seen.firstIndex { $0.reroute } ?? 99))
        XCTAssertTrue(seen.suffix(8).allSatisfy(\.reroute))
        XCTAssertEqual(Set(seen.suffix(8).map { Int($0.m) }).count, 8, "the distance isn't stuck")
    }

    func testRidingBackTheWrongWayAsksForANewRoute() {
        let r = corners()
        for s in stride(from: 0.0, through: 300, by: 10) { _ = go(r, s, 0, 90) }
        XCTAssertTrue(stride(from: 300.0, through: 180, by: -10).contains { go(r, $0, 0, 270)?.reroute == true })
    }

    func testDriftAtARedLightDoesNotAskForANewRoute() {
        let r = corners()
        for s in stride(from: 0.0, through: 200, by: 10) { _ = go(r, s, 0, 90) }
        for _ in 0..<30 { XCTAssertEqual(go(r, 200, 90, nil, still: true)?.reroute, false) }
        XCTAssertEqual(go(r, 220, 0, 90)?.m ?? 0, 180, accuracy: 15)
    }

    func testCatchesUpAfterAGpsGap() {
        let r = corners()
        for s in stride(from: 0.0, through: 100, by: 10) { _ = go(r, s, 0, 90) }
        _ = go(r, 500, 300, 90)
        let p = go(r, 512, 300, 90)
        XCTAssertEqual(p?.step, 2)
        XCTAssertEqual(p?.left ?? 0, 188, accuracy: 15)
    }

    func testASlowLinkSendsTheNewestTurn() {
        var box = Outbox()
        for i in 1...50 { box.put("tbt", [UInt8(i)], slot: "tbt"); if i % 6 == 0 { box.put("general", [UInt8(i)], slot: "status") } }
        XCTAssertEqual(box.count, 2)
        XCTAssertEqual(box.next()?.bytes, [50])
        XCTAssertEqual(box.next()?.bytes, [48])
        XCTAssertTrue(box.isEmpty)
    }

    func testAlertsAreAllKeptAndNothingStarves() {
        var box = Outbox()
        box.put("tbt", [1], slot: "tbt"); box.put("alerts", [2], slot: nil); box.put("alerts", [3], slot: nil); box.put("tbt", [4], slot: "tbt")
        XCTAssertEqual([box.next(), box.next(), box.next()].map { $0?.bytes ?? [] }, [[4], [2], [3]])
    }

    func testBatteryOnlyLooksEmptyWhenItIs() {
        XCTAssertEqual([0, 9, 10, 24, 39, 40, 69, 70, 100].map { Int(ClusterProtocol.generalV2($0)[1] >> 4) & 3 }, [0, 0, 1, 1, 1, 2, 2, 3, 3])
        XCTAssertEqual([5, 10, 24, 30, 55, 80].map { Int(ClusterProtocol.generalLegacy($0, callState: 0, callerName: nil, missedCallCount: 0)[1] >> 3) & 7 }, [0, 1, 1, 2, 3, 4])
    }
}
