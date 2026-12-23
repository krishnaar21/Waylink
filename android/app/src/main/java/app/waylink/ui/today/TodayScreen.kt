package app.waylink.ui.today

import androidx.compose.ui.draw.drawBehind
import app.waylink.ui.components.fitScrollX
import app.waylink.ui.components.fitScrollY
import android.content.Context
import android.os.BatteryManager
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import app.waylink.ui.components.StickyBar
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.animation.togetherWith
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.layout
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.core.AppState
import app.waylink.core.Due
import app.waylink.core.Fmt
import app.waylink.core.ServiceRow
import app.waylink.core.fuelStats
import app.waylink.core.modelName
import app.waylink.core.periodStats
import app.waylink.core.sortedService
import app.waylink.core.vehicleTitle
import app.waylink.core.verdictOf
import app.waylink.core.weekStart
import app.waylink.data.LinkState
import app.waylink.data.Live
import app.waylink.data.Weather
import app.waylink.ui.components.BigValue
import app.waylink.ui.components.BikeArt
import app.waylink.ui.components.Btn
import app.waylink.ui.components.BtnKind
import app.waylink.ui.components.CircleBtn
import app.waylink.ui.components.Dot
import app.waylink.ui.components.FuelBars
import app.waylink.ui.components.Hero
import app.waylink.ui.components.Ic
import app.waylink.ui.components.IconTile
import app.waylink.ui.components.Hairline
import androidx.compose.ui.draw.shadow
import app.waylink.ui.components.LinkText
import app.waylink.ui.components.SectionHead
import app.waylink.ui.components.Segs
import app.waylink.ui.components.ServiceGauge
import app.waylink.ui.components.Tone
import app.waylink.ui.components.Txt
import app.waylink.ui.components.card
import app.waylink.ui.components.pressable
import app.waylink.ui.components.rise
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W
import java.time.LocalDate
import java.time.format.TextStyle as JTextStyle
import java.util.Locale
import kotlin.math.max
import kotlin.math.roundToInt

/** Things Today can open. Screens not yet built on Android show a short note instead. */
interface TodayActions {
    fun garage()
    fun sos()
    fun pair()
    /** Start pairing straight away: the pick list, or the "No bike linked" intro (web pair-intro). */
    fun pairNew() = pair()
    fun reconnect() = pair()
    fun cancelLink() = pair()
    fun ride()
    fun logbook()
    fun service(id: String)
    fun alerts()
    fun fuel()
    fun trip(which: String)
    fun rides()
    fun glovebox()
    fun weather()
    fun readingsHelp()
    /** Leaves a developer preview state. */
    fun exitPreview() {}
    /** A quick link: "tab:<key>", "page:<key>", "record", "ride", or a sheet key. */
    fun open(key: String) {}
}

