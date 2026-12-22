package app.waylink.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class WayNavTest {
    private fun enc(pts: List<Pair<Double, Double>>): String {
        val sb = StringBuilder(); var pl = 0L; var pg = 0L
        fun put(v0: Long) { var v = if (v0 < 0) (v0 shl 1).inv() else v0 shl 1; while (v >= 0x20) { sb.append(((0x20 or (v and 0x1f).toInt()) + 63).toChar()); v = v shr 5 }; sb.append((v + 63).toInt().toChar()) }
        for ((la, lo) in pts) { val a = Math.round(la * 1e6); val b = Math.round(lo * 1e6); put(a - pl); put(b - pg); pl = a; pg = b }
        return sb.toString()
    }

    @Test fun decodesPolyline() {
        val pts = listOf(12.9716 to 77.5946, 12.9800 to 77.6000, 12.9900 to 77.5900)
        val back = Geo.decode(enc(pts))
        assertEquals(3, back.size)
        assertEquals(12.98, back[1].first, 1e-6)
        assertEquals(77.59, back[2].second, 1e-6)
    }

    @Test fun mapsOsrmTurns() {
        assertEquals("TURN_SLIGHT_LEFT", OsrmTurn.of("turn", "slight left", null, "MG Road")!!.first)
        assertEquals(Triple("ROUNDABOUT_RIGHT", 3, "At the roundabout, take the 3rd exit onto Gowrelly Road"), OsrmTurn.of("roundabout", "right", 3, "Gowrelly Road"))
        assertEquals("U_TURN_RIGHT", OsrmTurn.of("continue", "uturn", null, "", leftHand = true)!!.first)
        assertEquals("FORK_RIGHT", OsrmTurn.of("fork", "slight right", null, "NH 44")!!.first)
        assertEquals(null, OsrmTurn.of("depart", "right", null, "x"))
        assertEquals("DESTINATION_REACHED", OsrmTurn.of("arrive", null, null, "")!!.first)
    }

    @Test fun shortTurnWords() {
        val p = ShortTurn.parts("At the roundabout, take the 3rd exit onto Gowrelly Pratap Singaram Road", "ROUNDABOUT_RIGHT", 3)
        assertEquals("Exit 3 onto", p.lead)
        assertEquals("Gowrelly Pratap Singaram Rd", p.name)
        assertEquals("Arrive at", ShortTurn.parts("Arrive at Nandi Hills", "DESTINATION_REACHED").lead)
        assertEquals("NH 44", ShortTurn.shorten("National Highway 44"))
    }

    @Test fun parsesAndFollowsARoute() {
        val line = listOf(12.9700 to 77.5900, 12.9750 to 77.5900, 12.9800 to 77.5900, 12.9800 to 77.5960)
        val body = """{"code":"Ok","routes":[{"geometry":"${enc(line)}","duration":300,"distance":1200,
          "legs":[{"summary":"Ballari Road, NH 44","steps":[
            {"distance":1110,"name":"Ballari Road","maneuver":{"type":"depart","location":[77.59,12.97]}},
            {"distance":650,"name":"Hebbal Road","maneuver":{"type":"turn","modifier":"right","location":[77.59,12.98]}},
            {"distance":0,"name":"","maneuver":{"type":"arrive","location":[77.596,12.98]}}]}]}]}"""
        val r = WayRoute.parse(body, 12.98, 77.596, "Home").single()
        assertEquals("Ballari Road", r.via)
        assertEquals(listOf("TURN_RIGHT", "DESTINATION_REACHED"), r.steps.map { it.maneuver })
        assertEquals("Arrive at Home", r.steps.last().say)
        assertTrue(r.steps[0].at in 1100.0..1125.0, "turn sits where the line bends: ${r.steps[0].at}")
        val p = r.update(12.9750, 77.5900, 5.0) as WayRoute.Progress.On
        assertEquals(0, p.step)
        assertTrue(p.stepMeters in 540.0..580.0)
        // Far off the line three times in a row: off route.
        repeat(2) { assertEquals(false, (r.update(13.0, 77.7, 5.0) as WayRoute.Progress.On).reroute) }
        assertTrue((r.update(13.0, 77.7, 5.0) as WayRoute.Progress.On).reroute)
        val near = r.point(r.total - 40)!!
        r.update(near.first, near.second, 5.0, 90.0)
        val end = r.point(r.total)!!
        r.update(end.first, end.second, 5.0, 90.0)
        assertEquals(WayRoute.Progress.Arrived, r.update(end.first, end.second, 5.0))
    }

    @Test fun attentionNearTrickyTurns() {
        assertEquals(ShortTurn.Parts("Take exit 3", "for Gowrelly Rd"), ShortTurn.attention("ROUNDABOUT_RIGHT", 3, "Gowrelly Rd", 250.0))
        assertEquals(null, ShortTurn.attention("ROUNDABOUT_RIGHT", 3, "", 900.0))
        assertEquals(ShortTurn.Parts("Keep left", "for NH 65"), ShortTurn.attention("KEEP_LEFT", 0, "NH 65", 300.0))
        assertEquals(null, ShortTurn.attention("TURN_LEFT", 0, "", 300.0))
        assertEquals(ShortTurn.Parts("Turn left now", ""), ShortTurn.attention("TURN_LEFT", 0, "", 100.0))
        assertEquals(ShortTurn.Parts("Take the flyover", "Keep right to go up"), ShortTurn.attention("KEEP_RIGHT", 0, "Mehdipatnam Flyover", 300.0, "Keep right onto Mehdipatnam Flyover"))
        assertEquals(ShortTurn.Parts("Stay below", "Keep left for the service road"), ShortTurn.attention("KEEP_LEFT", 0, "NH 44 Service Rd", 300.0, "Keep left onto NH 44 Service Road"))
    }
}
