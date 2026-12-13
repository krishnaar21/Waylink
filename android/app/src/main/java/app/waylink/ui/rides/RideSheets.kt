package app.waylink.ui.rides

import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.toArgb

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.remember
import app.waylink.ui.components.card
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.core.AppState
import app.waylink.core.Fmt
import app.waylink.core.Trip
import app.waylink.core.clock
import app.waylink.core.dMed
import app.waylink.core.dur
import app.waylink.core.tShort
import app.waylink.core.toGPX
import app.waylink.core.vehicleTitle
import app.waylink.data.AppViewModel
import app.waylink.data.Live
import app.waylink.ui.components.Btn
import app.waylink.ui.components.BtnKind
import app.waylink.ui.components.FormField
import app.waylink.ui.components.Input
import app.waylink.ui.components.Txt
import app.waylink.ui.logbook.SheetNav
import app.waylink.ui.logbook.SheetSpec
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W

private fun clip(t: String, n: Int = 18) = if (t.length > n) t.take(n - 1).trimEnd() + "…" else t

/** Ride sheets: "trip-detail:<id>", "trip-rename:<id>", "rec-end". */
fun rideSheet(key: String, s: AppState, live: Live, vm: AppViewModel, nav: SheetNav): SheetSpec? {
    val arg = key.substringAfter(':', "")
    val v = s.vehicle
    return when (key.substringBefore(':')) {
        // Every ride in one sheet, opened from the Last ride card (Krishna, 12-13: room for the charts on the page).
        "rides-all" -> SheetSpec("Your rides", "${app.waylink.core.plural(v.trips.size, "ride", "rides")} · newest first") {
            val f = app.waylink.core.Fmt(s.country.locale)
            // Week by week, newest first (Krishna, 12-13), each with its rides and distance.
            ridesByWeek(v.trips).forEachIndexed { i, (title, ts) ->
                if (i > 0) Spacer(Modifier.height(12.dp))
                app.waylink.ui.components.ListCard(title = "$title · ${app.waylink.core.plural(ts.size, "ride", "rides")}, ${f.num(ts.sumOf { it.km }, 0)} km") {
                    ts.forEachIndexed { j, t ->
                        if (j > 0) app.waylink.ui.components.Hairline()
                        EarlierRow(t, f) { nav.open("trip-detail:${t.id}") }
                    }
                }
            }
        }
        "trip-detail" -> {
            val t = v.trips.firstOrNull { it.id == arg } ?: return null
            SheetSpec(t.title, null) { TripBody(s, t, vm, nav) }
        }
        "trip-rename" -> {
            val t = v.trips.firstOrNull { it.id == arg } ?: return null
            SheetSpec("Name this ride", "Ride") { RenameBody(t, vm, nav) }
        }
        "rec-end" -> {
            val r = live.rec ?: return null
            SheetSpec("End this ride?", "${clip(vehicleTitle(s))} · recording") {
                val c = W.c
                val f = Fmt(s.country.locale)
                val short = r.km < 0.1
                Spacer(Modifier.height(16.dp))
                Stat3(
                    Triple("Distance", f.num(r.km, 1), "km"),
                    Triple("Time", clock((System.currentTimeMillis() - r.start) / 1000.0), ""),
                    Triple("Top", f.num(r.top), "km/h"),
                )
                Spacer(Modifier.height(14.dp))
                Txt(if (short) "This ride is under 100 m, so it won’t be kept." else "Saving adds ${f.num(r.km, 1)} km to the odometer and both trips.", T.sheetLead, c.ink2, Modifier.padding(horizontal = 16.dp))
                Spacer(Modifier.height(20.dp))
                Btn(if (short) "End ride" else "Save ride", { vm.stopRecording(true); nav.close() }, Modifier.fillMaxWidth(), kind = BtnKind.ACCENT, icon = "check")
                Spacer(Modifier.height(8.dp))
                Btn("Keep riding", nav::close, Modifier.fillMaxWidth(), kind = BtnKind.LINE)
                if (!short) {
                    Spacer(Modifier.height(8.dp))
                    Btn("Discard ride", { vm.stopRecording(false); nav.close() }, Modifier.fillMaxWidth(), kind = BtnKind.DANGER)
                }
            }
        }
        else -> null
    }
}

/** .stat3 on a raised background: three label / value / unit cells. */
@Composable
private fun Stat3(vararg cells: Triple<String, String, String>) {
    val c = W.c
    Row(Modifier.fillMaxWidth().border(1.dp, c.line, RoundedCornerShape(20.dp)).clip(RoundedCornerShape(20.dp)).background(c.raised).height(IntrinsicSize.Min)) {
        cells.forEachIndexed { i, (label, value, unit) ->
            if (i > 0) Box(Modifier.width(1.dp).fillMaxHeight().background(c.line))
            Column(Modifier.weight(1f).padding(16.dp)) {
                Txt(label, T.eyebrow, c.ink3, maxLines = 1)
                Spacer(Modifier.height(10.dp))
                Txt(value, T.big(if (value.length > 5) 26f else 30f), c.ink, maxLines = 1)
                Spacer(Modifier.height(6.dp))
                Txt(unit.ifEmpty { " " }, T.unit, c.ink3, maxLines = 1)
            }
        }
    }
}

