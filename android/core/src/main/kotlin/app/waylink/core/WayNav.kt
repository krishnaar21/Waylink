package app.waylink.core

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Waylink's own turn-by-turn ("Ride with Waylink"). The route comes from OSRM on OpenStreetMap data, served free and
 * without a key by FOSSGIS (routing.openstreetmap.de). Each OSRM step says its turn as a type and a direction
 * ("turn" + "slight left", "roundabout" + exit 3), so the cluster arrow is exact rather than guessed from words.
 * This file turns that answer into steps and follows the rider's GPS along the line.
 */
object Geo {
    /** Great-circle distance in metres. */
    fun meters(a: Pair<Double, Double>, b: Pair<Double, Double>): Double {
        val r = PI / 180
        val dLa = (b.first - a.first) * r; val dLo = (b.second - a.second) * r
        val h = sin(dLa / 2) * sin(dLa / 2) + cos(a.first * r) * cos(b.first * r) * sin(dLo / 2) * sin(dLo / 2)
        return 6_371_000 * 2 * atan2(sqrt(h), sqrt(1 - h))
    }

    /** Google's encoded polyline (OSRM's polyline6 when [precision] is 6), as (lat, lng) pairs. */
    fun decode(s: String, precision: Int = 6): List<Pair<Double, Double>> {
        val k = Math.pow(10.0, precision.toDouble())
        val out = ArrayList<Pair<Double, Double>>()
        var i = 0; var lat = 0L; var lng = 0L
        fun next(): Long {
            var shift = 0; var result = 0L
            while (i < s.length) {
                val b = s[i++].code - 63
                result = result or ((b and 0x1f).toLong() shl shift)
                shift += 5
                if (b < 0x20) break
            }
            return if (result and 1L != 0L) (result shr 1).inv() else result shr 1
        }
        while (i < s.length) {
            lat += next()
            lng += next()
            out += lat / k to lng / k
        }
        return out
    }

    /** Traffic keeps left here, so a U-turn swings right and roundabouts run clockwise. */
    fun leftHand(country: String): Boolean = country.uppercase() in setOf(
        "IN", "GB", "AU", "NZ", "JP", "LK", "NP", "BD", "PK", "ZA", "MY", "SG", "ID", "TH", "KE", "IE", "HK", "BT", "MV", "UG", "TZ",
    )
}

/** One turn on a planned route: the cluster maneuver key, roundabout exit, the words, the road, and where it is. */
data class WayStep(
    val maneuver: String, val exit: Int, val say: String, val street: String,
    /** Metres from the start of the route. */
    val at: Double,
    val lat: Double = 0.0, val lng: Double = 0.0,
)

/** OSRM's step type and direction to a cluster maneuver key, roundabout exit and plain words. Null for steps that aren't turns. */
object OsrmTurn {
    fun of(type: String, modifier: String?, exit: Int?, road: String, leftHand: Boolean = true, ferry: Boolean = false): Triple<String, Int, String>? {
        val m = modifier ?: "straight"
        val side = when { m.contains("left") -> "LEFT"; m.contains("right") -> "RIGHT"; else -> null }
        val onto = if (road.isBlank()) "" else " onto $road"
        fun turn(): Pair<String, String> = when (m) {
            "uturn" -> "U_TURN_${if (leftHand) "RIGHT" else "LEFT"}" to "Make a U-turn$onto"
            "sharp left", "sharp right" -> "TURN_SHARP_$side" to "Sharp ${side!!.lowercase()}$onto"
            "slight left", "slight right" -> "TURN_SLIGHT_$side" to "Slight ${side!!.lowercase()}$onto"
            "left", "right" -> "TURN_$side" to "Turn ${side!!.lowercase()}$onto"
            else -> "STRAIGHT" to (if (road.isBlank()) "Continue straight" else "Continue onto $road")
        }
        if (ferry && type != "arrive") return Triple("FERRY", 0, "Take the ferry$onto")
        return when (type) {
            "depart", "notification", "exit roundabout", "exit rotary", "use lane" -> null
            "arrive" -> Triple("DESTINATION_REACHED", 0, "Arrive")
            "roundabout", "rotary", "roundabout turn" -> {
                val n = (exit ?: 0).coerceIn(0, 7)
                val key = "ROUNDABOUT_${side ?: "LEFT"}"
                if (n > 0) Triple(key, n, "At the roundabout, take the ${ordinal(n)} exit$onto") else Triple(key, 1, "At the roundabout, turn ${side?.lowercase() ?: "straight"}$onto")
            }
            "fork" -> if (side != null) Triple("FORK_$side", 0, "Keep ${side.lowercase()} at the fork$onto") else Triple("STRAIGHT", 0, "Continue straight$onto")
            "merge" -> Triple("MERGE", 0, "Merge$onto")
            "on ramp" -> Triple("RAMP_${side ?: if (leftHand) "LEFT" else "RIGHT"}", 0, "Take the ramp$onto")
            "off ramp" -> Triple("RAMP_${side ?: if (leftHand) "LEFT" else "RIGHT"}", 0, "Take the exit$onto")
            "end of road" -> { val (k, w) = turn(); Triple(k, 0, "At the end of the road, ${w.replaceFirstChar { it.lowercase() }}") }
            "new name", "continue" -> if (m == "uturn") { val (k, w) = turn(); Triple(k, 0, w) }
                else if (side == null || m == "straight") Triple("STRAIGHT", 0, if (road.isBlank()) "Continue straight" else "Continue onto $road")
                else if (m.startsWith("slight")) Triple("KEEP_$side", 0, "Keep ${side.lowercase()}$onto") else { val (k, w) = turn(); Triple(k, 0, w) }
            else -> { val (k, w) = turn(); Triple(k, 0, w) } // "turn" and anything new
        }
    }

