package app.waylink.ui.fuel

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.ui.draw.drawBehind
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.core.AppState
import app.waylink.core.Fmt
import app.waylink.core.FuelStats
import app.waylink.core.dMed
import app.waylink.core.dShort
import app.waylink.core.fuelPriceOf
import app.waylink.core.fuelStats
import app.waylink.core.plural
import app.waylink.core.vehicleTitle
import app.waylink.ui.components.BigValue
import app.waylink.ui.components.Btn
import app.waylink.ui.components.BtnKind
import app.waylink.ui.components.CircleBtn
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.Ic
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.Page
import app.waylink.ui.components.PageHead
import app.waylink.ui.components.Segs
import app.waylink.ui.components.Tone
import app.waylink.ui.components.Txt
import app.waylink.ui.components.card
import app.waylink.ui.components.pressable
import app.waylink.ui.theme.Mono
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min

interface FuelActions {
    fun back()
    fun sheet(key: String)
    fun help(key: String)
}

private val WORDS = listOf("no", "one", "two", "three")

/** The Fuel page, a port of fuel() in web-v0/js/views.js. */
@Composable
fun FuelScreen(s: AppState, act: FuelActions, bottom: Dp) {
    val c = W.c
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    val v = s.vehicle
    val fs = remember(v) { fuelStats(v) }
    val cur = s.country.cur
    val entries = remember(v.fuel) { v.fuel.sortedWith(compareByDescending<app.waylink.core.FuelEntry> { it.odo }.thenByDescending { it.ts }) }
    val kmplById = remember(fs) { fs.tanks.associate { it.id to it.kmpl } }
    val tankL = f.num(fs.tank, if (fs.tank % 1 != 0.0) 1 else 0)
    val hasRange = fs.range != null

    Page(bottom) {
        // The floating bar's round button carries + on this page; other bar styles keep it here.
        val barBack = app.waylink.ui.components.LocalBarBack.current
        val plus: (@Composable androidx.compose.foundation.layout.RowScope.() -> Unit)? =
            if (barBack) null else { { CircleBtn("plus", "Log fuel", { act.sheet("fuel:new") }) } }
        PageHead("Fuel", "Full tank to full tank", onBack = act::back, action = plus)

        // Range card (Widgets, Krishna 2026-12-13): km left with a reserve chip, the 6-bar E–F gauge,
        // one line on how it was worked out, then Log fuel and Pumps nearby.
        Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Txt("Range left", T.eyebrow, c.ink3, Modifier.weight(1f))
                if (fs.onReserve) Box(Modifier.height(24.dp).clip(RoundedCornerShape(999.dp)).background(c.tintRed).padding(horizontal = 10.dp), contentAlignment = Alignment.Center) {
                    Txt("On reserve", T.eyebrow.copy(fontSize = 12.5.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), c.red, maxLines = 1)
                }
            }
            Spacer(Modifier.height(8.dp))
            if (hasRange) BigValue("≈" + f.num(fs.range), "km", 34f) else Txt("—", T.verdict, c.ink)
            Spacer(Modifier.height(14.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Txt("E", T.eyebrow.copy(fontSize = 12.sp), c.ink3)
                Spacer(Modifier.width(8.dp))
                Segs(List(6) { i -> if (i < (fs.bars ?: 0)) (if (fs.onReserve) Tone.BAD else Tone.NEUTRAL) else null }, Modifier.weight(1f), height = 7.dp, gap = 4.dp)
                Spacer(Modifier.width(8.dp))
                Txt("F", T.eyebrow.copy(fontSize = 12.sp), c.ink3)
            }
            Spacer(Modifier.height(10.dp))
            Txt(
                (if (fs.litresLeft != null) "≈${f.num(fs.litresLeft, 1)} of $tankL L" else "$tankL L tank · ${f.num(fs.reserve, 1)} L reserve") +
                    (if (fs.sinceFull != null) " · ${f.num(fs.sinceFull)} km since full" else ""),
                T.rowSub, c.ink3,
            )
            Spacer(Modifier.height(14.dp))
            app.waylink.ui.components.Hairline()
            Spacer(Modifier.height(14.dp))
            val n = fs.tanks.size
            Txt(
                when {
                    hasRange -> "Based on your last ${if (n >= 3) "three" else WORDS.getOrElse(n) { n.toString() }} full ${if (n == 1) "tank" else "tanks"} at ${f.num(fs.avg, 1)}\u00A0km\u2060/\u2060L."
                    v.fuel.isNotEmpty() -> "Fill to the brim once more to see your range."
                    else -> "Log a full tank to see your range."
                },
                T.rowSub, c.ink2,
            )
            if (!hasRange || fs.tanks.size < 3) Txt("What’s “to the brim”?", T.link, c.ink2, Modifier.padding(top = 6.dp).pressable(label = "What filling to the brim means") { act.help("brim") })
            Row(Modifier.padding(top = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Btn("Log fuel", { act.sheet("fuel:new") }, Modifier.weight(1f), icon = "fuel")
                Btn("Pumps nearby", { act.sheet("nearby:fuel") }, Modifier.weight(1f), kind = BtnKind.SOFT, icon = "pin")
            }
        }
        if (app.waylink.ui.components.DummyAds.top(s)) app.waylink.ui.components.AdBanner(3, Modifier.padding(top = 14.dp)) { act.sheet(app.waylink.ui.components.DummyAds.REMOVE) }

        // Mileage (r35): last tank big, usual beside it, a soft trend line, then three money stats.
        val n = fs.tanks.size
        Column(Modifier.fillMaxWidth().padding(top = 12.dp).card(20.dp).padding(16.dp)) {
            app.waylink.ui.today.CardTitle("Mileage") {
                Box(Modifier.size(22.dp).pressable(label = "About mileage") { act.help("mileage") }, contentAlignment = Alignment.Center) { Ic("info", size = 15.dp, tint = c.ink4) }
            }
            if (n == 0) Txt("Fill to full twice to see km/L.", T.row.copy(fontSize = 14.5.sp), c.ink3)
            else Row(verticalAlignment = Alignment.Bottom) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    BigValue(f.num(fs.lastTank, 1), "km/L", 28f)
                    Txt(fs.avg?.let { "Usual ${f.num(it, 1)} km/L" } ?: "Last tank", T.rowSub.copy(fontSize = 12.5.sp), c.ink3, Modifier.widthIn(max = 130.dp), maxLines = 2)
                }
                if (n >= 2) FuelTrend(fs.tanks.takeLast(6).map { it.kmpl }, Modifier.size(width = 150.dp, height = 50.dp))
            }
            Box(Modifier.padding(top = 14.dp)) { Hairline() }
            Row(Modifier.fillMaxWidth().padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                MiniStat("Cost per km", if (fs.costPerKm != null) cur + f.num(fs.costPerKm, 1) else "—", Modifier.weight(1f))
                MiniStat("Price per L", cur + f.num(fuelPriceOf(s)), Modifier.weight(1f)) { act.sheet("fuelprice") }
                MiniStat("Last 30 days", cur + f.short(fs.last30.cost), Modifier.weight(1f))
            }
        }

        // Fill-ups (r35): grey pump tile, litres and cost, when and odometer, a Full / Top-up tag.
        var showAll by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
        Column(Modifier.fillMaxWidth().padding(top = 12.dp).card(20.dp, empty = entries.isEmpty()).padding(16.dp)) {
            app.waylink.ui.today.CardTitle("Fill-ups") {
                if (entries.size > 5) Txt(if (showAll) "Fewer" else "All ${entries.size}", T.rowSub.copy(fontWeight = FontWeight.SemiBold), c.ink,
                    Modifier.pressable(label = if (showAll) "Show fewer" else "Show all fill-ups") { showAll = !showAll }, maxLines = 1)
            }
            if (entries.isEmpty()) Txt("No fill-ups yet. Tap + at the pump.", T.row.copy(fontSize = 14.5.sp), c.ink3.copy(alpha = 0.8f))
            else {
                val ads = app.waylink.ui.components.DummyAds.lists(s)
                val shown = if (showAll) entries else entries.take(5)
                shown.forEachIndexed { i, e ->
                    if (ads && i == 3) { Hairline(); app.waylink.ui.components.AdRow(3, start = 0.dp) }
                    if (i > 0) Hairline()
                    Row(
                        Modifier.fillMaxWidth().pressable(label = "Fill-up, ${dMed(e.ts)}", scale = 0.99f) { act.sheet("fuel:${e.id}") }
                            .padding(top = if (i == 0) 0.dp else 12.dp, bottom = if (i == shown.size - 1) 0.dp else 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        app.waylink.ui.components.IconTile("fuel", size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON)
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                            Txt("${f.num(e.litres, 1)} L · $cur${f.num(e.cost)}", T.body.copy(fontSize = 15.5.sp, fontWeight = FontWeight(550)), c.ink, maxLines = 1)
                            Txt("${whenText(e.ts, f)} · ${f.num(e.odo)} km" + (kmplById[e.id]?.let { " · ${f.num(it, 1)} km/L" } ?: ""), T.rowSub.copy(fontSize = 13.sp), c.ink3, maxLines = 1)
                        }
                        FuelTag(e.full)
                    }
                }
                if (ads && shown.size <= 3) { Hairline(); app.waylink.ui.components.AdRow(3, start = 0.dp) }
            }
        }

        // Running costs kept from the old Cost section, so nothing is lost.
        val service = v.records.sumOf { it.cost }
        Column(Modifier.fillMaxWidth().padding(top = 12.dp).card(20.dp).padding(16.dp)) {
            app.waylink.ui.today.CardTitle("Cost to run") {
                Box(Modifier.size(22.dp).pressable(label = "About cost") { act.help("cost") }, contentAlignment = Alignment.Center) { Ic("info", size = 15.dp, tint = c.ink4) }
            }
            Kv("All fuel", cur + f.num(fs.totalSpent))
            Hairline()
            Kv("Service & repairs", cur + f.num(service))
            Hairline()
            Kv("Total", cur + f.num(fs.totalSpent + service))
            Hairline()
            Kv("Last 30 days", "${plural(fs.last30.count, "fill", "fills")} · ${f.num(fs.last30.litres, 1)} L", last = true)
        }
        Txt("Mileage is counted between full tanks only.", T.row.copy(fontSize = 13.5.sp, lineHeight = 21.sp), c.ink3, Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp))
    }
}

