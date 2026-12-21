package app.waylink.ui.components

import android.graphics.BitmapFactory
import android.os.Build
import androidx.compose.animation.core.animateFloat
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withContext
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.ln
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateZoom
import kotlin.math.tan

/**
 * A small street map around one point with a pin in the middle, made of OpenStreetMap tiles (the standard tile
 * server allows light use like this with attribution). No map SDK, no key. Offline it shows a plain grid and the pin.
 */
@Composable
fun MapPeek(lat: Double, lng: Double, modifier: Modifier = Modifier, zoom: Int = 17, label: String = "Map of where you parked", onMove: ((Double, Double) -> Unit)? = null) {
    val c = W.c
    // Pinch to zoom in and out a step at a time, 13 to 19 (Krishna, 2026-12-13: maps should zoom).
    var z by remember(zoom) { mutableStateOf(zoom) }
    val zoom = z
    // Tile coordinates of the point, as fractions, at this zoom.
    val n = 1 shl zoom
    val fx = (lng + 180.0) / 360.0 * n
    val latR = lat * PI / 180.0
    val fy = (1.0 - ln(tan(latR) + 1.0 / cos(latR)) / PI) / 2.0 * n
    val tx = floor(fx).toInt(); val ty = floor(fy).toInt()
    var tiles by remember(tx, ty, zoom) { mutableStateOf<Map<Pair<Int, Int>, ImageBitmap>>(emptyMap()) }
    LaunchedEffect(tx, ty, zoom) {
        if (Build.FINGERPRINT == "robolectric") return@LaunchedEffect
        tiles = Tiles.around(zoom, tx, ty)
    }
    val accent = c.accent; val line = c.inkA(0.08f); val card = c.card
    // Drag the map under the fixed pin to mark the exact spot (Krishna, 12-20); the new centre is sent on release.
    var pan by remember { mutableStateOf(Offset.Zero) }
    val move = androidx.compose.runtime.rememberUpdatedState(onMove)
    // A soft ring that keeps pulsing out from the pin's tip (Krishna, 12-21).
    val ripple by androidx.compose.animation.core.rememberInfiniteTransition(label = "pin").animateFloat(
        0f, 1f, androidx.compose.animation.core.infiniteRepeatable(androidx.compose.animation.core.tween(1600, easing = androidx.compose.animation.core.LinearOutSlowInEasing)), label = "ripple")
    val at = androidx.compose.runtime.rememberUpdatedState(Triple(fx, fy, n))
    Box(modifier.clip(RoundedCornerShape(16.dp)).background(c.inkA(0.04f)).semantics { contentDescription = label }
        .pointerInput(Unit) {
            awaitEachGesture {
                awaitFirstDown(requireUnconsumed = false)
                var scale = 1f
                var dragged = false
                do {
                    val ev = awaitPointerEvent()
                    if (move.value != null && ev.changes.count { it.pressed } == 1) {
                        val ch = ev.changes.first { it.pressed }
                        val d = ch.position - ch.previousPosition
                        if (d != Offset.Zero) { pan += d; dragged = true; ch.consume() }
                    } else if (ev.changes.count { it.pressed } >= 2) {
                        scale *= ev.calculateZoom()
                        ev.changes.forEach { it.consume() }
                        if (scale > 1.5f) { z = (z + 1).coerceAtMost(19); scale = 1f }
                        else if (scale < 0.67f) { z = (z - 1).coerceAtLeast(13); scale = 1f }
                    }
                } while (ev.changes.any { it.pressed })
                val cb = move.value
                if (dragged && cb != null && pan != Offset.Zero) {
                    val (ax, ay, an) = at.value
                    val px = 256.dp.toPx() * 0.75f
                    val nx = ax - pan.x / px; val ny = ay - pan.y / px
                    val newLng = nx / an * 360.0 - 180.0
                    val newLat = kotlin.math.atan(kotlin.math.sinh(PI * (1 - 2 * ny / an))) * 180.0 / PI
                    pan = Offset.Zero
                    cb(newLat, newLng)
                }
            }
        }) {
        Canvas(Modifier.matchParentSize()) {
            val px = 256.dp.toPx() * 0.75f // a 256 tile drawn a little smaller, so streets read at phone size
            val cx = size.width / 2f + pan.x; val cy = size.height / 2f + pan.y
            if (tiles.isEmpty()) {
                var gx = cx % 40.dp.toPx(); while (gx < size.width) { drawLine(line, Offset(gx, 0f), Offset(gx, size.height), 1.dp.toPx()); gx += 40.dp.toPx() }
                var gy = cy % 40.dp.toPx(); while (gy < size.height) { drawLine(line, Offset(0f, gy), Offset(size.width, gy), 1.dp.toPx()); gy += 40.dp.toPx() }
            }
            tiles.forEach { (k, img) ->
                val left = cx + ((k.first - fx) * px).toFloat()
                val top = cy + ((k.second - fy) * px).toFloat()
                drawImage(img, dstOffset = IntOffset(left.toInt(), top.toInt()), dstSize = IntSize(px.toInt() + 1, px.toInt() + 1))
            }
            // The pin: a drop with a white dot, its tip on the spot.
            val r = 11.dp.toPx()
            val tip = Offset(size.width / 2f, size.height / 2f)
            val head = Offset(tip.x, tip.y - r * 2.2f)
            val p = Path().apply {
                moveTo(tip.x, tip.y)
                cubicTo(tip.x - r * 0.9f, tip.y - r * 1.1f, head.x - r, head.y + r * 0.6f, head.x - r, head.y)
                arcTo(androidx.compose.ui.geometry.Rect(head, r), 180f, 180f, false)
                cubicTo(head.x + r, head.y + r * 0.6f, tip.x + r * 0.9f, tip.y - r * 1.1f, tip.x, tip.y)
                close()
            }
            drawCircle(accent.copy(alpha = 0.35f * (1f - ripple)), 22.dp.toPx() * (0.2f + 0.8f * ripple), tip)
            drawCircle(androidx.compose.ui.graphics.Color.Black.copy(alpha = 0.18f), r * 0.5f, Offset(tip.x, tip.y + 2.dp.toPx()))
            drawPath(p, accent)
            drawPath(p, card, style = Stroke(2.dp.toPx()))
            drawCircle(card, r * 0.38f, head)
        }
        if (tiles.isNotEmpty()) Txt("© OpenStreetMap", T.rowSub.copy(fontSize = 9.sp, lineHeight = 11.sp), c.ink3,
            Modifier.align(Alignment.BottomEnd).padding(6.dp).clip(RoundedCornerShape(4.dp)).background(c.card.copy(alpha = 0.8f)).padding(horizontal = 4.dp, vertical = 1.dp))
    }
}