    fun ordinal(n: Int) = when (n) { 1 -> "1st"; 2 -> "2nd"; 3 -> "3rd"; else -> "${n}th" }
}

/**
 * A planned route Waylink is following. [update] places a GPS fix on the line; four fixes in a row away from it say
 * the rider left the route. [point] walks the line, for the demo ride.
 */
class WayRoute(
    val destLat: Double, val destLng: Double, val name: String,
    val pts: List<Pair<Double, Double>>, val seconds: Double, val via: String, steps: List<WayStep>,
) {
    sealed interface Progress {
        data class On(val step: Int, val stepMeters: Double, val totalMeters: Double) : Progress
        data object Off : Progress
        data object Arrived : Progress
    }

    private val cum: DoubleArray = DoubleArray(pts.size).also { c -> for (i in 1 until pts.size) c[i] = c[i - 1] + Geo.meters(pts[i - 1], pts[i]) }
    val total: Double = if (pts.size > 1) cum.last() else 0.0
    val steps: List<WayStep> = steps.map { it.copy(at = min(it.at, total)) }
    private var seg = 0
    private var offCount = 0

    /** How far along the route the rider is, in metres. */
    var progress: Double = 0.0
        private set

    fun update(lat: Double, lng: Double, accuracy: Double): Progress {
        if (pts.size < 2 || steps.isEmpty()) return Progress.Arrived
        var bd = Double.POSITIVE_INFINITY; var bi = seg; var ba = progress
        val lo = max(0, seg - 4); val hi = min(pts.size - 2, seg + 80)
        for (i in lo..hi) {
            val (d, t) = project(lat to lng, pts[i], pts[i + 1])
            if (d < bd) { bd = d; bi = i; ba = cum[i] + t * (cum[i + 1] - cum[i]) }
        }
        val slack = max(50.0, min(accuracy, 100.0))
        if (bd > slack) {
            offCount++
            if (offCount >= 4) { offCount = 0; return Progress.Off }
        } else {
            offCount = 0; seg = bi; progress = max(progress, ba)
        }
        val left = max(0.0, total - progress)
        if (left < 25) return Progress.Arrived
        val i = steps.indexOfFirst { it.at > progress + 8 }.let { if (it < 0) steps.size - 1 else it }
        return Progress.On(i, max(0.0, steps[i].at - progress), left)
    }

    /** The point [m] metres along the route. */
    fun point(m: Double): Pair<Double, Double>? {
        if (pts.size < 2) return pts.firstOrNull()
        val d = m.coerceIn(0.0, total)
        var i = 0
        while (i < cum.size - 2 && cum[i + 1] < d) i++
        val len = cum[i + 1] - cum[i]
        val t = if (len > 0) (d - cum[i]) / len else 0.0
        return (pts[i].first + (pts[i + 1].first - pts[i].first) * t) to (pts[i].second + (pts[i + 1].second - pts[i].second) * t)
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
        private val json = Json { ignoreUnknownKeys = true }

        /** The FOSSGIS OSRM car router: routes from (lat, lng) to (lat, lng), up to two alternatives, full line. */
        fun url(fromLat: Double, fromLng: Double, toLat: Double, toLng: Double): String =
            "https://routing.openstreetmap.de/routed-car/route/v1/driving/" +
                "%.6f,%.6f;%.6f,%.6f".format(java.util.Locale.ROOT, fromLng, fromLat, toLng, toLat) +
                "?alternatives=2&steps=true&overview=full&geometries=polyline6"

        /** OSRM's answer to routes, quickest first. Empty when it found none. */
        fun parse(body: String, destLat: Double, destLng: Double, name: String, leftHand: Boolean = true): List<WayRoute> {
            val root = runCatching { json.parseToJsonElement(body).jsonObject }.getOrNull() ?: return emptyList()
            if (root["code"]?.jsonPrimitive?.content != "Ok") return emptyList()
            val routes = (root["routes"] as? JsonArray) ?: return emptyList()
            return routes.take(3).mapNotNull { r -> runCatching { build(r.jsonObject, destLat, destLng, name, leftHand) }.getOrNull() }
                .filter { it.steps.isNotEmpty() && it.pts.size > 1 }
                .sortedBy { it.seconds }
        }

        private fun JsonObject.str(k: String) = (this[k] as? JsonPrimitive)?.content.orEmpty()
        private fun JsonObject.num(k: String) = (this[k] as? JsonPrimitive)?.doubleOrNull ?: 0.0

        private fun build(r: JsonObject, destLat: Double, destLng: Double, name: String, leftHand: Boolean): WayRoute {
            val pts = Geo.decode(r.str("geometry"), 6)
            val cum = DoubleArray(pts.size).also { c -> for (i in 1 until pts.size) c[i] = c[i - 1] + Geo.meters(pts[i - 1], pts[i]) }
            val legs = r["legs"]?.jsonArray.orEmpty().map { it.jsonObject }
            val via = legs.firstOrNull()?.str("summary").orEmpty().split(",").firstOrNull()?.trim().orEmpty()
            var at = 0.0
            var cursor = 0
            val out = ArrayList<WayStep>()
            for (leg in legs) for (se in leg["steps"]?.jsonArray.orEmpty()) {
                val st = se.jsonObject
                val man = st["maneuver"]?.jsonObject ?: continue
                val loc = man["location"]?.jsonArray
                val lng = loc?.getOrNull(0)?.jsonPrimitive?.doubleOrNull ?: 0.0
                val lat = loc?.getOrNull(1)?.jsonPrimitive?.doubleOrNull ?: 0.0
                // Where this turn is on the whole route's line, searching forward, so distances match the GPS.
                if (pts.size > 1 && (lat != 0.0 || lng != 0.0)) {
                    var bd = Double.POSITIVE_INFINITY; var bi = cursor
                    for (i in cursor until min(pts.size, cursor + 4000)) {
                        val d = Geo.meters(pts[i], lat to lng)
                        if (d < bd) { bd = d; bi = i }
                        if (d < 1) break
                    }
                    if (bd < 60) { cursor = bi; at = cum[bi] }
                }
                val road = st.str("name").ifBlank { st.str("ref") }.ifBlank { st.str("destinations").split(",").firstOrNull()?.trim().orEmpty() }
                val t = OsrmTurn.of(man.str("type"), man["modifier"]?.jsonPrimitive?.content, man["exit"]?.jsonPrimitive?.intOrNull, road, leftHand, st.str("mode") == "ferry")
                if (t != null) {
                    val (key, exit, words) = t
                    val say = if (key == "DESTINATION_REACHED") "Arrive at $name" else words
                    // Several arrivals (one per leg) collapse into the last one.
                    if (key != "DESTINATION_REACHED" || out.lastOrNull()?.maneuver != "DESTINATION_REACHED")
                        out += WayStep(key, exit, say, if (key == "DESTINATION_REACHED") "" else road.take(31), at, lat, lng)
                }
                at += st.num("distance")
            }
            if (out.lastOrNull()?.maneuver != "DESTINATION_REACHED")
                out += WayStep("DESTINATION_REACHED", 0, "Arrive at $name", "", if (pts.size > 1) cum.last() else 0.0, destLat, destLng)
            return WayRoute(destLat, destLng, name, pts, r.num("duration"), via, out)
        }
    }
}

