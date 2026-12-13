package app.waylink.ui.shell

import androidx.compose.ui.text.drawText
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.layout
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.core.AppState
import app.waylink.core.DAY_MS
import app.waylink.core.Due
import app.waylink.core.Fmt
import app.waylink.core.ServiceStatus
import app.waylink.core.modelName
import app.waylink.core.sortedService
import app.waylink.core.vehicleTitle
import app.waylink.data.Live
import app.waylink.ui.components.BigValue
import app.waylink.ui.components.BikeArt
import app.waylink.ui.components.Btn
import app.waylink.ui.components.BtnKind
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.Ic
import app.waylink.ui.components.LinkText
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.ListRow
import app.waylink.ui.components.Page
import app.waylink.ui.components.PageHead
import app.waylink.ui.components.Txt
import app.waylink.ui.components.card
import app.waylink.ui.components.pressable
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W
import app.waylink.ui.today.CardTitle
import app.waylink.ui.today.sentence
import kotlin.math.ceil

/**
 * The Bike tab (Widgets, Krishna 2026-12-13): the bike card like Today's with a status sentence and Odometer and
 * Bluetooth in its tray, then Care with progress to the next due, the fuel trend, one list, and the latest entries.
 */
@Composable
internal fun BikeScreen(s: AppState, live: Live, bottom: Dp, page: (String) -> Unit, sheet: (String) -> Unit) {
    val c = W.c
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    val v = s.vehicle
    val cur = s.country.cur
    val due = remember(v) { app.waylink.core.needsYou(v) }
    val fs = remember(v) { app.waylink.core.fuelStats(v) }
    val list = remember(v) { sortedService(v) }
    val conn = connText(s, live)
    val now = System.currentTimeMillis()
    val ins = s.glove.firstOrNull { it.slot == "${v.id}:insurance" }?.expiry
    Page(bottom) {
        PageHead("Bike", "Care, fuel and papers")
        // The bike card.
        Column(Modifier.fillMaxWidth().card(20.dp).padding(start = 16.dp, end = 16.dp, top = 16.dp)) {
            Row(verticalAlignment = Alignment.Top) {
                Column(Modifier.weight(1f)) {
                    Row(Modifier.pressable(label = "Switch vehicle") { sheet("garage") }, verticalAlignment = Alignment.CenterVertically) {
                        Txt(vehicleTitle(s), T.rowTitle.copy(fontSize = 21.sp, fontWeight = androidx.compose.ui.text.font.FontWeight(650), lineHeight = 26.sp), c.ink, Modifier.weight(1f, fill = false), maxLines = 1)
                        Spacer(Modifier.width(6.dp))
                        app.waylink.ui.today.ThickChevron(c.ink2)
                    }
                    Spacer(Modifier.height(6.dp))
                    Txt((if (v.nickname.isNotBlank()) modelName(s, s.model) + " · " else "") + v.plate.ifBlank { "No plate" }, T.rowSub, c.ink3, maxLines = 1)
                    Btn("Edit", { sheet("vehicle:${v.id}") }, Modifier.padding(top = 8.dp), kind = BtnKind.LINE, icon = "edit", small = true, compact = true)
                }
                Spacer(Modifier.width(12.dp))
                // Never mirrored: the photo shows as taken (Krishna).
                BikeArt(Modifier.size(width = 100.dp, height = 86.dp), 0.dp, v.colour, v.photo, bare = true)
            }
            Spacer(Modifier.height(14.dp))
            Hairline()
            val next = list.firstOrNull()
            val parts = mutableListOf("${f.num(v.odo)} km" to true, " on the clock." to false)
            if (next != null) {
                val (value, unit) = dueText(next.st, f)
                parts += if (next.st.status == Due.OVERDUE) listOf(" ${next.item.name} is " to false, "$value $unit" to true, "." to false)
                else listOf(" Next, ${next.item.name.lowercase()} in " to false, "$value $unit" to true, "." to false)
            }
            if (ins != null) {
                if (ins < now) parts += listOf(" Insurance has " to false, "expired" to true, "." to false)
                else if (ins - now < 45 * DAY_MS) parts += listOf(" Insurance ends in " to false, "${ceil((ins - now).toDouble() / DAY_MS).toInt()} days" to true, "." to false)
            }
            BasicText(sentence(parts, c.ink, c.ink3), Modifier.fillMaxWidth().padding(top = 12.dp), style = T.body.copy(fontSize = 17.sp, lineHeight = 25.sp))
            Column(Modifier.padding(top = 14.dp).bleedX(16)) {
                TrayLine()
                Column(Modifier.fillMaxWidth().background(c.inkA(0.045f)).padding(4.dp)) {
                    ListRow("Odometer", icon = "gauge", end = "${f.num(Math.floor(v.odo))} km", onClick = { sheet("odo") })
                    Hairline()
                    ListRow("Bluetooth", icon = "bt", end = conn, onClick = { sheet("pair") })
                }
            }
        }

        // Care: the two nearest jobs with how much of their interval is used.
        if (list.isNotEmpty()) {
            Spacer(Modifier.height(20.dp))
            Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
                CardTitle("Care") { app.waylink.ui.today.HeadNote("Logbook") { page("logbook") } }
                list.take(2).forEachIndexed { i, r ->
                    if (i > 0) Box(Modifier.padding(vertical = 12.dp)) { Hairline() }
                    val (value, unit) = dueText(r.st, f)
                    val tone = when (r.st.status) { Due.OVERDUE -> c.red; Due.SOON -> c.amber; Due.OK -> c.ink }
                    Column(Modifier.fillMaxWidth().pressable(label = r.item.name, scale = 0.99f) { sheet("svc:${r.item.id}") }) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Txt(r.item.name, T.rowTitle, c.ink, Modifier.weight(1f), maxLines = 1)
                            Spacer(Modifier.width(8.dp))
                            Txt(if (r.st.status == Due.OVERDUE) "$value $unit" else "in $value $unit", T.rowSub.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), if (tone == c.ink) c.ink3 else tone, maxLines = 1)
                        }
                        Box(Modifier.padding(top = 8.dp).fillMaxWidth().height(6.dp).clip(CircleShape).background(c.inkA(0.08f))) {
                            Box(Modifier.fillMaxWidth(r.st.frac.toFloat().coerceIn(0.03f, 1f)).height(6.dp).clip(CircleShape).background(tone))
                        }
                        Txt(if (r.item.everyKm > 0) "Every ${f.num(r.item.everyKm)} km" else if (r.item.everyDays > 0) "Every ${r.item.everyDays} days" else "Once",
                            T.rowSub.copy(fontSize = 12.5.sp), c.ink3, Modifier.padding(top = 8.dp))
                    }
                }
            }
        }

        // Fuel: mileage with its trend over the last tanks.
        Spacer(Modifier.height(20.dp))
        Column(Modifier.fillMaxWidth().card(20.dp).pressable(label = "Fuel", scale = 0.99f) { page("fuel") }.padding(16.dp)) {
            CardTitle("Fuel") { app.waylink.ui.today.HeadNote("All fills") { page("fuel") } }
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                BigValue(fs.avg?.let { f.num(it, 1) } ?: "—", "km/L", 30f)
                Txt(fs.costPerKm?.let { "$cur${f.num(it, 1)}/km" + if (fs.onReserve) " · on reserve" else "" } ?: "Log 2 full tanks", T.rowSub, c.ink3, maxLines = 1)
            }
            // The last tanks as a soft area chart, full width, with the usual mileage dashed (Krishna, 12-13).
            val vals = fs.tanks.takeLast(8).map { it.kmpl }
            if (vals.size > 1) FuelTrend(vals, fs.avg, f, Modifier.padding(top = 14.dp).fillMaxWidth().height(96.dp))
        }

        Spacer(Modifier.height(20.dp))
        ListCard {
            ListRow("Logbook", if (due == 0) "Service and checks" else "$due need care", icon = "wrench", onClick = { page("logbook") })
            Hairline(66.dp)
            ListRow("Papers", "RC, insurance, PUC", icon = "folder", onClick = { sheet("glovebox") })
            Hairline(66.dp)
            ListRow("Spec sheet", "Oil, tyres, chain, plugs", icon = "spec", onClick = { sheet("specs") })
        }

        // Recent: the latest fill-up and workshop visit.
        val lastFill = v.fuel.maxByOrNull { it.ts }
        val lastRec = v.records.maxByOrNull { it.date }
        if (lastFill != null || lastRec != null) {
            Spacer(Modifier.height(20.dp))
            ListCard(title = "Recent") {
                if (lastFill != null) ListRow("Fuel · ${f.num(lastFill.litres, 1)} L", "${f.ago(lastFill.ts)} · $cur${f.num(lastFill.cost)}", icon = "fuel", chevron = false)
                if (lastRec != null) {
                    if (lastFill != null) Hairline()
                    ListRow(lastRec.title, "${f.ago(lastRec.date)} · ${f.num(lastRec.odo)} km", icon = "wrench", chevron = false)
                }
            }
        }
    }
}