/**
 * A ride's track on a real street map (r35): OpenStreetMap tiles fitted to the track, the route in blue, a white
 * start dot and a dark end pin (Krishna, 2026-12-13: red read as traffic). Pinch zooms a step at a time.
 * Falls back to the plain [app.waylink.ui.rides.Sketch] with fewer than two points.
 */
@Composable
fun RouteMap(pts: List<List<Double>>, modifier: Modifier = Modifier) {
    val c = W.c
    val p = remember(pts) { pts.filter { it.size >= 2 } }
    if (p.size < 2) { app.waylink.ui.rides.Sketch(pts, modifier.clip(RoundedCornerShape(12.dp)).background(c.inkA(0.04f)), large = true); return }
    androidx.compose.foundation.layout.BoxWithConstraints(modifier.clip(RoundedCornerShape(12.dp)).background(c.inkA(0.04f)).semantics { contentDescription = "Map of the ride" }) {
        val density = androidx.compose.ui.platform.LocalDensity.current
        val wPx = with(density) { maxWidth.toPx() }; val hPx = with(density) { maxHeight.toPx() }
        val tilePx = with(density) { 256.dp.toPx() * 0.75f }
        // World position of a point at zoom 0, in tiles.
        fun wx(lng: Double) = (lng + 180.0) / 360.0
        fun wy(lat: Double): Double { val r = lat * PI / 180.0; return (1.0 - ln(tan(r) + 1.0 / cos(r)) / PI) / 2.0 }
        val xs = p.map { wx(it[1]) }; val ys = p.map { wy(it[0]) }
        val minX = xs.min(); val maxX = xs.max(); val minY = ys.min(); val maxY = ys.max()
        val pad = with(density) { 28.dp.toPx() }
        // The biggest zoom where the track fits with some room around it.
        val fit = remember(p, wPx, hPx) {
            (3..18).lastOrNull { z -> val n = (1 shl z) * tilePx; (maxX - minX) * n <= wPx - pad * 2 && (maxY - minY) * n <= hPx - pad * 2 } ?: 3
        }
        var z by remember(fit) { mutableStateOf(fit) }
        val n = (1 shl z).toDouble()
        val cx = (minX + maxX) / 2 * n; val cy = (minY + maxY) / 2 * n // centre, in tiles at zoom z
        val halfW = wPx / 2 / tilePx; val halfH = hPx / 2 / tilePx
        val x0 = floor(cx - halfW).toInt(); val x1 = floor(cx + halfW).toInt()
        val y0 = floor(cy - halfH).toInt().coerceAtLeast(0); val y1 = floor(cy + halfH).toInt().coerceAtMost((1 shl z) - 1)
        var tiles by remember(z, x0, y0) { mutableStateOf<Map<Pair<Int, Int>, ImageBitmap>>(emptyMap()) }
        LaunchedEffect(z, x0, y0, x1, y1) {
            if (Build.FINGERPRINT == "robolectric") return@LaunchedEffect
            tiles = Tiles.range(z, x0..x1, y0..y1)
        }
        val blue = androidx.compose.ui.graphics.Color(0xFF2F6FD6)
        val ink = c.ink
        // A muted road map like the navigation apps (Krishna, 12-13): colour turned down so the roads read and the blue ride stands out.
        val grey = remember { androidx.compose.ui.graphics.ColorFilter.colorMatrix(androidx.compose.ui.graphics.ColorMatrix().apply { setToSaturation(0.45f) }) }
        Canvas(Modifier.matchParentSize().pointerInput(fit) {
            awaitEachGesture {
                awaitFirstDown(requireUnconsumed = false)
                var scale = 1f
                do {
                    val ev = awaitPointerEvent()
                    if (ev.changes.count { it.pressed } >= 2) {
                        scale *= ev.calculateZoom()
                        ev.changes.forEach { it.consume() }
                        if (scale > 1.5f) { z = (z + 1).coerceAtMost(19); scale = 1f }
                        else if (scale < 0.67f) { z = (z - 1).coerceAtLeast(3); scale = 1f }
                    }
                } while (ev.changes.any { it.pressed })
            }
        }) {
            val ox = size.width / 2f; val oy = size.height / 2f
            fun at(i: Int) = Offset(ox + ((xs[i] * n - cx) * tilePx).toFloat(), oy + ((ys[i] * n - cy) * tilePx).toFloat())
            tiles.forEach { (k, img) ->
                val left = ox + ((k.first - cx) * tilePx).toFloat()
                val top = oy + ((k.second - cy) * tilePx).toFloat()
                drawImage(img, dstOffset = IntOffset(left.toInt(), top.toInt()), dstSize = IntSize(tilePx.toInt() + 1, tilePx.toInt() + 1), colorFilter = grey)
            }
            val path = Path().apply { for (i in p.indices) { val o = at(i); if (i == 0) moveTo(o.x, o.y) else lineTo(o.x, o.y) } }
            drawPath(path, androidx.compose.ui.graphics.Color.White.copy(alpha = 0.9f), style = Stroke(7.dp.toPx(), cap = androidx.compose.ui.graphics.StrokeCap.Round, join = androidx.compose.ui.graphics.StrokeJoin.Round))
            drawPath(path, blue, style = Stroke(4.dp.toPx(), cap = androidx.compose.ui.graphics.StrokeCap.Round, join = androidx.compose.ui.graphics.StrokeJoin.Round))
            val a = at(0); val b = at(p.size - 1)
            drawCircle(androidx.compose.ui.graphics.Color.White, 6.dp.toPx(), a)
            drawCircle(blue, 6.dp.toPx(), a, style = Stroke(2.5.dp.toPx()))
            // The end: a small dark pin with a white dot, its tip on the spot.
            val r = 8.dp.toPx()
            val head = Offset(b.x, b.y - r * 2.2f)
            val pin = Path().apply {
                moveTo(b.x, b.y)
                cubicTo(b.x - r * 0.9f, b.y - r * 1.1f, head.x - r, head.y + r * 0.6f, head.x - r, head.y)
                arcTo(androidx.compose.ui.geometry.Rect(head, r), 180f, 180f, false)
                cubicTo(head.x + r, head.y + r * 0.6f, b.x + r * 0.9f, b.y - r * 1.1f, b.x, b.y)
                close()
            }
            drawPath(pin, ink)
            drawPath(pin, androidx.compose.ui.graphics.Color.White, style = Stroke(1.5.dp.toPx()))
            drawCircle(androidx.compose.ui.graphics.Color.White, r * 0.38f, head)
        }
        if (tiles.isNotEmpty()) Txt("© OpenStreetMap", T.rowSub.copy(fontSize = 9.sp, lineHeight = 11.sp), c.ink3,
            Modifier.align(Alignment.BottomEnd).padding(6.dp).clip(RoundedCornerShape(4.dp)).background(c.card.copy(alpha = 0.8f)).padding(horizontal = 4.dp, vertical = 1.dp))
    }
}

