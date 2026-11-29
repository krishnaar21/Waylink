package app.waylink.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue

class StickerTest {
    private val red = 0xFFC0201A.toInt()
    private val grey = 0xFF808080.toInt()

    /** A 200×160 grey photo with a red "bike": a ring (a wheel, with a hole) and a speck far away. */
    private fun photo(): Pair<Sticker.Img, FloatArray> {
        val w = 200; val h = 160
        val px = IntArray(w * h) { grey }
        val mask = FloatArray(w * h)
        for (y in 0 until h) for (x in 0 until w) {
            val d = Math.hypot((x - 100).toDouble(), (y - 80).toDouble())
            if (d in 20.0..45.0) { px[y * w + x] = red; mask[y * w + x] = 1f }
        }
        mask[5 * w + 5] = 1f // a speck the segmenter half-saw; it shouldn't get its own sticker
        return Sticker.Img(w, h, px) to mask
    }

    private fun Sticker.Img.at(x: Int, y: Int) = px[y * w + x]
    private fun alpha(p: Int) = p ushr 24

    @Test fun `a ring becomes a die-cut sticker`() {
        val (src, mask) = photo()
        val s = assertNotNull(Sticker.make(src, mask))
        // Cropped to the ring (91 px across) plus border and shadow room, not the whole photo with the speck.
        assertTrue(s.w in 100..150, "width ${s.w}")
        val cx = s.w / 2; val cy = s.h / 2
        // The bike keeps its colour…
        assertEquals(red, s.at(cx + 32, cy))
        // …the hole in the middle is filled white…
        assertEquals(0xFFFFFFFF.toInt(), s.at(cx, cy))
        // …a white border just outside the ring…
        assertEquals(0xFFFFFFFF.toInt(), s.at(cx + 47, cy))
        // …a soft, dark, partly see-through shadow below, and clear corners.
        val below = s.at(cx, s.h - 1 - (s.h - (cy + 45)) / 2 + 2)
        assertTrue(alpha(below) in 1..120 && (below and 0xFFFFFF) == 0, "shadow ${Integer.toHexString(below)}")
        assertEquals(0, alpha(s.at(0, 0)))
    }

    @Test fun `no subject means no sticker`() {
        val (src, _) = photo()
        assertNull(Sticker.make(src, FloatArray(src.w * src.h)))
        val tiny = FloatArray(src.w * src.h).also { it[50 * src.w + 50] = 1f }
        assertNull(Sticker.make(src, tiny), "a speck isn't a bike")
    }

    @Test fun `distance is euclidean`() {
        val on = BooleanArray(25).also { it[12] = true }
        val d = Sticker.distance(on, 5, 5)
        assertEquals(0f, d[12]); assertEquals(1f, d[13]); assertEquals(2f, d[14])
        assertEquals(Math.sqrt(8.0).toFloat(), d[0], 1e-4f)
    }
}
