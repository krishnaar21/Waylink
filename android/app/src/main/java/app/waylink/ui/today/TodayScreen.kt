package app.waylink.ui.today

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
        // Header (Krishna, 2026-12-12): a small date line over a greeting, the alerts bell and SOS on the right.
        // Search opens with a double tap on the Today tab.
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                val today = LocalDate.now()
                if (s.sample || live.simulated || live.scenario != null) DemoPill()
                else Txt("${today.dayOfWeek.getDisplayName(JTextStyle.FULL, Locale.ENGLISH)}, ${today.dayOfMonth} ${today.month.getDisplayName(JTextStyle.SHORT, Locale.ENGLISH)}", T.subtitle, c.ink3)
                Spacer(Modifier.height(2.dp))
                Txt(greeting(s.profile.name), T.title, c.ink, Modifier.semantics { heading() }, maxLines = 1)
            }
            val news = s.alerts.missed.size + s.alerts.wa.size
            HeadCircle("bell", if (news > 0) "Alerts, $news new" else "Alerts", pip = news > 0) { act.alerts() }
            Spacer(Modifier.width(8.dp))
            CircleBtn("sos", "Emergency SOS", act::sos, tint = c.red)
        }
        app.waylink.ui.route.AttentionChip(s, live) { act.open(it) }
        // .preview-bar sits 26 under the header and 14 above the bike card
        live.scenario?.let { Spacer(Modifier.height(26.dp)); app.waylink.ui.components.PreviewBar(it, act::exitPreview) }

        Spacer(Modifier.height(if (live.scenario != null) 14.dp else 20.dp))
        // One hero holds the bike, the verdict and the link: the three things that used to be three boxes.
        HeroCard(s, live, f, verdict, line, fs.onReserve, act)

        // Low fuel nudge: range under 50 km or on reserve, with pumps nearby or straight navigation to the nearest.
        val range = fs.range
        if (s.settings.fuelNudge && range != null && (fs.onReserve || range < 50)) {
            Spacer(Modifier.height(12.dp))
            FuelNudge(range, f, { act.open("nearby:fuel") }, { act.open("fuel-go") })
        }

        // The four most used actions in one quiet row; All opens the Quick actions sheet with the rest.
        Spacer(Modifier.height(14.dp))
        Shortcuts(live, act, all = !(s.settings.floatTabBar && !s.settings.classicTabBar))

        // To do: what's due, then missed calls, in one list (.section after the shortcuts: 22).
        Spacer(Modifier.height(22.dp))
        SectionHead(if (urgent.isNotEmpty()) "To do" else "Coming up") { LinkText("See all", act::logbook) }
        TodoList((urgent.ifEmpty { list }).take(if (urgent.isNotEmpty()) 3 else 2), missed, f, act)
        // Sample ad under To do, seen without scrolling (Developer, Sample ads, At the top).
        if (app.waylink.ui.components.DummyAds.top(s)) app.waylink.ui.components.AdBanner(0, Modifier.padding(top = 12.dp)) { act.open(app.waylink.ui.components.DummyAds.REMOVE) }

        // This week: distance, mileage, fuel cost and weather at a glance.
        Spacer(Modifier.height(26.dp))
        SectionHead("This week") { LinkText("Rides", act::rides) }
        WeekStats(s, live, f, fs, act)

        // Readings
        Spacer(Modifier.height(30.dp))
        SectionHead("Readings", help = act::readingsHelp) {
            Txt(s.model.series, T.eyebrow, c.ink3)
        }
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


@Composable
private fun Hairline() = Box(Modifier.fillMaxWidth().height(1.dp).background(W.c.line))

/**
 * The hero: bike (tap to switch), the verdict with its segment bar, and the bike link with its one button.
 * Tinted by how the bike is doing, like the old verdict card.
 */