/** The Today tab, a faithful port of today() in web-v0/js/views.js. */
@Composable
fun TodayScreen(s: AppState, live: Live, act: TodayActions, bottomPadding: Dp) {
    val c = W.c
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    val v = s.vehicle
    val list = remember(v) { sortedService(v) }
    val verdict = remember(list) { verdictOf(list) }
    val fs = remember(v) { fuelStats(v) }
    val good = verdict.over == 0 && verdict.soon == 0 && !fs.onReserve
    var line = verdict.line
    if (fs.onReserve) line = "On reserve, about ${f.num(fs.range)} km left." + if (verdict.over + verdict.soon > 0) " $line" else ""
    val urgent = list.filter { it.st.status != Due.OK }.take(4)
    val missed = s.alerts.missed

    val scroll = rememberScrollState()
    val head = remember { app.waylink.ui.components.StickyHead() }
    val sos: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit = { CircleBtn("sos", "Emergency SOS", act::sos, tint = c.red) }
    androidx.compose.runtime.SideEffect { head.title = LocalDate.now().dayOfWeek.getDisplayName(JTextStyle.FULL, Locale.ENGLISH); head.end = sos }
    Box(Modifier.fillMaxSize()) {
    Column(
        Modifier.fillMaxWidth().rise().verticalScroll(scroll, enabled = scroll.maxValue > app.waylink.ui.components.nearFitPx())
            .windowInsetsPadding(WindowInsets.statusBars)
            .windowInsetsPadding(WindowInsets.navigationBars)
            .padding(start = 20.dp, end = 20.dp, top = 20.dp, bottom = bottomPadding + 40.dp),
    ) {
        // Header (Krishna, 2026-12-13): "Sun, 13 Dec · 27° clear" over "Hi, Krishna"; search, bell and SOS on the right.
        val wd = when (val w = live.weather) { is Weather.State.Ready -> w.data; is Weather.State.Loading -> w.last; else -> null }
        val wx = wd?.let { "${it.temp.roundToInt()}° ${Weather.wmo(it.code, it.day).first.lowercase()}" }
        Row(Modifier.padding(start = 16.dp, end = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Column(Modifier.weight(1f)) {
                val today = LocalDate.now()
                if (s.sample || live.simulated || live.scenario != null) DemoPill()
                else DateRoll("${today.dayOfWeek.getDisplayName(JTextStyle.SHORT, Locale.ENGLISH)}, ${today.dayOfMonth} ${today.month.getDisplayName(JTextStyle.SHORT, Locale.ENGLISH)}", wx)
                Spacer(Modifier.height(2.dp))
                Txt(hiName(s.profile.name), T.title, c.ink, Modifier.semantics { heading() }, maxLines = 1)
            }
            val news = s.alerts.missed.size + s.alerts.wa.size
            // No ride pill on Today (Krishna, 12-21): the Ride tab and the bike card already show a running ride.
            HeadCircle("bell", if (news > 0) "Alerts, $news new" else "Alerts", pip = news > 0) { act.alerts() }
            CircleBtn("sos", "Emergency SOS", act::sos, tint = c.red)
        }
        app.waylink.ui.route.AttentionChip(s, live) { act.open(it) }
        // .preview-bar sits 26 under the header and 14 above the bike card
        live.scenario?.let { Spacer(Modifier.height(26.dp)); app.waylink.ui.components.PreviewBar(it, act::exitPreview) }
        // Riding: the next turn (or the ride being recorded) with End, above the bike card (Krishna, 12-22).
        val riding = live.nav != null || live.rec != null
        if (riding) {
            Spacer(Modifier.height(if (live.scenario != null) 10.dp else 26.dp))
            RidingRow(live, open = { act.open("tab:ride") }, end = { act.open(if (live.nav != null) "nav-end" else "rec-end") })
        }

        Spacer(Modifier.height(if (live.scenario != null || riding) 14.dp else 20.dp))
        // The bike card: name, link and a sentence of lifetime numbers, with the shortcuts in a tray at its foot.
        BikeCard(s, live, f, fs, act)

        // Low fuel nudge: range under 50 km or on reserve, with pumps nearby or straight navigation to the nearest.
        val range = fs.range
        if (s.settings.fuelNudge && range != null && (fs.onReserve || range < 50)) {
            Spacer(Modifier.height(20.dp))
            FuelNudge(range, f, { act.open("nearby:fuel") }, { act.open("fuel-go") })
        }

        // Needs you: what's due, then missed calls, in one card with grey icons and one action each.
        Spacer(Modifier.height(20.dp))
        NeedsYou(
            if (urgent.isEmpty() && missed.isEmpty()) "Coming up" else "Needs you", urgent.size + (if (missed.isEmpty()) 0 else 1),
            (urgent.ifEmpty { list }).take(if (urgent.isNotEmpty()) 3 else 2), missed, f, act,
        )
        // Sample ad under Needs you, seen without scrolling (Developer, Sample ads, At the top).
        if (app.waylink.ui.components.DummyAds.top(s)) app.waylink.ui.components.AdBanner(0, Modifier.padding(top = 12.dp)) { act.open(app.waylink.ui.components.DummyAds.REMOVE) }

        Spacer(Modifier.height(20.dp))
        WeekCard(s, f, fs, act)

        Spacer(Modifier.height(20.dp))
        Readings(s, live, f, fs, act)

        // A second ad at the very bottom, after everything the rider came for.
        if (app.waylink.ui.components.DummyAds.top(s)) app.waylink.ui.components.AdBanner(5, Modifier.padding(top = 34.dp)) { act.open(app.waylink.ui.components.DummyAds.REMOVE) }

        Spacer(Modifier.height(24.dp))
        Txt("No account needed. Your data is private and never sold.", T.note.copy(textAlign = TextAlign.Center), c.ink3, Modifier.fillMaxWidth())
    }
    StickyBar(scroll, head)
    }
}

/** Lets a scrolling row run to the screen edges past the page's [dp] side padding, like the web's margin: 0 -20px. */
private fun Modifier.bleed(dp: Int): Modifier = this.layout { measurable, constraints ->
    val extra = (dp * 2).dp.roundToPx()
    val w = constraints.maxWidth + extra
    val p = measurable.measure(constraints.copy(minWidth = w, maxWidth = w))
    layout(constraints.maxWidth, p.height) { p.place(-(extra / 2), 0) }
}

@Composable
private fun DemoPill() {
    val c = W.c
    val t = rememberInfiniteTransition(label = "demo")
    val a by t.animateFloat(1f, 0.25f, infiniteRepeatable(tween(700), RepeatMode.Reverse), label = "blink")
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(7.dp)) {
        Txt("Demo mode", T.subtitle.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), c.ink3)
        Dot(c.ink, Modifier.alpha(a), 8.dp)
    }
}



