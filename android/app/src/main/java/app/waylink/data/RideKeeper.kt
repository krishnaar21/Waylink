package app.waylink.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Keeps a ride and a Waylink route safe if Android ends the app (Krishna, 12-22). The ride service usually keeps a
 * ride going with Waylink swiped away, but the phone can still stop the app to save power. So the ride and the route
 * are saved as they go, and the next launch asks whether to carry on ("ride-resume" sheet), as on iOS.
 */
object RideKeeper {
    const val LIMIT_MS = 3 * 3_600_000L
    private const val PREFS = "ride-keep"
    private var lastSave = 0L

    data class Route(val lat: Double, val lng: Double, val name: String, val at: Long)

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Called as the ride moves; writes at most every 15 s unless [now]. */
    fun save(ctx: Context, r: Rec, now: Boolean = false) {
        val t = System.currentTimeMillis()
        if (!now && t - lastSave < 15_000) return
        lastSave = t
        val pts = JSONArray(r.pts.map { JSONArray(it) })
        val o = JSONObject().put("start", r.start).put("km", r.km).put("top", r.top).put("auto", r.auto).put("pts", pts)
        prefs(ctx).edit().putString("rec", o.toString()).apply()
    }

    fun load(ctx: Context): Rec? = runCatching {
        val o = JSONObject(prefs(ctx).getString("rec", null) ?: return null)
        val a = o.getJSONArray("pts")
        val pts = (0 until a.length()).map { i -> a.getJSONArray(i).let { p -> (0 until p.length()).map { p.getDouble(it) } } }
        Rec(o.getLong("start"), o.getDouble("km"), o.getInt("top"), pts, o.getBoolean("auto"))
    }.getOrNull()

    fun clear(ctx: Context) { prefs(ctx).edit().remove("rec").apply() }

    fun saveRoute(ctx: Context, lat: Double, lng: Double, name: String) {
        val o = JSONObject().put("lat", lat).put("lng", lng).put("name", name).put("at", System.currentTimeMillis())
        prefs(ctx).edit().putString("route", o.toString()).apply()
    }

    fun loadRoute(ctx: Context): Route? = runCatching {
        val o = JSONObject(prefs(ctx).getString("route", null) ?: return null)
        Route(o.getDouble("lat"), o.getDouble("lng"), o.getString("name"), o.getLong("at")).takeIf { System.currentTimeMillis() - it.at < LIMIT_MS }
    }.getOrNull()

    fun clearRoute(ctx: Context) { prefs(ctx).edit().remove("route").apply() }

    /** The last places ridden to with Waylink, newest first (Krishna, 12-22: shown on Ride before the first ride). */
    fun recents(ctx: Context): List<Route> = runCatching {
        val a = JSONArray(prefs(ctx).getString("recent", "[]"))
        (0 until a.length()).map { i -> a.getJSONObject(i).let { Route(it.getDouble("lat"), it.getDouble("lng"), it.getString("name"), it.getLong("at")) } }
    }.getOrDefault(emptyList())

    fun addRecent(ctx: Context, lat: Double, lng: Double, name: String) {
        val next = listOf(Route(lat, lng, name, System.currentTimeMillis())) + recents(ctx).filter { !it.name.equals(name, ignoreCase = true) }
        val a = JSONArray(next.take(5).map { JSONObject().put("lat", it.lat).put("lng", it.lng).put("name", it.name).put("at", it.at) })
        prefs(ctx).edit().putString("recent", a.toString()).apply()
    }
}