@Composable
private fun HeroCard(s: AppState, live: Live, f: Fmt, v: app.waylink.core.Verdict, line: String, reserve: Boolean, act: TodayActions) {
    val c = W.c
    val veh = s.vehicle
    val colors = when {
        v.tone == Due.OVERDUE -> c.heroBad
        v.tone == Due.SOON || reserve -> c.heroSoon
        else -> c.heroOk
    }
    Column(Modifier.fillMaxWidth().card(24.dp, Color.Transparent).background(c.hero(listOf(androidx.compose.ui.graphics.lerp(c.card, colors.first(), 0.4f), c.card))).padding(start = 20.dp, end = 20.dp, top = 16.dp, bottom = 14.dp)) {
        Row(Modifier.fillMaxWidth().pressable(label = "Switch vehicle", onClick = act::garage), verticalAlignment = Alignment.CenterVertically) {
            BikeArt(Modifier.size(44.dp), 11.dp, veh.colour, veh.photo)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Txt(vehicleTitle(s), T.rowTitle.copy(fontSize = 16.sp), c.ink, maxLines = 1)
                Txt("${if (veh.nickname.isNotBlank()) modelName(s, s.model) else s.model.series} · ${f.short(veh.odo)} km", T.rowSub, c.ink2, maxLines = 1)
            }
            Box(Modifier.size(30.dp).clip(CircleShape).background(c.inkA(0.06f)), contentAlignment = Alignment.Center) {
                Ic("updown", size = 16.dp, tint = c.ink2)
            }
        }
        // Lean (Krishna, 2026-12-12): the verdict word, and only what needs doing as small chips. No extra lines.
        Column(Modifier.fillMaxWidth().pressable(label = "${v.word}. $line", onClick = act::logbook)) {
            val chips = buildList {
                if (v.over > 0) add(c.red to (if (v.over == 1) "1 overdue" else "${v.over} overdue"))
                if (v.soon > 0) add(c.amber to "${v.soon} due soon")
                if (reserve) add(c.amber to "Fuel on reserve")
            }
            // All good: no verdict and no chips, just the bike (Krishna, 2026-12-12). Only a problem earns a line.
            if (chips.isNotEmpty()) {
                Spacer(Modifier.height(16.dp))
                Txt(v.word, T.verdict.copy(fontSize = 24.sp, lineHeight = 28.sp), c.ink, Modifier.semantics { heading() })
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    chips.forEach { (tone, text) ->
                        Row(
                            Modifier.clip(CircleShape).background(tone.copy(alpha = 0.12f)).padding(start = 9.dp, end = 11.dp, top = 5.dp, bottom = 5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Box(Modifier.size(6.dp).clip(CircleShape).background(tone))
                            Spacer(Modifier.width(6.dp))
                            Txt(text, T.rowSub.copy(fontSize = 12.5.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), c.ink, maxLines = 1)
                        }
                    }
                }
            }
        }
        // No Bluetooth display on this bike: nothing to link, so the link line goes.
        if (veh.display) {
            Spacer(Modifier.height(14.dp))
            Hairline()
            HeroLink(s, live, act)
        }
    }
}

/** The bike link inside the hero (connCard in the web app): a dot, the state, and Ride, Pair, Connect or Cancel. */
@Composable
private fun HeroLink(s: AppState, live: Live, act: TodayActions) {
    val c = W.c
    val st = live.link
    val connected = st == LinkState.CONNECTED
    val known = s.vehicle.bike.id != null
    val title = when (st) {
        LinkState.CONNECTED -> if (live.simulated) "Connected · simulated" else "Connected · ${live.linkName ?: s.vehicle.bike.name ?: "Bike cluster"}"
        LinkState.CONNECTING -> "Connecting…"
        LinkState.SCANNING -> "Pick your bike in the list"
        LinkState.RECONNECTING -> "Searching. Switch on the ignition."
        LinkState.IDLE -> if (known) "Not connected" else "No bike linked"
    }
    val busy = st == LinkState.CONNECTING || st == LinkState.SCANNING || st == LinkState.RECONNECTING
    val pulse = if (busy && !app.waylink.ui.theme.Motion.still) rememberInfiniteTransition(label = "hl")
        .animateFloat(1f, 0.35f, infiniteRepeatable(tween(800), RepeatMode.Reverse), label = "hl").value else 1f
    Row(Modifier.fillMaxWidth().padding(top = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f).pressable(label = "Bike link details", onClick = act::pair), verticalAlignment = Alignment.CenterVertically) {
            Dot(if (connected) c.sage else if (busy) c.amber.copy(alpha = pulse) else c.ink4, size = 7.dp)
            Spacer(Modifier.width(10.dp))
            Txt(title, T.row.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), c.ink2, maxLines = 1)
        }
        Spacer(Modifier.width(10.dp))
        when {
            connected -> Btn("Ride", act::ride, kind = BtnKind.ACCENT, icon = "speed", small = true, compact = true)
            busy -> Btn(if (st == LinkState.CONNECTING) "Cancel" else "Stop", act::cancelLink, kind = BtnKind.LINE, small = true, compact = true)
            known -> Btn("Connect", act::reconnect, kind = if (W.c.dark) BtnKind.LINE else BtnKind.INK, icon = "bt", small = true, compact = true)
            else -> Btn("Pair", act::pairNew, kind = if (W.c.dark) BtnKind.LINE else BtnKind.INK, icon = "bt", small = true, compact = true)
        }
    }
}