/** "106 km late", "16 days left": the number big, the rest small (web upCard). */
private fun dueValue(st: app.waylink.core.ServiceStatus, f: Fmt): Pair<String, String> {
    val over = st.status == Due.OVERDUE
    return when {
        over && st.overdueKm > 0 -> f.short(st.overdueKm) to "km late"
        over -> f.short(st.overdueDays.toDouble()) to (if (st.overdueDays == 1) "day late" else "days late")
        st.byTime || st.remKm == null -> f.short(st.remDays?.toDouble()) to (if (st.remDays == 1) "day" else "days")
        else -> f.short(st.remKm) to "km"
    }
}

/** "Hi, Krishna"; "Hi there" without a name (Krishna, 2026-12-13). */
internal fun hiName(name: String): String {
    val first = name.trim().substringBefore(' ')
    return if (first.isEmpty()) "Hi there" else "Hi, $first"
}

/** A card title inside the card: small grey words on the left, a link or count on the right. */
@Composable
internal fun CardTitle(title: String, band: Boolean = true, right: @Composable () -> Unit = {}) {
    val c = W.c
    if (!band) {
        Row(Modifier.fillMaxWidth().padding(bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Txt(title, T.rowSub.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), c.ink3, Modifier.weight(1f).semantics { heading() }, maxLines = 1)
            right()
        }
        return
    }
    // A header band across the card's top (Krishna, 12-13): a faint fill edge to edge with a line under it. It bleeds out
    // of the card's 16 padding (the card's clip rounds its top corners); 14 below it.
    val line = c.inkA(0.03f)
    Row(
        Modifier
            .layout { m, k ->
                val e = 16.dp.roundToPx()
                val pl = m.measure(k.copy(minWidth = k.maxWidth + e * 2, maxWidth = k.maxWidth + e * 2))
                layout(k.maxWidth, pl.height - e + 14.dp.roundToPx()) { pl.place(-e, -e) }
            }
            .heightIn(min = 46.dp).background(c.inkA(if (c.dark) 0.014f else 0.008f))
            .drawBehind { drawRect(line, androidx.compose.ui.geometry.Offset(0f, size.height - 1.dp.toPx()), androidx.compose.ui.geometry.Size(size.width, 1.dp.toPx())) }
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // The bike name's style on the left (Krishna, 12-13); the right side is always HeadNote.
        Txt(title, T.rowTitle.copy(fontSize = 15.sp, fontWeight = androidx.compose.ui.text.font.FontWeight(520), lineHeight = 20.sp), c.ink, Modifier.weight(1f).semantics { heading() }, maxLines = 1)
        right()
    }
}

/** The one style for a card header's right side (Krishna, 12-13): a link, a note or a help icon, grey and one size. */
@Composable
internal fun HeadNote(text: String?, icon: String? = null, onClick: (() -> Unit)? = null) {
    val c = W.c
    Row(
        (if (onClick != null) Modifier.pressable(label = text ?: "About", onClick = onClick).padding(vertical = 6.dp) else Modifier),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        if (text != null) Txt(text, T.rowSub.copy(fontSize = 14.5.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), c.ink3, maxLines = 1)
        if (icon != null) Ic(icon, size = 18.dp, tint = c.ink3)
    }
}

/** Bold numbers inside a grey sentence ("12,480 km in 86 rides, averaging 41.2 km/L."). */
internal fun sentence(parts: List<Pair<String, Boolean>>, ink: Color, grey: Color) = buildAnnotatedString {
    parts.forEach { (t, b) ->
        withStyle(SpanStyle(color = if (b) ink else grey, fontWeight = if (b) androidx.compose.ui.text.font.FontWeight.SemiBold else androidx.compose.ui.text.font.FontWeight.Normal)) { append(t) }
    }
}

private fun lifetimeParts(v: app.waylink.core.Vehicle, fs: app.waylink.core.FuelStats, f: Fmt, cur: String): List<Pair<String, Boolean>> {
    val rides = v.trips.size
    val parts = mutableListOf("${f.num(v.odo)} km" to true)
    if (rides > 0) parts += listOf(" in " to false, (if (rides == 1) "1 ride" else "$rides rides") to true)
    (fs.lifetime ?: fs.avg)?.let { parts += listOf(", averaging " to false, "${f.num(it, 1)} km/L" to true) }
    parts += "." to false
    // Fuel spend on its own line (Krishna, 12-13).
    if (fs.totalSpent > 0) parts += "\n" to false
    if (fs.totalSpent > 0) parts += listOf("$cur${f.short(fs.totalSpent)}" to true, " on fuel so far." to false)
    return parts
}

