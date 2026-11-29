package app.waylink.core

import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * Turns a cut-out (a photo plus how sure the segmenter is that each pixel is the bike) into a die-cut sticker:
 * the bike, a thick white border that follows its outline with round corners, holes (inside the wheels, under
 * the seat) filled white like a real sticker, and a soft shadow underneath. Cropped to the bike with room for
 * the shadow. Plain arrays, so it runs the same in tests and on any platform the app is ported to.
 */
object Sticker {
    /** ARGB pixels, row by row. */
    class Img(val w: Int, val h: Int, val px: IntArray) {
        init { require(w > 0 && h > 0 && px.size == w * h) { "bad image" } }
    }

    /** Below this share of the photo, the segmenter found nothing worth a sticker. */
    private const val MIN_SUBJECT = 0.01

    /**
     * [mask] holds 0..1 per pixel of [src] (foreground confidence). Returns null when there's no clear subject,
     * so the caller keeps the photo as it is.
     */
    fun make(src: Img, mask: FloatArray): Img? {
        val w = src.w; val h = src.h
        require(mask.size == w * h) { "mask size" }
        // 1. The bike: confident pixels, keeping the big pieces and dropping specks (a bit of a parked car, a sign).
        val solid = BooleanArray(w * h) { mask[it] >= 0.5f }
        val kept = keepBigPieces(solid, w, h) ?: return null
        if (kept.count { it } < w * h * MIN_SUBJECT) return null
        var x0 = w; var y0 = h; var x1 = -1; var y1 = -1
        for (y in 0 until h) for (x in 0 until w) if (kept[y * w + x]) { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) }
        val size = max(x1 - x0 + 1, y1 - y0 + 1)
        // 2. Border and shadow scale with the bike, so a small cut-out and a big one look alike.
        val border = max(4f, size * 0.035f)
        val blur = border * 1.1f
        val drop = border * 0.55f
        val pad = ceil(border + blur * 2 + drop).toInt() + 2
        val cw = x1 - x0 + 1 + pad * 2; val ch = y1 - y0 + 1 + pad * 2
        val ox = x0 - pad; val oy = y0 - pad
        // The kept bike on the new canvas, and its soft edge: segmenter alpha, but only near the kept pieces.
        val bike = BooleanArray(cw * ch)
        for (y in 0 until ch) for (x in 0 until cw) {
            val sx = x + ox; val sy = y + oy
            if (sx in 0 until w && sy in 0 until h && kept[sy * w + sx]) bike[y * cw + x] = true
        }
        val dist = distance(bike, cw, ch)
        // 3. The white backing: everything within `border` of the bike, anti-aliased, with enclosed holes filled.
        val back = FloatArray(cw * ch) { (border + 0.5f - dist[it]).coerceIn(0f, 1f) }
        fillHoles(back, cw, ch)
        // 4. Shadow: the backing, blurred and nudged down.
        val shadow = blurred(back, cw, ch, blur)
        val out = IntArray(cw * ch)
        val dy = drop.roundToInt()
        for (y in 0 until ch) for (x in 0 until cw) {
            val i = y * cw + x
            val sh = if (y - dy >= 0) shadow[(y - dy) * cw + x] * 0.26f else 0f
            // Shadow (black), then the white backing over it, then the bike over that ("over" with straight alpha).
            var a = sh; var r = 0f; var g = 0f; var b = 0f
            val wa = back[i]
            if (wa > 0f) { val na = wa + a * (1 - wa); r = (wa + r * a * (1 - wa)) / na; g = (wa + g * a * (1 - wa)) / na; b = (wa + b * a * (1 - wa)) / na; a = na }
            val sx = x + ox; val sy = y + oy
            if (sx in 0 until w && sy in 0 until h && dist[i] <= 2.5f) {
                val p = src.px[sy * w + sx]
                val fa = mask[sy * w + sx].coerceIn(0f, 1f) * ((p ushr 24) / 255f)
                if (fa > 0f) {
                    val pr = (p shr 16 and 255) / 255f; val pg = (p shr 8 and 255) / 255f; val pb = (p and 255) / 255f
                    val na = fa + a * (1 - fa)
                    r = (pr * fa + r * a * (1 - fa)) / na; g = (pg * fa + g * a * (1 - fa)) / na; b = (pb * fa + b * a * (1 - fa)) / na; a = na
                }
            }
            out[i] = (to8(a) shl 24) or (to8(r) shl 16) or (to8(g) shl 8) or to8(b)
        }
        return Img(cw, ch, out)
    }

    private fun to8(v: Float) = (v.coerceIn(0f, 1f) * 255f + 0.5f).toInt()

    /** 4-connected pieces; keeps every piece at least 15% the size of the biggest. Null when there are none. */
    internal fun keepBigPieces(on: BooleanArray, w: Int, h: Int): BooleanArray? {
        val label = IntArray(w * h) { -1 }
        val sizes = ArrayList<Int>()
        val stack = IntArray(w * h)
        for (start in on.indices) {
            if (!on[start] || label[start] >= 0) continue
            val id = sizes.size; var n = 0; var top = 0
            stack[top++] = start; label[start] = id
            while (top > 0) {
                val i = stack[--top]; n++
                val x = i % w; val y = i / w
                if (x > 0 && on[i - 1] && label[i - 1] < 0) { label[i - 1] = id; stack[top++] = i - 1 }
                if (x < w - 1 && on[i + 1] && label[i + 1] < 0) { label[i + 1] = id; stack[top++] = i + 1 }
                if (y > 0 && on[i - w] && label[i - w] < 0) { label[i - w] = id; stack[top++] = i - w }
                if (y < h - 1 && on[i + w] && label[i + w] < 0) { label[i + w] = id; stack[top++] = i + w }
            }
            sizes += n
        }
        if (sizes.isEmpty()) return null
        val big = sizes.max() * 0.15
        return BooleanArray(w * h) { label[it] >= 0 && sizes[label[it]] >= big }
    }

    /** Euclidean distance from each pixel to the nearest `true` one (Felzenszwalb & Huttenlocher, linear time). */
    internal fun distance(on: BooleanArray, w: Int, h: Int): FloatArray {
        val inf = 1e12f
        val g = FloatArray(w * h) { if (on[it]) 0f else inf }
        val n = max(w, h)
        val f = FloatArray(n); val d = FloatArray(n); val v = IntArray(n); val z = FloatArray(n + 1)
        fun pass(len: Int) {
            var k = 0; v[0] = 0; z[0] = -inf; z[1] = inf
            for (q in 1 until len) {
                var s: Float
                while (true) {
                    val p = v[k]
                    s = ((f[q] + q * q) - (f[p] + p * p)) / (2f * (q - p))
                    if (s <= z[k] && k > 0) k-- else break
                }
                if (s <= z[k]) { v[0] = q; z[0] = -inf; z[1] = inf; k = 0 } else { k++; v[k] = q; z[k] = s; z[k + 1] = inf }
            }
            k = 0
            for (q in 0 until len) { while (z[k + 1] < q) k++; val p = v[k]; d[q] = (q - p).toFloat() * (q - p) + f[p] }
        }
        for (x in 0 until w) { for (y in 0 until h) f[y] = g[y * w + x]; pass(h); for (y in 0 until h) g[y * w + x] = d[y] }
        for (y in 0 until h) { for (x in 0 until w) f[x] = g[y * w + x]; pass(w); for (x in 0 until w) g[y * w + x] = sqrt(d[x]) }
        return g
    }

    /** Background that the border fully encloses (can't be reached from the canvas edge) becomes white too. */
    internal fun fillHoles(a: FloatArray, w: Int, h: Int) {
        val outside = BooleanArray(w * h)
        val stack = IntArray(w * h); var top = 0
        fun seed(i: Int) { if (!outside[i] && a[i] < 0.5f) { outside[i] = true; stack[top++] = i } }
        for (x in 0 until w) { seed(x); seed((h - 1) * w + x) }
        for (y in 0 until h) { seed(y * w); seed(y * w + w - 1) }
        while (top > 0) {
            val i = stack[--top]; val x = i % w; val y = i / w
            if (x > 0) seed(i - 1); if (x < w - 1) seed(i + 1); if (y > 0) seed(i - w); if (y < h - 1) seed(i + w)
        }
        for (i in a.indices) if (!outside[i]) a[i] = 1f
    }

    /** Close to a Gaussian of this radius: three box blurs each way. */
    internal fun blurred(src: FloatArray, w: Int, h: Int, radius: Float): FloatArray {
        val r = max(1, (radius / 1.7f).roundToInt())
        var a = src.copyOf(); var b = FloatArray(w * h)
        repeat(3) {
            box(a, b, w, h, r, true); box(b, a, w, h, r, false)
        }
        return a
    }

    private fun box(src: FloatArray, dst: FloatArray, w: Int, h: Int, r: Int, horizontal: Boolean) {
        val len = if (horizontal) w else h; val lines = if (horizontal) h else w
        val norm = 1f / (2 * r + 1)
        for (l in 0 until lines) {
            fun at(k: Int): Float { val c = k.coerceIn(0, len - 1); return if (horizontal) src[l * w + c] else src[c * w + l] }
            var sum = 0f
            for (k in -r..r) sum += at(k)
            for (k in 0 until len) {
                if (horizontal) dst[l * w + k] = sum * norm else dst[k * w + l] = sum * norm
                sum += at(k + r + 1) - at(k - r)
            }
        }
    }
}