/** "3 days ago" for the last week, then "10 Dec". */
private fun whenText(ts: Long, f: Fmt): String =
    if (System.currentTimeMillis() - ts < 7 * 86_400_000L) f.ago(ts).replaceFirstChar { it.uppercase() } else app.waylink.core.dShort(ts)

/** .srow cell: small grey label over a 17 bold value; tap edits when given. */
@Composable
private fun MiniStat(label: String, value: String, modifier: Modifier, onClick: (() -> Unit)? = null) {
    val c = W.c
    Column(modifier.then(if (onClick != null) Modifier.pressable(label = "$label, $value", onClick = onClick) else Modifier), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Txt(label, T.rowSub.copy(fontSize = 12.sp, fontWeight = FontWeight.Medium), c.ink3, maxLines = 1)
            if (onClick != null) Ic("edit", size = 11.dp, tint = c.ink4)
        }
        Txt(value, T.body.copy(fontSize = 17.sp, fontWeight = FontWeight(650)), c.ink, maxLines = 1)
    }
}

/** .tag: Full is a soft filled pill, Top-up a dashed outline. */
@Composable
private fun FuelTag(full: Boolean) {
    val c = W.c
    val line = c.line
    Txt(if (full) "Full" else "Top-up", T.chip.copy(fontSize = 11.5.sp, fontWeight = FontWeight.SemiBold), c.ink2,
        Modifier.clip(RoundedCornerShape(999.dp)).background(if (full) c.inkA(0.06f) else Color.Transparent)
            .drawBehind {
                if (!full) drawRoundRect(line, cornerRadius = androidx.compose.ui.geometry.CornerRadius(size.height / 2),
                    style = Stroke(1.dp.toPx(), pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx()))))
            }
            .padding(horizontal = 9.dp, vertical = 4.dp), maxLines = 1)
}