/** The bike card (Widgets, Krishna 2026-12-13): name with a switcher, the link, the bike on the right, lifetime numbers, then the tray. */
@Composable
private fun BikeCard(s: AppState, live: Live, f: Fmt, fs: app.waylink.core.FuelStats, act: TodayActions) {
    val c = W.c
    val veh = s.vehicle
    // Easier to scan (Krishna, 12-13): the name with one chevron, three short lines of numbers under it and the bike
    // on the right; then the link state with its button on the right; then the shortcuts tray.
    Column(Modifier.fillMaxWidth().card(20.dp).padding(start = 16.dp, end = 16.dp, top = 16.dp)) {
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f)) {
                Row(Modifier.pressable(label = "Switch vehicle", onClick = act::garage), verticalAlignment = Alignment.CenterVertically) {
                    Txt(vehicleTitle(s), T.rowTitle.copy(fontSize = 18.sp, fontWeight = androidx.compose.ui.text.font.FontWeight(550), lineHeight = 22.sp), c.ink, Modifier.weight(1f, fill = false), maxLines = 1)
                    Spacer(Modifier.width(6.dp))
                    ThickChevron(c.ink2)
                }
                Spacer(Modifier.height(8.dp))
                // Grey labels in one column, black values in the next (Krishna, 12-13: mixed colours were hard to read).
                val lines = lifetimeLines(veh, fs, f, s.country.cur)
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { lines.forEach { Txt(it.first, T.row.copy(fontSize = 15.sp), c.ink3, maxLines = 1) } }
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) { lines.forEach { Txt(it.second, T.row.copy(fontSize = 15.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), c.ink, maxLines = 1) } }
                }
            }
            Spacer(Modifier.width(12.dp))
            // Never mirrored: the photo shows as taken (Krishna).
            BikeArt(Modifier.size(width = 104.dp, height = 90.dp).pressable(label = "Bike page") { act.open("tab:bike") }, 0.dp, veh.colour, veh.photo, bare = true)
        }
        Spacer(Modifier.height(11.dp))
        Hairline()
        if (veh.display) Box(Modifier.padding(vertical = 10.dp)) { BikeLinkLine(s, live, act) }
        else Txt(veh.plate.ifBlank { modelName(s, s.model) }, T.rowSub, c.ink3, Modifier.padding(vertical = 12.dp), maxLines = 1)
        Tray(live, act)
    }
}

/** One thick chevron pointing down, for the vehicle switcher (Krishna, 12-13). */
@Composable
internal fun ThickChevron(tint: Color) {
    androidx.compose.foundation.Canvas(Modifier.size(14.dp)) {
        val w = size.width; val h = size.height
        val p = androidx.compose.ui.graphics.Path().apply { moveTo(w * 0.18f, h * 0.36f); lineTo(w * 0.5f, h * 0.68f); lineTo(w * 0.82f, h * 0.36f) }
        drawPath(p, tint, style = androidx.compose.ui.graphics.drawscope.Stroke(2.4.dp.toPx(), cap = androidx.compose.ui.graphics.StrokeCap.Round, join = androidx.compose.ui.graphics.StrokeJoin.Round))
    }
}

/** Lifetime numbers as three label / value lines: distance and rides, mileage, fuel spend. */
private fun lifetimeLines(v: app.waylink.core.Vehicle, fs: app.waylink.core.FuelStats, f: Fmt, cur: String): List<Pair<String, String>> {
    val rides = v.trips.size
    val out = mutableListOf("Ridden" to "${f.num(v.odo)} km" + (if (rides > 0) " · ${if (rides == 1) "1 ride" else "$rides rides"}" else ""))
    (fs.lifetime ?: fs.avg)?.let { out += "Mileage" to "${f.num(it, 1)} km/L" }
    if (fs.totalSpent > 0) out += "On fuel" to "$cur${f.short(fs.totalSpent)}"
    return out
}