/** Fetches and keeps a few map tiles in memory for the session. */
private object Tiles {
    /** Every tile in a small block, at most 20, fetched together. */
    suspend fun range(z: Int, xs: IntRange, ys: IntRange): Map<Pair<Int, Int>, ImageBitmap> = withContext(Dispatchers.IO) {
        val n = 1 shl z
        coroutineScope {
            xs.flatMap { x -> ys.map { y -> x to y } }.take(20)
                .map { k -> async { fetch(z, Math.floorMod(k.first, n), k.second)?.let { k to it } } }
                .awaitAll().filterNotNull().toMap()
        }
    }

    private val cache = object : LinkedHashMap<String, ImageBitmap>(32, 0.75f, true) {
        override fun removeEldestEntry(e: MutableMap.MutableEntry<String, ImageBitmap>?) = size > 48
    }

    suspend fun around(z: Int, x: Int, y: Int): Map<Pair<Int, Int>, ImageBitmap> = withContext(Dispatchers.IO) {
        val n = 1 shl z
        coroutineScope {
            (-1..1).flatMap { dx -> (-1..1).map { dy -> (x + dx) to (y + dy) } }
                .filter { (_, ty) -> ty in 0 until n }
                .map { k -> async { fetch(z, Math.floorMod(k.first, n), k.second)?.let { k to it } } }
                .awaitAll().filterNotNull().toMap()
        }
    }

    private fun fetch(z: Int, x: Int, y: Int): ImageBitmap? {
        val key = "$z/$x/$y"
        synchronized(cache) { cache[key] }?.let { return it }
        return runCatching {
            val c = java.net.URL("https://tile.openstreetmap.org/$key.png").openConnection() as java.net.HttpURLConnection
            c.connectTimeout = 6000; c.readTimeout = 8000
            c.setRequestProperty("User-Agent", "Waylink-Android")
            try {
                if (c.responseCode != 200) return@runCatching null
                c.inputStream.use { BitmapFactory.decodeStream(it) }?.asImageBitmap()
            } finally { c.disconnect() }
        }.getOrNull()?.also { img -> synchronized(cache) { cache[key] = img } }
    }
}