/** The mileage sparkline with a soft fill and an end dot, like the mock's week line. */
@Composable
private fun FuelTrend(vals: List<Double>, modifier: Modifier) {
    val ink = W.c.ink
    val card = W.c.card
    androidx.compose.foundation.Canvas(modifier) {
        if (vals.size < 2) return@Canvas
        val lo = vals.min(); val hi = vals.max(); val span = (hi - lo).takeIf { it > 0 } ?: 1.0
        val pts = vals.mapIndexed { i, x -> androidx.compose.ui.geometry.Offset(size.width * i / (vals.size - 1), size.height - 4.dp.toPx() - (size.height - 8.dp.toPx()) * ((x - lo) / span).toFloat()) }
        val line = androidx.compose.ui.graphics.Path().apply {
            moveTo(pts[0].x, pts[0].y)
            for (i in 1 until pts.size) { val a = pts[i - 1]; val b = pts[i]; val mx = (a.x + b.x) / 2; cubicTo(mx, a.y, mx, b.y, b.x, b.y) }
        }
        val area = androidx.compose.ui.graphics.Path().apply { addPath(line); lineTo(size.width, size.height); lineTo(0f, size.height); close() }
        drawPath(area, androidx.compose.ui.graphics.Brush.verticalGradient(listOf(ink.copy(alpha = 0.14f), ink.copy(alpha = 0f))))
        drawPath(line, ink, style = Stroke(1.8.dp.toPx(), cap = androidx.compose.ui.graphics.StrokeCap.Round, join = androidx.compose.ui.graphics.StrokeJoin.Round))
        val e = pts.last()
        drawCircle(card, 3.5.dp.toPx(), e)
        drawCircle(ink, 3.5.dp.toPx(), e, style = Stroke(2.dp.toPx()))
    }
}

@Composable
private fun Kv(label: String, value: String, edit: Boolean = false, last: Boolean = false, onClick: (() -> Unit)? = null) {
    val c = W.c
    Row(
        Modifier.fillMaxWidth().then(if (onClick != null) Modifier.pressable(label = "$label, $value", onClick = onClick) else Modifier).padding(top = 11.dp, bottom = if (last) 0.dp else 11.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Txt(label, T.body.copy(fontSize = 15.sp, lineHeight = 21.sp), c.ink2, Modifier.weight(1f), maxLines = 1)
        Txt(value, T.body.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, lineHeight = 21.sp), c.ink, Modifier.padding(start = 12.dp), maxLines = 1)
        if (edit) {
            Spacer(Modifier.width(8.dp))
            Ic("edit", size = 16.dp, tint = c.ink4)
        }
    }
}

private fun clip(t: String, n: Int) = if (t.length > n) t.take(n - 1).trimEnd() + "…" else t