/** The link state under the bike name, and its one action as a small pill. */
@Composable
private fun BikeLinkLine(s: AppState, live: Live, act: TodayActions) {
    val c = W.c
    val st = live.link
    val connected = st == LinkState.CONNECTED
    val known = s.vehicle.bike.id != null
    val busy = st == LinkState.CONNECTING || st == LinkState.SCANNING || st == LinkState.RECONNECTING
    val title = when (st) {
        LinkState.CONNECTED -> if (live.simulated) "Connected · simulated" else "Connected"
        LinkState.CONNECTING -> "Connecting…"
        LinkState.SCANNING -> "Pick your bike"
        LinkState.RECONNECTING -> "Searching…"
        LinkState.IDLE -> if (known) "Not connected" else "No bike linked"
    }
    val pulse = if (busy && !app.waylink.ui.theme.Motion.still) rememberInfiniteTransition(label = "hl")
        .animateFloat(1f, 0.35f, infiniteRepeatable(tween(800), RepeatMode.Reverse), label = "hl").value else 1f
    Row(verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f).pressable(label = "Bike link details", onClick = act::pair), verticalAlignment = Alignment.CenterVertically) {
            Dot(if (connected) c.sage else if (busy) c.amber.copy(alpha = pulse) else c.ink4, size = 8.dp)
            Spacer(Modifier.width(8.dp))
            Txt(title, T.row.copy(fontSize = 15.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), if (connected) c.ink else c.ink2, maxLines = 1)
        }
        Spacer(Modifier.width(10.dp))
        when {
            connected -> Btn("Ride", act::ride, kind = BtnKind.ACCENT, icon = "speed", small = true, compact = true)
            busy -> Btn(if (st == LinkState.CONNECTING) "Cancel" else "Stop", act::cancelLink, kind = BtnKind.LINE, small = true, compact = true)
            known -> Btn("Connect", act::reconnect, kind = if (c.dark) BtnKind.LINE else BtnKind.INK, icon = "bt", small = true, compact = true)
            else -> Btn("Pair", act::pairNew, kind = if (c.dark) BtnKind.LINE else BtnKind.INK, icon = "bt", small = true, compact = true)
        }
    }
}

/** The shortcuts in a tinted tray at the foot of the bike card: white tiles with an icon and a short name. */
@Composable
private fun Tray(live: Live, act: TodayActions) {
    val c = W.c
    // Record and Ride were one job (Krishna, 12-13): Start begins the ride (recording, then the riding screen); while a
    // ride is on, the same tile reads Ride and opens the riding screen. The freed tile finds pumps.
    val rec = live.rec != null
    val items = listOf(
        if (rec) Triple("speed", "Ride", "ride") else Triple("play", "Start", "rec-start"),
        Triple("fuel", "Fuel", "fuel:new"),
        Triple("pin", "Pumps", "nearby:fuel"),
        Triple("parking", "Park", "parking"),
        Triple("grid", "More", "quick"),
    )
    Column(Modifier.bleed(16)) {
        TrayLine()
        Row(
            Modifier.fillMaxWidth().background(c.inkA(0.045f)).padding(start = 12.dp, end = 12.dp, top = 12.dp, bottom = 14.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            items.forEach { (icon, name, go) ->
                val on = rec && go == "ride"
                val shape = RoundedCornerShape(12.dp)
                Column(
                    Modifier.weight(1f)
                        .then(if (c.dark) Modifier else Modifier.shadow(1.dp, shape, ambientColor = Color(0x0D000000), spotColor = Color(0x0D000000)))
                        .clip(shape).background(if (on) c.accent else if (c.dark) c.inkA(0.06f) else c.raised)
                        .pressable(label = name, scale = 0.94f) { act.open(go) }
                        .padding(top = 12.dp, bottom = 10.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Ic(icon, size = 21.dp, tint = if (on) c.onAccent else c.ink)
                    Spacer(Modifier.height(3.dp)) // tighter icon-to-label (Krishna, 12-13)
                    Txt(name, T.rowSub.copy(fontSize = 11.5.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), if (on) c.onAccent else c.ink2, maxLines = 1)
                }
            }
        }
    }
}

/** Needs you: what's due and missed calls in one card, grey icons, one action on the right of each. */
@Composable
private fun NeedsYou(title: String, count: Int, rows: List<ServiceRow>, missed: List<app.waylink.core.NamedEvent>, f: Fmt, act: TodayActions) {
    val c = W.c
    Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
        CardTitle(title) {
            if (count > 0) Box(Modifier.heightIn(min = 20.dp).clip(CircleShape).background(c.red).padding(horizontal = 7.dp), contentAlignment = Alignment.Center) {
                Txt("$count", T.rowSub.copy(fontSize = 11.5.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.Bold), Color.White)
            } else HeadNote("See all", onClick = act::logbook)
        }
        rows.forEachIndexed { i, r ->
            if (i > 0) Hairline()
            val (value, unit) = dueValue(r.st, f)
            val over = r.st.status == Due.OVERDUE
            val soon = r.st.status == Due.SOON
            val sub = if (over) "$value $unit" else if (soon) "Due in $value $unit" else "In $value $unit"
            TodoRow(r.item.icon.ifEmpty { "wrench" }, r.item.name, sub, if (over) c.red else if (soon) c.amber else c.ink3, "${r.item.name}, $sub", { act.service(r.item.id) }) {
                Box(
                    Modifier.height(34.dp).clip(RoundedCornerShape(10.dp))
                        .background(if (over) (if (c.dark) c.inkA(0.14f) else c.ink) else c.inkA(0.06f)).padding(horizontal = 13.dp),
                    contentAlignment = Alignment.Center,
                ) { Txt(if (over) "Done" else "Plan", T.rowSub.copy(fontSize = 13.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), if (over && !c.dark) c.bg else c.ink, maxLines = 1) }
            }
        }
        if (missed.isNotEmpty()) {
            if (rows.isNotEmpty()) Hairline()
            val n = missed.size
            val who = missed.last().name
            TodoRow("missed", who, if (n == 1) "Missed call" else "${if (n > 99) "99+" else n} missed calls", c.red, "$n missed calls, last from $who", act::alerts) {
                Box(Modifier.size(38.dp).clip(CircleShape).background(c.inkA(0.06f)), contentAlignment = Alignment.Center) { Ic("phone", size = 16.dp, tint = c.ink) }
            }
        }
        if (rows.isEmpty() && missed.isEmpty()) Txt("Nothing needs you right now.", T.row, c.ink3, Modifier.padding(vertical = 6.dp))
    }
}

@Composable
private fun TodoRow(icon: String, title: String, sub: String, subColor: Color, label: String, onClick: () -> Unit, value: @Composable () -> Unit) {
    val c = W.c
    Row(
        Modifier.fillMaxWidth().heightIn(min = 60.dp).pressable(label = label, scale = 0.99f, onClick = onClick).padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconTile(icon, size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON, bg = c.inkA(0.06f), tint = c.ink2)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Txt(title, T.rowTitle, c.ink, maxLines = 1)
            Txt(sub, T.rowSub.copy(fontWeight = if (subColor == c.ink3) null else androidx.compose.ui.text.font.FontWeight.Medium), subColor, maxLines = 1)
        }
        Spacer(Modifier.width(10.dp))
        value()
    }
}

