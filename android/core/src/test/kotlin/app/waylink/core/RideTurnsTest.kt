package app.waylink.core

import java.util.Random
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Whole rides with GPS noise: the turn shown and its distance must follow the road (Krishna's ride, 12-22). */
class RideTurnsTest {
    private val lat0 = 12.93; private val lng0 = 77.62
    private fun at(e: Double, n: Double) = (lat0 + n / 110_540.0) to (lng0 + e / (111_320.0 * cos(lat0 * PI / 180)))
    private fun line(a: Pair<Double, Double>, b: Pair<Double, Double>, step: Double = 20.0): List<Pair<Double, Double>> {
        val n = (Math.hypot(b.first - a.first, b.second - a.second) / step).toInt().coerceAtLeast(1)
        return (0..n).map { (a.first + (b.first - a.first) * it / n) to (a.second + (b.second - a.second) * it / n) }
    }

    /** East 1200 m, a U-turn, then back west on the other side of a divider [gap] m away. */
    private fun uTurn(gap: Double): WayRoute {
        val xy = line(0.0 to 0.0, 1200.0 to 0.0) + line(1200.0 to gap, 200.0 to gap)
        val end = at(200.0, gap)
        return WayRoute(end.first, end.second, "Home", xy.map { at(it.first, it.second) }, 200.0, "",
            listOf(WayStep("U_TURN_RIGHT", 0, "Make a U-turn", "", 1200.0, 0.0, 0.0), WayStep("DESTINATION_REACHED", 0, "Arrive at Home", "", 9e9, 0.0, 0.0)))
    }

    private fun rideUTurn(gap: Double, seed: Long, course: Boolean) {
        val r = uTurn(gap); val rnd = Random(seed)
        fun fix(e: Double, n: Double, head: Double) = at(e + rnd.nextGaussian() * 4, n + rnd.nextGaussian() * 6)
            .let { r.update(it.first, it.second, 8.0, if (course) (head + rnd.nextGaussian() * 8 + 360) % 360 else null) }
        for (s in 0..1170 step 10) {
            val p = fix(s.toDouble(), 0.0, 90.0) as WayRoute.Progress.On
            assertEquals(0, p.step, "gap $gap seed $seed: the U-turn still shows at $s m")
            assertTrue(abs(p.stepMeters - (1200 - s)) < 35, "gap $gap seed $seed: at $s m it says ${p.stepMeters}")
            assertFalse(p.reroute, "gap $gap seed $seed: no new route at $s m")
        }
        var last: WayRoute.Progress = WayRoute.Progress.Arrived
        for (s in 1180 downTo 300 step 10) {
            last = fix(s.toDouble(), gap, 270.0)
            val p = last as WayRoute.Progress.On
            if (s <= 1120) {
                assertEquals(1, p.step, "gap $gap seed $seed: after the U-turn, at $s m")
                assertTrue(abs(p.totalMeters - (s - 200)) < 35, "gap $gap seed $seed: ${s - 200} m left, says ${p.totalMeters}")
            }
        }
    }

    @Test fun uTurnStaysUntilTaken() { for (gap in listOf(0.0, 8.0, 12.0, 20.0)) for (seed in 1L..40L) rideUTurn(gap, seed, course = true) }
    @Test fun uTurnWithoutThePhonesHeading() { for (gap in listOf(0.0, 12.0, 20.0)) for (seed in 1L..40L) rideUTurn(gap, seed, course = false) }

    /** East 400, north 300, east 300: an ordinary ride. */
    private fun corners(): WayRoute {
        val xy = line(0.0 to 0.0, 400.0 to 0.0) + line(400.0 to 0.0, 400.0 to 300.0).drop(1) + line(400.0 to 300.0, 700.0 to 300.0).drop(1)
        val end = at(700.0, 300.0)
        return WayRoute(end.first, end.second, "Home", xy.map { at(it.first, it.second) }, 100.0, "",
            listOf(WayStep("TURN_LEFT", 0, "Turn left", "", 400.0, 0.0, 0.0), WayStep("TURN_RIGHT", 0, "Turn right", "", 700.0, 0.0, 0.0), WayStep("DESTINATION_REACHED", 0, "Arrive", "", 9e9, 0.0, 0.0)))
    }
    private fun WayRoute.go(e: Double, n: Double, head: Double? = null, still: Boolean = false) = at(e, n).let { update(it.first, it.second, 6.0, head, still) }

    @Test fun turnsChangeAsEachIsTaken() {
        val r = corners()
        for (s in 0..380 step 10) assertEquals(0, (r.go(s.toDouble(), 0.0, 90.0) as WayRoute.Progress.On).step)
        for (s in 10..280 step 10) assertEquals(1, (r.go(400.0, s.toDouble(), 0.0) as WayRoute.Progress.On).step)
        for (s in 410..670 step 10) assertEquals(2, (r.go(s.toDouble(), 300.0, 90.0) as WayRoute.Progress.On).step)
        assertEquals(WayRoute.Progress.Arrived, r.go(690.0, 300.0, 90.0))
    }

    @Test fun missedTurnAsksForANewRouteAndTheDistanceKeepsMoving() {
        val r = corners()
        for (s in 0..390 step 10) r.go(s.toDouble(), 0.0, 90.0)
        val seen = (400..600 step 10).map { r.go(it.toDouble(), 0.0, 90.0) as WayRoute.Progress.On }
        assertTrue(seen.indexOfFirst { it.reroute } in 1..8, "asks within 80 m of the missed turn")
        assertTrue(seen.takeLast(8).all { it.reroute }, "keeps asking until a route comes")
        assertEquals(8, seen.takeLast(8).map { it.stepMeters.toInt() }.toSet().size, "the distance isn't stuck")
    }

    @Test fun ridingBackTheWrongWayAsksForANewRoute() {
        val r = corners()
        for (s in 0..300 step 10) r.go(s.toDouble(), 0.0, 90.0)
        assertTrue((300 downTo 180 step 10).any { (r.go(it.toDouble(), 0.0, 270.0) as WayRoute.Progress.On).reroute })
    }

    @Test fun driftAtARedLightDoesNotAskForANewRoute() {
        val r = corners()
        for (s in 0..200 step 10) r.go(s.toDouble(), 0.0, 90.0)
        repeat(30) { assertFalse((r.go(200.0, 90.0, null, still = true) as WayRoute.Progress.On).reroute) }
        assertTrue(abs((r.go(220.0, 0.0, 90.0) as WayRoute.Progress.On).stepMeters - 180) < 15)
    }

    @Test fun catchesUpAfterAGpsGap() {
        val r = corners()
        for (s in 0..100 step 10) r.go(s.toDouble(), 0.0, 90.0)
        r.go(500.0, 300.0, 90.0)
        val p = r.go(512.0, 300.0, 90.0) as WayRoute.Progress.On
        assertEquals(2, p.step)
        assertTrue(abs(p.totalMeters - 188) < 15, "${p.totalMeters}")
    }

    // ---------- What reaches the bike ----------
    @Test fun aSlowLinkSendsTheNewestTurn() {
        val box = Outbox()
        for (i in 1..50) { box.put("tbt", byteArrayOf(i.toByte()), "tbt"); if (i % 6 == 0) box.put("general", byteArrayOf(i.toByte()), "status") }
        assertEquals(2, box.size)
        assertEquals(50, box.next()!!.bytes[0].toInt())
        assertEquals(48, box.next()!!.bytes[0].toInt())
        assertTrue(box.isEmpty)
    }

    @Test fun alertsAreAllKeptAndNothingStarves() {
        val box = Outbox()
        box.put("tbt", byteArrayOf(1), "tbt"); box.put("alerts", byteArrayOf(2), null); box.put("alerts", byteArrayOf(3), null); box.put("tbt", byteArrayOf(4), "tbt")
        assertEquals(listOf(4, 2, 3), generateSequence { box.next() }.map { it.bytes[0].toInt() }.toList())
    }

    @Test fun batteryOnlyLooksEmptyWhenItIs() {
        fun bars(p: Int) = (Protocol.generalV2(p)[1].toInt() shr 4) and 3
        assertEquals(listOf(0, 0, 1, 1, 1, 2, 2, 3, 3), listOf(0, 9, 10, 24, 39, 40, 69, 70, 100).map(::bars))
        fun old(p: Int) = (Protocol.generalLegacy(p, 0, null, 0)[1].toInt() shr 3) and 7
        assertEquals(listOf(0, 1, 1, 2, 3, 4), listOf(5, 10, 24, 30, 55, 80).map(::old))
    }
}