/**
 * One soft toolbar under the hero (Krishna's pick, 2026-12-12): four icons split by hairlines, then All in a
 * filled square that opens Quick actions. Each icon is named for screen readers.
 */
@Composable
private fun Shortcuts(live: Live, act: TodayActions, all: Boolean) {
    val c = W.c
    val rec = live.rec
    val items = listOf(
        Triple("fuel", "Log fuel", "fuel:new"),
        if (rec != null) Triple("stop", "End ride", "rec-end") else Triple("play", "Record a ride", "rec-start"),
        Triple("parking", "Parking", "parking"),
        Triple("speed", "Ride mode", "ride"),
    )
    Row(
        Modifier.fillMaxWidth().height(56.dp).card(18.dp).padding(horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        items.forEachIndexed { i, (icon, name, go) ->
            if (i > 0) Box(Modifier.width(1.dp).height(22.dp).background(c.line))
            val live = go == "rec-end"
            Box(
                Modifier.weight(1f).height(44.dp).clip(RoundedCornerShape(11.dp))
                    .then(if (live) Modifier.background(c.accent) else Modifier)
                    .pressable(label = name, scale = 0.92f) { act.open(go) },
                contentAlignment = Alignment.Center,
            ) { Ic(icon, size = 21.dp, tint = if (live) c.onAccent else c.ink) }
        }
        // The floating bar's + opens Quick actions, so All only shows with the Pill and Classic bars.
        if (all) Spacer(Modifier.width(6.dp))
        // Dark themes: a raised square, not a white one.
        if (all) Box(
            Modifier.size(44.dp).clip(RoundedCornerShape(11.dp)).background(if (c.dark) c.inkA(0.16f) else c.ink)
                .pressable(label = "All quick actions", scale = 0.92f) { act.open("quick") },
            contentAlignment = Alignment.Center,
        ) { Ic("grid", size = 19.dp, tint = if (c.dark) c.ink else c.bg) }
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

/** What's due and missed calls in one card of rows. */
@Composable
private fun TodoList(rows: List<ServiceRow>, missed: List<app.waylink.core.NamedEvent>, f: Fmt, act: TodayActions) {
    val c = W.c
    Column(Modifier.fillMaxWidth().card(20.dp)) {
        rows.forEachIndexed { i, r ->
            if (i > 0) Box(Modifier.padding(start = 70.dp).fillMaxWidth().height(1.dp).background(c.line))
            val (value, unit) = dueValue(r.st, f)
            val (tag, tone) = when (r.st.status) {
                Due.OVERDUE -> "Overdue" to c.red
                Due.SOON -> "Due soon" to c.amber
                Due.OK -> "On track" to c.ink3
            }
            TodoRow(r.item.icon.ifEmpty { "wrench" }, r.item.name, tag, tone, red = false, label = "${r.item.name}, $tag, $value $unit", onClick = { act.service(r.item.id) }) {
                BigValue(value, unit, 20f)
            }
        }
        if (missed.isNotEmpty()) {
            if (rows.isNotEmpty()) Box(Modifier.padding(start = 70.dp).fillMaxWidth().height(1.dp).background(c.line))
            val n = missed.size
            val who = missed.last().name
            TodoRow("missed", if (n == 1) "1 missed call" else "${if (n > 99) "99+" else n} missed calls", who, c.ink3, red = true, label = "$n missed calls, last from $who", onClick = act::alerts) {}
        }
    }
}

@Composable
private fun TodoRow(icon: String, title: String, sub: String, subColor: Color, red: Boolean, label: String, onClick: () -> Unit, value: @Composable () -> Unit) {
    val c = W.c
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp).pressable(label = label, scale = 0.99f, onClick = onClick).padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconTile(icon, size = 42.dp, radius = 12.dp, iconSize = 20.dp, bg = if (red) c.tintRed else c.inkA(0.07f), tint = if (red) c.red else c.ink)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Txt(title, T.rowTitle, c.ink, maxLines = 1)
            Txt(sub, T.rowSub.copy(fontWeight = if (subColor == c.ink3) null else androidx.compose.ui.text.font.FontWeight.Medium), subColor, maxLines = 1)
        }
        Spacer(Modifier.width(10.dp))
        value()
        Spacer(Modifier.width(6.dp))
        Ic("chev", size = 16.dp, tint = c.ink4)
    }
}