/** "3 h 40 m", "25 m". */
private fun dur(sec: Double): String {
    val m = (sec / 60).roundToInt()
    return if (m >= 60) "${m / 60} h ${m % 60} m" else "$m m"
}

/** This week: the distance big, a bar per day, then ride time, average speed and fuel cost. */
@Composable
private fun WeekCard(s: AppState, f: Fmt, fs: app.waylink.core.FuelStats, act: TodayActions) {
    val c = W.c
    val cur = s.country.cur
    val start = weekStart()
    val trips = s.vehicle.trips
    val wk = remember(trips) { periodStats(trips, start) }
    val day = 86_400_000L
    val days = (0 until 7).map { i -> trips.filter { it.start >= start + i * day && it.start < start + (i + 1) * day }.sumOf { it.km } }
    val today = ((System.currentTimeMillis() - start) / day).toInt().coerceIn(0, 6)
    val top = days.maxOrNull() ?: 0.0
    val best = if (top > 0) days.indexOf(top) else -1
    val names = listOf("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
    val mx = max(top, 1.0)
    Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
        CardTitle("This week") { HeadNote("Rides", onClick = act::rides) }
        BigValue(f.num(wk.km), "km", 30f)
        Txt(
            (if (wk.rides == 0) "No rides yet" else if (wk.rides == 1) "1 ride" else "${wk.rides} rides") + (if (best >= 0) " · best day ${names[best]}" else ""),
            T.rowSub, c.ink3, Modifier.padding(top = 2.dp), maxLines = 1,
        )
        Row(Modifier.fillMaxWidth().height(86.dp).padding(top = 10.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (i in 0 until 7) {
                Column(Modifier.weight(1f).fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Bottom) {
                    Box(
                        Modifier.width(22.dp).height(max(4.0, days[i] / mx * 60).dp).clip(RoundedCornerShape(6.dp))
                            .background(if (i == best && days[i] > 0) c.ink else c.inkA(0.10f)),
                    )
                    Spacer(Modifier.height(6.dp))
                    Txt(listOf("M", "T", "W", "T", "F", "S", "S")[i], T.rowSub.copy(fontSize = 10.5.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), if (i == today) c.ink else c.ink4)
                }
            }
        }
        Spacer(Modifier.height(12.dp))
        Hairline()
        Row(Modifier.fillMaxWidth().padding(top = 12.dp)) {
            WeekStat("Ride time", dur(wk.sec), null, Modifier.weight(1f))
            WeekStat("Avg speed", if (wk.sec > 0) f.num(wk.km / (wk.sec / 3600)) else "—", "km/h", Modifier.weight(1f))
            WeekStat("Fuel cost", fs.costPerKm?.let { "$cur${f.num(it, 1)}" } ?: "—", "/km", Modifier.weight(1f))
        }
    }
}

@Composable
private fun WeekStat(label: String, value: String, unit: String?, modifier: Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Txt(label, T.rowSub, W.c.ink3, maxLines = 1)
        BigValue(value, unit, 17f)
    }
}