/** "340 km", "12 days", "120 km overdue". */
internal fun dueText(st: ServiceStatus, f: Fmt): Pair<String, String> = when {
    st.status == Due.OVERDUE && st.overdueKm > 0 -> f.short(st.overdueKm) to "km overdue"
    st.status == Due.OVERDUE -> f.short(st.overdueDays.toDouble()) to (if (st.overdueDays == 1) "day overdue" else "days overdue")
    st.byTime || st.remKm == null -> f.short(st.remDays?.toDouble()) to (if (st.remDays == 1) "day" else "days")
    else -> f.short(st.remKm) to "km"
}

/** A smooth-ish line through values, scaled to the box. */
@Composable
private fun Spark(vals: List<Double>, modifier: Modifier) {
    val ink = W.c.ink
    Canvas(modifier) {
        if (vals.size < 2) return@Canvas
        val lo = vals.min(); val hi = vals.max(); val span = (hi - lo).takeIf { it > 0 } ?: 1.0
        val pts = vals.mapIndexed { i, x -> Offset(size.width * i / (vals.size - 1), (size.height - 3.dp.toPx()) * (1 - ((x - lo) / span).toFloat()) + 1.5.dp.toPx()) }
        val p = Path().apply {
            moveTo(pts[0].x, pts[0].y)
            for (i in 1 until pts.size) {
                val a = pts[i - 1]; val b = pts[i]; val mx = (a.x + b.x) / 2
                cubicTo(mx, a.y, mx, b.y, b.x, b.y)
            }
        }
        drawPath(p, ink, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/** Lets a tray run to the card edges past its [dp] side padding. */
private fun Modifier.bleedX(dp: Int): Modifier = this.layout { measurable, constraints ->
    val extra = (dp * 2).dp.roundToPx()
    val w = constraints.maxWidth + extra
    val p = measurable.measure(constraints.copy(minWidth = w, maxWidth = w))
    layout(constraints.maxWidth, p.height) { p.place(-(extra / 2), 0) }
}

/** The tray's top edge: a lighter dashed line, square to the card's sides (r35). */
@Composable
private fun TrayLine() {
    val line = W.c.inkA(0.07f)
    androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().height(1.dp)) {
        drawLine(line, androidx.compose.ui.geometry.Offset(0f, 0.5f), androidx.compose.ui.geometry.Offset(size.width, 0.5f), 1.dp.toPx(),
            pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
    }
}

/** Mileage over the last tanks: a smooth line over a soft fill, a dot on each tank, the last labelled, the usual dashed. */
@Composable
private fun FuelTrend(vals: List<Double>, usual: Double?, f: app.waylink.core.Fmt, modifier: Modifier) {
    val c = W.c
    val accent = c.accent; val card = c.card; val dash = c.inkA(0.25f); val ink3 = c.ink3; val ink = c.ink
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    val small = T.rowSub.copy(fontSize = 11.sp, color = ink3)
    val bold = T.rowSub.copy(fontSize = 12.sp, fontWeight = androidx.compose.ui.text.font.FontWeight(650), color = ink)
    Canvas(modifier.semantics { contentDescription = "Mileage over the last ${vals.size} tanks, latest ${f.num(vals.last(), 1)} km per litre" }) {
        val top = 18.dp.toPx(); val h = size.height - top; val w = size.width; val pad = 6.dp.toPx()
        val all = vals + listOfNotNull(usual)
        val lo = all.min() * 0.96; val hi = all.max() * 1.02; val span = maxOf(hi - lo, 0.001)
        fun y(v: Double) = (top + h - pad - (h - pad * 2) * ((v - lo) / span)).toFloat()
        val pts = vals.mapIndexed { i, v -> androidx.compose.ui.geometry.Offset(pad + (w - pad * 2) * i / (vals.size - 1), y(v)) }
        val line = androidx.compose.ui.graphics.Path().apply {
            moveTo(pts[0].x, pts[0].y)
            for (i in 1 until pts.size) { val a = pts[i - 1]; val b = pts[i]; val mx = (a.x + b.x) / 2; cubicTo(mx, a.y, mx, b.y, b.x, b.y) }
        }
        val area = androidx.compose.ui.graphics.Path().apply { addPath(line); lineTo(pts.last().x, size.height); lineTo(pts[0].x, size.height); close() }
        drawPath(area, androidx.compose.ui.graphics.Brush.verticalGradient(listOf(accent.copy(alpha = 0.18f), accent.copy(alpha = 0f))))
        if (usual != null) {
            val uy = y(usual)
            drawLine(dash, androidx.compose.ui.geometry.Offset(0f, uy), androidx.compose.ui.geometry.Offset(w, uy), 1.dp.toPx(),
                pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 4.dp.toPx())))
            drawText(measurer, "usual", androidx.compose.ui.geometry.Offset(2.dp.toPx(), uy - 16.dp.toPx()), small)
        }
        drawPath(line, accent, style = androidx.compose.ui.graphics.drawscope.Stroke(2.2.dp.toPx(), cap = androidx.compose.ui.graphics.StrokeCap.Round, join = androidx.compose.ui.graphics.StrokeJoin.Round))
        pts.forEachIndexed { i, p ->
            if (i == pts.size - 1) drawCircle(accent, 4.5.dp.toPx(), p)
            else { drawCircle(card, 3.dp.toPx(), p); drawCircle(accent, 3.dp.toPx(), p, style = androidx.compose.ui.graphics.drawscope.Stroke(1.5.dp.toPx())) }
        }
        val label = measurer.measure(f.num(vals.last(), 1), bold)
        val lx = (pts.last().x - label.size.width / 2f).coerceAtMost(w - label.size.width.toFloat())
        drawText(label, topLeft = androidx.compose.ui.geometry.Offset(lx, pts.last().y - 13.dp.toPx() - label.size.height / 2f))
    }
}