/** "3 h 40 m", "25 m". */
private fun dur(sec: Double): String {
    val m = (sec / 60).roundToInt()
    return if (m >= 60) "${m / 60} h ${m % 60} m" else "$m m"
}

/** This week at a glance: km ridden, mileage, fuel cost and weather, a 2 × 2 grid in one card. */
@Composable
private fun WeekStats(s: AppState, live: Live, f: Fmt, fs: app.waylink.core.FuelStats, act: TodayActions) {
    val c = W.c
    val v = s.vehicle
    val cur = s.country.cur
    val wk = remember(v.trips) { periodStats(v.trips, weekStart()) }
    val w = live.weather
    val d = when (w) { is Weather.State.Ready -> w.data; is Weather.State.Loading -> w.last; else -> null }
    Column(Modifier.fillMaxWidth().card(24.dp)) {
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
            Stat("trips", "Ridden", Modifier.weight(1f), act::rides,
                if (wk.rides > 0) "${if (wk.rides == 1) "1 ride" else "${wk.rides} rides"} · ${dur(wk.sec)}" else "No rides yet") {
                BigValue(f.num(wk.km), "km", 24f)
            }
            Box(Modifier.width(1.dp).fillMaxHeight().background(c.line))
            Stat("fuel", "Mileage", Modifier.weight(1f), act::fuel, if (fs.avg != null) "Last 3 tanks" else "Log 2 full tanks") {
                BigValue(fs.avg?.let { f.num(it, 1) } ?: "—", "km/L", 24f)
            }
        }
        Hairline()
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
            Stat("rupee", "Fuel cost", Modifier.weight(1f), act::fuel,
                if (fs.last30.cost > 0) "$cur${f.num(fs.last30.cost)} in 30 days" else "No fill-ups yet") {
                BigValue(fs.costPerKm?.let { "$cur${f.num(it, 1)}" } ?: "—", "/km", 24f)
            }
            Box(Modifier.width(1.dp).fillMaxHeight().background(c.line))
            val (wLabel, wIcon) = if (d != null) Weather.wmo(d.code, d.day) else ("" to "wxPart")
            val wSub = if (d != null) {
                val rain = d.hours.maxOfOrNull { it.rain } ?: 0
                "${d.place} · " + if (rain >= 20) "$rain% rain" else "no rain"
            } else when (w) {
                Weather.State.Need -> "Add your city"
                is Weather.State.Error -> "Offline"
                else -> "Checking…"
            }
            Stat(wIcon, "Weather", Modifier.weight(1f), act::weather, wSub) {
                BigValue(if (d != null) "${d.temp.roundToInt()}°" else "—", wLabel.ifEmpty { null }, 24f)
            }
        }
    }
}

@Composable
private fun Stat(icon: String, label: String, modifier: Modifier, onClick: () -> Unit, sub: String, value: @Composable () -> Unit) {
    val c = W.c
    Column(modifier.pressable(label = "$label, $sub", scale = 0.98f, onClick = onClick).padding(16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Ic(icon, size = 15.dp, tint = c.ink3)
            Spacer(Modifier.width(6.dp))
            Txt(label, T.rowSub.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), c.ink3, maxLines = 1)
        }
        Spacer(Modifier.height(10.dp))
        value()
        Spacer(Modifier.height(4.dp))
        Txt(sub, T.rowSub, c.ink3, maxLines = 1)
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
    val battery = remember { batteryPercent(ctx) }
    Column(Modifier.fillMaxWidth().card(20.dp).padding(start = 20.dp, end = 20.dp, top = 4.dp, bottom = 6.dp)) {
        // The label sits over the number, like every other reading in the card.
        Column(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = 16.dp)) {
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