@Composable
private fun FuelNudge(range: Double, f: Fmt, browse: () -> Unit, go: () -> Unit) {
    val c = W.c
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(c.tintAmber).padding(horizontal = 18.dp, vertical = 16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Ic("fuel", size = 18.dp, tint = c.ink)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Txt("Fuel up soon", T.row.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), c.ink)
                Txt("About ${f.num(range, 0)} km left in the tank", T.rowSub, c.ink2)
            }
        }
        Spacer(Modifier.height(12.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Btn("Pumps nearby", browse, Modifier.weight(1f), kind = BtnKind.LINE, small = true)
            Btn("Take me to one", go, Modifier.weight(1f), small = true)
        }
    }
}

@Composable
private fun WeatherRow(w: Weather.State, onClick: () -> Unit) {
    val c = W.c
    val d = when (w) { is Weather.State.Ready -> w.data; is Weather.State.Loading -> w.last; else -> null }
    var ic = "wxPart"
    var temp = ""
    val sub: String
    if (d != null) {
        val rain = d.hours.maxOfOrNull { it.rain } ?: 0
        val temps = d.hours.mapNotNull { it.temp }
        ic = Weather.wmo(d.code, d.day).second
        temp = "${d.temp.roundToInt()}°"
        sub = "${d.place} · " + when {
            rain >= 20 -> "$rain% rain"
            temps.isNotEmpty() -> "${temps.min().roundToInt()}–${temps.max().roundToInt()}° today"
            else -> "feels ${d.feels.roundToInt()}°"
        }
    } else sub = when (w) {
        Weather.State.Need -> "Add weather for your rides"
        is Weather.State.Error -> "Weather offline"
        else -> "Checking the weather…"
    }
    Row(
        Modifier.fillMaxWidth().pressable(label = "Weather details", onClick = onClick).padding(start = 16.dp, end = 16.dp, top = 11.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Ic(ic, size = 15.dp, tint = c.ink2)
        if (temp.isNotEmpty()) Txt(temp, T.row.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), c.ink)
        Txt(sub, T.row, c.ink3, Modifier.weight(1f), maxLines = 1)
        Ic("chev", size = 17.dp, tint = c.ink4)
    }
}

@Composable
private fun Readings(s: AppState, live: Live, f: Fmt, fs: app.waylink.core.FuelStats, act: TodayActions) {
    val c = W.c
    val v = s.vehicle
    val ctx = LocalContext.current
    val battery by androidx.compose.runtime.produceState(batteryPercent(ctx)) { while (true) { kotlinx.coroutines.delay(60_000); value = batteryPercent(ctx) } }
    Column(Modifier.fillMaxWidth().card(20.dp).padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 2.dp)) {
        // The title sits inside the card like the other widgets (2026-12-13).
        CardTitle("Readings") {
            HeadNote(s.model.series, icon = "info", onClick = act::readingsHelp)
        }
        // The label sits over the number, like every other reading in the card.
        Column(Modifier.fillMaxWidth().padding(bottom = 16.dp)) {
            Txt("Odometer", T.eyebrow, c.ink3)
            Spacer(Modifier.height(8.dp))
            BigValue(f.big(kotlin.math.floor(v.odo)), "km", 38f)
        }
        Hairline()
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
            Cell("Trip A", Modifier.weight(1f), { act.trip("A") }, first = true) { BigValue(f.tripv(v.tripA.km), "km", 27f) }
            VLine()
            Cell("Trip B", Modifier.weight(1f), { act.trip("B") }) { BigValue(f.tripv(v.tripB.km), "km", 27f) }
            VLine()
            Cell("Speed", Modifier.weight(1f)) { BigValue(f.num(live.speed.toDouble()), "km/h", 27f) }
        }
        Hairline()
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
            Cell("Fuel", Modifier.weight(1f), act::fuel, first = true) { FuelBars(fs.bars, fs.onReserve, Modifier.padding(top = 2.dp)) }
            VLine()
            Cell("Range", Modifier.weight(1f), act::fuel) { BigValue(if (fs.range != null) "≈" + f.num(fs.range) else "—", "km", 27f) }
            VLine()
            if (live.engine != null) Cell("Engine", Modifier.weight(1f)) { BigValue(live.engine.toString(), "°C", 27f) }
            else Cell("Phone", Modifier.weight(1f)) { BigValue(battery?.toString() ?: "—", "%", 27f) }
        }
    }
}

@Composable
private fun VLine() = Box(Modifier.width(1.dp).fillMaxHeight().padding(vertical = 14.dp).background(W.c.line))