@Composable
private fun TripBody(s: AppState, t: Trip, vm: AppViewModel, nav: SheetNav) {
    val c = W.c
    val ctx = LocalContext.current
    val f = Fmt(s.country.locale)
    val save = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/gpx+xml")) { uri: Uri? ->
        if (uri != null) try {
            ctx.contentResolver.openOutputStream(uri)?.use { it.write(toGPX(t).toByteArray(Charsets.UTF_8)) }
            vm.toast("Saved the GPX file.")
        } catch (e: Exception) { vm.toast("Couldn’t save the file.") }
    }
    // r35 Ride detail: the map in a card with six numbers under it, then Share and Save GPX.
    val fs = remember(s.vehicle) { app.waylink.core.fuelStats(s.vehicle) }
    val litres = fs.avg?.let { t.km / it }
    val cur = s.country.cur
    Txt("№${t.n.toString().padStart(3, '0')} · ${dMed(t.start)} · ${tShort(t.start)} to ${tShort(t.end)}", T.rowSub, c.ink3, Modifier.padding(start = 6.dp, end = 6.dp, top = 4.dp), maxLines = 1)
    Spacer(Modifier.height(20.dp))
    Column(Modifier.fillMaxWidth().card(20.dp)) {
        app.waylink.ui.components.RouteMap(t.pts, Modifier.padding(8.dp).fillMaxWidth().height(210.dp))
        // Distance and time lead in big type; the other four sit in the card's tray (Krishna, 12-13: the six equal
        // numbers were hard to scan).
        Row(Modifier.padding(start = 16.dp, end = 16.dp, top = 6.dp, bottom = 16.dp)) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Txt("Distance", T.rowSub, c.ink3, maxLines = 1)
                app.waylink.ui.components.BigValue(f.num(t.km, 1), "km", 30f)
            }
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Txt("Time", T.rowSub, c.ink3, maxLines = 1)
                app.waylink.ui.components.BigValue(if (t.sec < 3600) "${Math.round(t.sec / 60)}" else dur(t.sec), if (t.sec < 3600) "min" else null, 30f)
            }
        }
        val cells = listOf(
            Triple("Average", f.num(t.avg), "km/h"),
            Triple("Top", f.num(t.top), "km/h"),
            Triple("Fuel", litres?.let { f.num(it, 1) } ?: "—", "L"),
            Triple("Cost", litres?.let { "$cur${f.num(it * app.waylink.core.fuelPriceOf(s))}" } ?: "—", ""),
        )
        val trayLine = c.inkA(0.07f)
        Row(
            Modifier.fillMaxWidth().background(c.inkA(0.045f)).drawBehind {
                drawLine(trayLine, androidx.compose.ui.geometry.Offset(0f, 0f), androidx.compose.ui.geometry.Offset(size.width, 0f), 1.dp.toPx(),
                    pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
            }.padding(16.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            cells.forEach { (k, v, u) ->
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Txt(k, T.rowSub.copy(fontSize = 12.5.sp), c.ink3, maxLines = 1)
                    app.waylink.ui.components.BigValue(v, u.ifEmpty { null }, 17f)
                }
            }
        }
    }
    Spacer(Modifier.height(12.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        val accent = W.c.accent
        Btn("Share", { if (!app.waylink.data.RideCard.share(ctx, t, app.waylink.core.vehicleTitle(s), f, accent.toArgb())) vm.toast("Couldn’t make the picture.") },
            Modifier.weight(1f), kind = BtnKind.SOFT, icon = "copy")
        Btn("Save GPX", { save.launch("waylink-ride-${t.n}.gpx") }, Modifier.weight(1f), kind = BtnKind.SOFT, icon = "down")
    }
    Spacer(Modifier.height(8.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Btn("Rename", { nav.open("trip-rename:${t.id}") }, Modifier.weight(1f), kind = BtnKind.SOFT, icon = "edit")
        Btn("Delete", { vm.deleteTrip(t.id); nav.close() }, Modifier.weight(1f), kind = BtnKind.DANGER, icon = "trash")
    }
}

@Composable
private fun RenameBody(t: Trip, vm: AppViewModel, nav: SheetNav) {
    var name by rememberSaveable(t.id) { mutableStateOf(t.title) }
    Box(Modifier.padding(top = 18.dp)) { Input(name, { name = it }, placeholder = t.title, label = "Ride name", maxLength = 60) }
    Spacer(Modifier.height(24.dp))
    Btn("Save", { vm.renameTrip(t.id, name); nav.back() }, Modifier.fillMaxWidth())
}

/** Rides grouped by week (Monday first): "This week", "Last week", then "1 – 7 Dec". */
internal fun ridesByWeek(trips: List<app.waylink.core.Trip>): List<Pair<String, List<app.waylink.core.Trip>>> {
    val zone = java.time.ZoneId.systemDefault()
    fun weekStart(ms: Long) = java.time.Instant.ofEpochMilli(ms).atZone(zone).toLocalDate()
        .with(java.time.temporal.TemporalAdjusters.previousOrSame(java.time.DayOfWeek.MONDAY))
    val thisWeek = java.time.LocalDate.now(zone).with(java.time.temporal.TemporalAdjusters.previousOrSame(java.time.DayOfWeek.MONDAY))
    val dm = java.time.format.DateTimeFormatter.ofPattern("d MMM")
    val out = mutableListOf<Pair<java.time.LocalDate, MutableList<app.waylink.core.Trip>>>()
    for (t in trips.sortedByDescending { it.start }) {
        val ws = weekStart(t.start)
        if (out.isNotEmpty() && out.last().first == ws) out.last().second += t else out += ws to mutableListOf(t)
    }
    return out.map { (ws, ts) ->
        val days = java.time.temporal.ChronoUnit.DAYS.between(ws, thisWeek)
        val end = ws.plusDays(6)
        val title = when (days) {
            0L -> "This week"
            7L -> "Last week"
            else -> "${if (ws.month == end.month) ws.dayOfMonth.toString() else ws.format(dm)} – ${end.format(dm)}"
        }
        title to ts.toList()
    }
}
