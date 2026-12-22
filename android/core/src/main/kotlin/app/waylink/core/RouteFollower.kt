package app.waylink.core

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * Places the rider's GPS fixes on a planned route. Shared rules with the iPhone app (RouteFollower.swift); change both.
 *
 * The first version took the nearest bit of line and never let the distance ridden go down. Before a U-turn the way
 * back runs metres away from the way there, so one ordinary GPS wobble jumped the rider past the turn, and the turn
 * and its distance then froze for the rest of the road (Krishna's ride, 12-22). So now:
 *  - a bit of road only counts when it runs the way the rider is heading;
 *  - it must be about as far along as the rider can have come since the last fix;
 *  - a wrong match can be taken back, as the distance ridden may also go down;
 *  - off the line, or riding against it, asks for a new route, and the distance keeps moving until that comes.
 */
class RouteFollower(private val pts: List<Pair<Double, Double>>) {
    /** [along] is metres from the start; [astray] how far the rider has gone since leaving the line, 0 when on it. */
    data class Place(val along: Double, val astray: Double, val reroute: Boolean) { val onRoute get() = astray == 0.0 && !reroute }

    private class Hit(val off: Double, val at: Double, val score: Double)

    private val cum = DoubleArray(pts.size).also { c -> for (i in 1 until pts.size) c[i] = c[i - 1] + Geo.meters(pts[i - 1], pts[i]) }
    private val dirs = DoubleArray(max(0, pts.size - 1)) { bearing(pts[it], pts[it + 1]) }
    val total: Double = if (pts.size > 1) cum.last() else 0.0

    var along = 0.0; private set
    /** The way the rider is heading, 0–360 from north; null until they have moved. */
    var heading: Double? = null; private set
    private var headFrom: Pair<Double, Double>? = null
    /** The last fix that was on the line. */
    private var lastOn: Pair<Double, Double>? = null
    private var offLine = 0
    private var against = 0
    private var againstFrom: Pair<Double, Double>? = null
    private var farHit: Double? = null

    /**
     * One GPS fix. [course] is the phone's own heading, given only when moving fast enough to trust it; without it the
     * heading comes from how the fixes move. [still] (stopped at a light) never asks for a new route: GPS drifts then.
     */
    fun update(p: Pair<Double, Double>, accuracy: Double, course: Double? = null, still: Boolean = false): Place {
        if (pts.size < 2) return Place(0.0, 0.0, false)
        head(p, accuracy, course)
        val slack = (accuracy * 1.5).coerceIn(40.0, 100.0)
        val moved = lastOn?.let { Geo.meters(it, p) } ?: 0.0
        val near = best(p, slack, along - BACK, along + AHEAD + moved * 2, along + moved, 0.05)
        var at = near?.at
        if (near == null) {
            // Not where the rider should be: look along the whole route (a long GPS gap, or a shortcut that rejoins it).
            // Believed once two fixes in a row agree (or at once on the first fix).
            val far = best(p, slack, 0.0, total, along + moved, 0.002)
            val before = farHit
            farHit = far?.at
            if (far != null && (lastOn == null || (before != null && abs(far.at - before) < 80))) at = far.at
        } else farHit = null

        if (at != null) {
            // A few metres back is GPS wobble, more is real.
            if (at > along || along - at >= WOBBLE) along = at
            lastOn = p; offLine = 0; against = 0; againstFrom = null; farHit = null
            return Place(along, 0.0, false)
        }
        if (still) return Place(along, 0.0, false)
        if (best(p, slack, 0.0, total, along, 0.0, anyWay = true) == null) { offLine++; against = 0; againstFrom = null }
        else { offLine = 0; against++; if (againstFrom == null) againstFrom = p }
        val wrongWay = against >= 5 && againstFrom?.let { Geo.meters(it, p) >= 40 } == true
        val lost = offLine >= 3 || wrongWay
        return Place(along, if (lost) max(1.0, moved) else 0.0, lost)
    }

    private fun head(p: Pair<Double, Double>, accuracy: Double, course: Double?) {
        val from = headFrom
        if (course != null) { heading = course; headFrom = p }
        else if (from == null) headFrom = p
        else if (Geo.meters(from, p) >= (accuracy * 3).coerceIn(24.0, 60.0)) { heading = bearing(from, p); headFrom = p }
    }

    /** The best bit of line between [lo] and [hi] metres along, within [slack] of p and running the rider's way. */
    private fun best(p: Pair<Double, Double>, slack: Double, lo: Double, hi: Double, expected: Double, pull: Double, anyWay: Boolean = false): Hit? {
        var hit: Hit? = null
        for (i in dirs.indices) {
            if (cum[i + 1] < lo) continue
            if (cum[i] > hi) break
            if (cum[i + 1] - cum[i] < 0.01) continue
            var cost = 0.0
            val h = heading
            if (h != null && !anyWay) {
                val turn = apart(h, dirs[i])
                if (turn > 110) continue
                cost = max(0.0, turn - 50) * 0.3
            }
            val (d, t) = project(p, pts[i], pts[i + 1])
            if (d > slack) continue
            val at = cum[i] + t * (cum[i + 1] - cum[i])
            if (at < lo || at > hi) continue
            val score = d + cost + abs(at - expected) * pull
            if (hit == null || score < hit.score) hit = Hit(d, at, score)
        }
        return hit
    }

    /** Distance from p to the segment a–b in metres, and how far along it (0–1) the closest point is. */
    private fun project(p: Pair<Double, Double>, a: Pair<Double, Double>, b: Pair<Double, Double>): Pair<Double, Double> {
        val k = cos(a.first * PI / 180) * 111_320.0; val m = 110_540.0
        val bx = (b.second - a.second) * k; val by = (b.first - a.first) * m
        val px = (p.second - a.second) * k; val py = (p.first - a.first) * m
        val len2 = bx * bx + by * by
        val t = if (len2 > 0) ((px * bx + py * by) / len2).coerceIn(0.0, 1.0) else 0.0
        val dx = px - t * bx; val dy = py - t * by
        return sqrt(dx * dx + dy * dy) to t
    }

    companion object {
        private const val BACK = 60.0
        private const val AHEAD = 150.0
        private const val WOBBLE = 12.0

        /** The compass direction from a to b, 0–360. */
        fun bearing(a: Pair<Double, Double>, b: Pair<Double, Double>): Double {
            val e = (b.second - a.second) * cos(a.first * PI / 180); val n = b.first - a.first
            return (kotlin.math.atan2(e, n) * 180 / PI + 360) % 360
        }

        /** The angle between two directions, 0–180. */
        fun apart(a: Double, b: Double): Double { val d = abs(a - b) % 360; return if (d > 180) 360 - d else d }
    }
}