@Composable
private fun Cell(label: String, modifier: Modifier, onClick: (() -> Unit)? = null, first: Boolean = false, value: @Composable () -> Unit) {
    Column(
        modifier.then(if (onClick != null) Modifier.pressable(label = label, onClick = onClick) else Modifier)
            .padding(start = if (first) 0.dp else 14.dp, top = 15.dp, bottom = 14.dp),
    ) {
        Txt(label, T.eyebrow, W.c.ink3)
        Spacer(Modifier.height(8.dp))
        value()
    }
}

private fun batteryPercent(ctx: Context): Int? =
    (ctx.getSystemService(Context.BATTERY_SERVICE) as? BatteryManager)?.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)?.takeIf { it in 0..100 }

/** "Evening, Krishna": the part of the day and the rider's first name; just "Good evening" without a name. */
internal fun greeting(name: String, hour: Int = java.time.LocalTime.now().hour): String {
    val part = when (hour) { in 5..11 -> "Morning"; in 12..16 -> "Afternoon"; in 17..21 -> "Evening"; else -> "Night" }
    val first = name.trim().substringBefore(' ')
    return if (first.isEmpty()) (if (part == "Night") "Good night" else "Good ${part.lowercase()}") else "$part, $first"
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

/** The date and the weather take turns on Today's top line, rolling up every 5 s (Krishna, 12-21). */
@Composable
private fun DateRoll(date: String, weather: String?) {
    val c = W.c
    var showWeather by remember { mutableStateOf(false) }
    LaunchedEffect(weather == null) {
        if (weather == null) { showWeather = false; return@LaunchedEffect }
        while (true) { kotlinx.coroutines.delay(5000); showWeather = !showWeather }
    }
    val text = if (showWeather) weather ?: date else date
    androidx.compose.animation.AnimatedContent(
        text,
        Modifier.clipToBounds().semantics { contentDescription = listOfNotNull(date, weather).joinToString(", ") },
        transitionSpec = {
            if (app.waylink.ui.theme.Motion.still) androidx.compose.animation.fadeIn() togetherWith androidx.compose.animation.fadeOut()
            else (androidx.compose.animation.slideInVertically { it } + androidx.compose.animation.fadeIn()) togetherWith
                (androidx.compose.animation.slideOutVertically { -it } + androidx.compose.animation.fadeOut())
        },
        label = "dateRoll",
    ) { Txt(it, T.subtitle, c.ink3, maxLines = 1) }
}

/** While riding (Krishna, 12-22): the next turn (or the ride being recorded) and an End pill; tap opens En route. */
@Composable
private fun RidingRow(live: Live, open: () -> Unit, end: () -> Unit) {
    val c = W.c
    var now by remember { mutableStateOf(System.currentTimeMillis()) }
    LaunchedEffect(Unit) { while (true) { kotlinx.coroutines.delay(1000); now = System.currentTimeMillis() } }
    val f = remember { Fmt() }
    val nav = live.nav; val rec = live.rec
    val shape = RoundedCornerShape(18.dp)
    Row(
        Modifier.fillMaxWidth().clip(shape).background(c.card).border(1.dp, c.line, shape)
            .pressable(label = if (nav != null) "Open the route" else "Open the ride", onClick = open)
            .padding(start = 10.dp, end = 12.dp, top = 10.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(Modifier.size(42.dp).clip(RoundedCornerShape(12.dp)).background(c.inkA(if (c.dark) 0.10f else 0.06f)), contentAlignment = Alignment.Center) {
            if (nav != null) app.waylink.ui.route.TurnArrow(app.waylink.core.Maneuvers.of(nav.maneuver).glyph, Modifier.size(20.dp, 24.dp), exit = nav.exit, sw = 11f)
            else Ic("bike", size = 21.dp, tint = c.ink)
        }
        val (title, sub) = if (nav != null) {
            val (d, u) = app.waylink.core.distText(nav.stepMeters, f)
            val p = app.waylink.core.ShortTurn.parts(nav.say, nav.maneuver, nav.exit)
            "$d $u · ${p.lead}" to p.name.ifEmpty { if (live.navPaused) "Paused" else "En route" }
        } else if (rec != null) "Recording your ride" to "${f.num(rec.km, 1)} km · ${app.waylink.core.clock((now - rec.start) / 1000.0)}"
        else "" to ""
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Txt(title, T.rowTitle, c.ink, maxLines = 1)
            Txt(sub, T.rowSub.copy(fontFeatureSettings = "tnum"), c.ink3, maxLines = 1)
        }
        Row(
            Modifier.height(36.dp).clip(CircleShape).background(c.card).border(1.dp, c.line, CircleShape)
                .pressable(label = if (nav != null) "End route" else "End ride", onClick = end).padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            Ic("stop", size = 15.dp, tint = c.red)
            Txt("End", T.body.copy(fontSize = 14.5.sp, fontWeight = androidx.compose.ui.text.font.FontWeight(650)), c.red)
        }
    }
}