/**
 * A turn said in as few words as a rider can take in at a glance: a short grey lead ("Exit 3 onto", "Turn left onto")
 * and the one name that matters, shortened ("Gowrelly Pratap Singaram Rd"). The full words stay for TalkBack.
 */
object ShortTurn {
    data class Parts(val lead: String, val name: String) { val plain: String get() = if (name.isEmpty()) lead else "$lead $name" }

    fun parts(say: String, maneuver: String, exit: Int = 0): Parts {
        val words = say.trim().trim('.')
        if (maneuver == "DESTINATION_REACHED") {
            val name = drop(words, listOf("Arrive at ", "Arrive ", "The destination is "))
            return Parts("Arrive at", if (name == words) shorten(words) else shorten(name))
        }
        var action = Maneuvers.of(maneuver).label
        if (maneuver.startsWith("ROUNDABOUT")) action = if (exit > 0) "Exit $exit" else "Roundabout"
        if (maneuver == "STRAIGHT") action = "Straight"
        // The road you turn onto matters most; failing that, where you're heading; failing that, the landmark you turn at.
        for ((k, link) in listOf(" onto " to "onto", " toward " to "to", " towards " to "to", " on " to "on", " at " to "at")) {
            val r = words.lastIndexOf(k, ignoreCase = true)
            if (r < 0) continue
            var name = words.substring(r + k.length).trim()
            if (k == " at " && name.lowercase().startsWith("the ")) continue // "at the traffic circle"
            name = shorten(drop(name, listOf("the ")))
            if (name.isNotEmpty()) return Parts("$action $link", name)
        }
        return Parts(action, "")
    }

    /**
     * What to do right now, for the half of the turn card that usually shows arrival and distance. Only when the turn is
     * close and needs care: a roundabout, a lane choice, a ramp, a merge, a U-turn, or the finish (from 400 m), any other
     * turn from 150 m. Null means show the usual figures.
     */
    fun attention(maneuver: String, exit: Int, name: String, meters: Double, say: String = ""): Parts? {
        val side = if (maneuver == "STRAIGHT") "" else if (maneuver.endsWith("LEFT")) "left" else if (maneuver.endsWith("RIGHT")) "right" else ""
        // Up the flyover or along the road beneath it: the words and road names usually say so.
        val lane = maneuver in setOf("KEEP_LEFT", "KEEP_RIGHT", "FORK_LEFT", "FORK_RIGHT", "RAMP_LEFT", "RAMP_RIGHT", "STRAIGHT", "MERGE")
        if (lane && meters < 400) flyover(say, side)?.let { return it }
        val near = meters < 400
        return when (maneuver) {
            "ROUNDABOUT_LEFT", "ROUNDABOUT_RIGHT" -> if (!near) null else if (exit > 0)
                Parts("Take exit $exit", if (name.isEmpty()) "Count the exits as you go round" else "for $name")
                else Parts("Roundabout ahead", if (name.isEmpty()) "Slow down and give way" else "for $name")
            "KEEP_LEFT", "KEEP_RIGHT", "FORK_LEFT", "FORK_RIGHT" -> if (!near) null else Parts("Keep $side", if (name.isEmpty()) "Move into the $side lane" else "for $name")
            "RAMP_LEFT", "RAMP_RIGHT" -> if (!near) null else Parts("Exit on the $side", if (name.isEmpty()) "Move into the $side lane" else "for $name")
            "MERGE" -> if (!near) null else Parts("Merge ahead", "Check your mirrors")
            "U_TURN_LEFT", "U_TURN_RIGHT" -> if (!near) null else Parts("U-turn ahead", "Slow down")
            "DESTINATION_REACHED" -> if (!near) null else Parts("Almost there", name.ifEmpty { "Your stop is ahead" })
            "STRAIGHT" -> null
            else -> if (meters >= 150 || side.isEmpty()) null else Parts("Turn $side now", if (name.isEmpty()) "" else "onto $name")
        }
    }

    /** "Take the flyover" or "Stay below" when the words name a flyover or the service road under one. */
    fun flyover(say: String, side: String): Parts? {
        val t = say.lowercase()
        val keep = if (side.isEmpty()) "" else "Keep $side "
        if (listOf("service road", "service rd", "underpass", "below the flyover", "under the flyover").any { it in t })
            return Parts("Stay below", if (side.isEmpty()) "Use the service road, not the flyover" else "${keep}for the service road")
        if (listOf("flyover", "overpass", "elevated", "skyway", "fly over").any { it in t })
            return Parts("Take the flyover", if (side.isEmpty()) "Stay in the lane going up" else "${keep}to go up")
        return null
    }

    private val swaps = listOf(
        "National Highway" to "NH", "State Highway" to "SH", "Outer Ring Road" to "ORR", "Inner Ring Road" to "IRR",
        "Service Road" to "Service Rd", "Highway" to "Hwy", "Road" to "Rd", "Street" to "St", "Avenue" to "Ave",
        "Expressway" to "Expy", "Junction" to "Jn",
    ).map { (a, b) -> Regex("\\b$a\\b", RegexOption.IGNORE_CASE) to b }

    /** Long road words to their usual short forms. */
    fun shorten(s: String): String {
        var out = s
        for ((a, b) in swaps) out = a.replace(out, b)
        return out.replace(Regex("\\s+"), " ").trim()
    }

    private fun drop(s: String, prefixes: List<String>): String {
        for (p in prefixes) if (s.lowercase().startsWith(p.lowercase())) return s.substring(p.length)
        return s
    }
}

/** Minutes as "1 h 14 min" or "35 min". */
fun minsText(sec: Double): String {
    val m = max(0, Math.round(sec / 60).toInt())
    return if (m >= 60) "${m / 60} h ${m % 60} min" else "$m min"
}

