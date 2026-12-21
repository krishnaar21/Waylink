package app.waylink.ui.shell

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import app.waylink.ui.components.Ic
import app.waylink.ui.components.Txt
import app.waylink.ui.components.pressable
import app.waylink.ui.theme.T
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.aspectRatio
import app.waylink.ui.components.CORNER
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.ui.components.card
import app.waylink.core.AppState
import app.waylink.core.Settings
import app.waylink.data.Live
import app.waylink.ui.components.CircleBtn
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.ListRow
import app.waylink.ui.components.LocalBigRowIcons
import app.waylink.ui.components.Page
import app.waylink.ui.components.PageHead
import app.waylink.ui.components.Switch
import app.waylink.ui.theme.Accent
import app.waylink.ui.theme.THEMES
import app.waylink.ui.theme.W

/** How many riding helpers are on: ride mode (any of its three), speed alert, crash detection, low fuel nudge. */
fun ridingOn(st: Settings) = listOf(st.autoRide || st.autoRecord || st.wakeLock, st.speedAlert > 0, st.crashDetect, st.fuelNudge).count { it }

/** "Paper · Blue", or "Auto · Blue" when the theme follows the phone. */
fun lookSummary(st: Settings): String {
    val theme = THEMES.firstOrNull { it[0] == st.theme }?.get(1) ?: "Auto"
    return "$theme · ${Accent.entries.firstOrNull { it.key == st.accent }?.label ?: "Rust"}"
}

/** The Settings sub-pages ("set:riding", "set:phone"…), each opened from a row on the Settings tab. */
@Composable
fun SettingsPage(key: String, s: AppState, live: Live, act: SettingsActions, bottom: Dp, back: () -> Unit, onFocused: () -> Unit = {}, computers: Int = 0) {
    val st = s.settings
    Page(bottom) { CompositionLocalProvider(LocalBigRowIcons provides true) {
        when (key) {
            "set:riding" -> {
                PageHead("Riding", "What happens on a ride", onBack = back, action = { CircleBtn("info", "About Riding", { act.help("riding") }) })
                // The ride mode hint lands here (goto-riding), then a 1.6 s accent ring (secFlash).
                val c = W.c
                val flash = remember { Animatable(0f) }
                LaunchedEffect(live.focus) {
                    if (live.focus != "riding") return@LaunchedEffect
                    kotlinx.coroutines.delay(450)
                    flash.snapTo(1f)
                    kotlinx.coroutines.delay(960)
                    flash.animateTo(0f, tween(640))
                    onFocused() // last: clearing the key earlier would cancel this effect
                }
                Column(Modifier.drawBehind {
                    if (flash.value > 0f) {
                        val r = 3.dp.toPx() / 2
                        drawRoundRect(c.accent.copy(alpha = 0.45f * flash.value), Offset(-r, -r), Size(size.width + 2 * r, size.height + 2 * r),
                            CornerRadius(16.dp.toPx() + r), style = Stroke(3.dp.toPx()))
                    }
                }) {
                    ListCard(title = "By itself") {
                        // The three ride-mode switches live together in one sheet.
                        val autoOn = listOf(st.autoRide, st.autoRecord, st.wakeLock).count { it }
                        ListRow("Ride mode", "What happens by itself", icon = "speed", end = if (autoOn == 0) "Off" else "$autoOn on", onClick = { act.sheet("ride-auto") })
                        Hairline(66.dp)
                        ListRow("Speed alert", if (st.speedAlert > 0) "Buzz when you pass ${st.speedAlert} km/h" else "Buzz when you pass a speed", icon = "alert", end = if (st.speedAlert > 0) "${st.speedAlert} km/h" else "Off", onClick = { act.sheet("speed") })
                        Hairline(66.dp)
                        ListRow("Crash detection", "A hard fall starts SOS", icon = "siren", end = if (st.crashDetect) "On" else "Off", onClick = { act.sheet("crash") })
                        Hairline(66.dp)
                        ListRow("Low fuel nudge", "Pumps nearby when range is low", icon = "fuel", trailing = { Switch(st.fuelNudge, "Low fuel nudge", { act.toggle("fuelNudge") }) })
                    }
                }
                // The Bluetooth display switch lives here (Krishna, 12-13: it looked forced into the bike sheet). It starts from
                // what the model has; a bike built before its model got Bluetooth turns it off. The rest needs the display.
                Spacer(Modifier.height(20.dp))
                val cx = app.waylink.core.Catalog.model(s.vehicle.model).connect
                ListCard(title = "On the bike") {
                    ListRow("Bluetooth display", if (cx != null) "${cx.since} models onward" else "Not confirmed for this bike", icon = "bt", chevron = false,
                        trailing = { Switch(s.vehicle.display, "Bluetooth display", { act.setDisplay(!s.vehicle.display) }) })
                    if (s.vehicle.display) {
                        Hairline(66.dp)
                        ListRow("What the bike shows", "Sample display and street names", icon = "bike", onClick = { act.sheet("cluster:all") })
                        // Reading another maps app's turns is Android-only. Opens the same picker as Route.
                        if (app.waylink.core.Platform.caps.readNavApps) {
                            Hairline(66.dp)
                            ListRow("Live turns from", app.waylink.core.NavSource.of(st.navSource).name, icon = app.waylink.ui.route.navIcon(app.waylink.core.NavSource.of(st.navSource)), onClick = { act.sheet("nav-source") })
                        }
                    }
                }
            }
            "set:phone" -> {
                PageHead("Phone & alerts", "Calls, messages and reminders", onBack = back)
                val ctx = LocalContext.current
                val tick = app.waylink.ui.route.rememberResumeTick()
                ListCard(title = "Calls & messages") {
                    ListRow("Auto-reply", "Texts back while you ride", icon = "chat", end = if (st.autoReply) "On" else "Off", onClick = { act.sheet("autoreply") })
                    // Only when both WhatsApp and WhatsApp Business are on the phone: which one the Open button starts.
                    val bothWa = remember(tick) { app.waylink.data.WhatsApps.both(ctx) }
                    if (bothWa) {
                        Hairline(66.dp)
                        ListRow("WhatsApp opens", "Regular or Business", icon = "chat", end = if (st.waApp == "business") "Business" else if (st.waApp == "personal") "WhatsApp" else "Ask", onClick = { act.sheet("wa-pick:set") })
                    }
                    // Only displays that Bajaj says control music (the NS400Z) send presses outside a call.
                    if (s.model.connect?.music == true) {
                        Hairline(66.dp)
                        ListRow("Music from the handlebar", "Tap plays or pauses, hold skips", icon = "volume", trailing = { Switch(st.handlebarMedia, "Music from the handlebar", { act.toggle("handlebarMedia") }) })
                    }
                }
                Spacer(Modifier.height(12.dp))
                val need = remember(tick, st.navSource, st.reminders) { app.waylink.ui.route.Perms.needed(ctx, s) }
                ListCard(title = "Alerts & permissions") {
                    ListRow("Phone reminders", "Fuel, service and papers due", icon = "bell", end = if (st.reminders) "On" else "Off", trailing = {
                        Switch(st.reminders, "Phone reminders", {
                            act.toggle("reminders")
                            // Turning them on without Android's OK leads to the permissions list.
                            if (!st.reminders && !app.waylink.data.Reminders.allowed(ctx)) act.sheet("perms")
                        })
                    })
                    Hairline(66.dp)
                    ListRow("Permissions", "What Waylink can use", icon = "shield", end = if (need == 0) "All set" else "$need needed", onClick = { act.sheet("perms") })
                }
            }
            "set:look" -> {
                PageHead("Look & sound", "Theme, accent, sound and icons", onBack = back)
                LookCard(s, act)
                LookMoreRows(st, flat = false, open = act::sheet, toggle = act::toggle)
            }
            "set:data" -> {
                PageHead("Data & region", "Currency, backup and SOS", onBack = back, action = { CircleBtn("info", "About Data & region", { act.help("backup") }) })
                // Every card on a page has a header band (Krishna, 12-19).
                ListCard(title = "Region & backup") {
                    ListRow("Country", "Currency and SOS numbers", icon = "globe", end = s.country.name, onClick = { act.sheet("country") })
                    Hairline(66.dp)
                    ListRow("Backup & restore", "Save, move or bring back your data", icon = "down", onClick = { act.sheet("backup") })
                    Hairline(66.dp)
                    ListRow("Linked computers", "Waylink on the web", icon = "grid", end = if (computers == 0) "None" else "$computers", onClick = { act.sheet("computers") })
                }
                // Kept apart so it can't be tapped by mistake. One row; the sheet offers data only, or a fresh install.
                Spacer(Modifier.height(20.dp))
                ListCard(title = "Reset") {
                    ListRow("Erase & reset", if (s.sample) "Clear the sample data, or start fresh" else "Clear your data, or start fresh", icon = "trash", danger = true, onClick = { act.sheet("wipe") })
                }
                Txt("Your data is private and never sold.", T.row.copy(fontSize = 13.5.sp, lineHeight = 20.sp), W.c.ink3, Modifier.padding(start = 16.dp, end = 16.dp, top = 12.dp))
            }
            else -> {
                PageHead("Help & about", "Version, credits and licences", onBack = back)
                val demo = live.scenario == "demo"
                ListCard(title = "Help") {
                    ListRow("Questions and answers", "Pairing, fuel, weather, privacy", icon = "info", onClick = { act.sheet("faq") })
                    Hairline()
                    ListRow("Report a problem", "Copy your app details and tell us", icon = "flag", onClick = { act.sheet("report") })
                    Hairline()
                    ListRow("Refresh the app", "Latest version, data kept", icon = "refresh", onClick = { act.dev("refresh") })
                    Hairline()
                    ListRow("About Waylink", "Version $APP_VERSION · MIT licence", icon = "heart", onClick = { act.sheet("about") })
                    Hairline()
                    // A full made-up garage to try every screen; your own data comes back on Exit (Krishna, 2026-12-13).
                    ListRow("Try with demo data", if (demo) "On · tap to go back to yours" else "Two bikes, rides, papers, alerts", icon = "play", onClick = { act.scenario(if (demo) null else "demo"); back() })
                }
                Spacer(Modifier.height(20.dp))
                TroubleshootCard()
                Spacer(Modifier.height(20.dp))
                // .w.sup: a small ask with one button to the plans.
                Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
                    app.waylink.ui.today.CardTitle("Support Waylink")
                    Txt("Paper themes thank our supporters.", T.row.copy(fontSize = 13.5.sp, lineHeight = 19.sp), W.c.ink3)
                    app.waylink.ui.components.Btn("See plans", { act.sheet("support") }, Modifier.fillMaxWidth().padding(top = 14.dp), icon = "love")
                }
            }
        }
    } }
}

/** Sound, icons, fonts and styles: the "look-more" sheet's body, and the lower half of the Look & sound page (flat = false). */
@Composable
fun LookMoreRows(st: Settings, flat: Boolean, open: (String) -> Unit, toggle: (String) -> Unit, setBar: (String) -> Unit = {}) {
    Spacer(Modifier.height(if (flat) 16.dp else 20.dp))
    val appIcon = app.waylink.data.AppIcon.STYLES.firstOrNull { it.first == st.iconStyle }?.second ?: "Classic"
    val look = app.waylink.ui.theme.Looks.ICONS.firstOrNull { it.first == st.icons }?.second ?: "Line"
    val title = app.waylink.ui.theme.Fonts.TITLE_NAMES[st.font] ?: "System"
    val body = app.waylink.ui.theme.Fonts.BODIES.firstOrNull { it.first == st.bodyFont }?.second ?: "System"
    val chart = RIDE_CHARTS[st.rideChart.coerceIn(0, 2)]
    val prog = app.waylink.ui.theme.Looks.PROGRESS.firstOrNull { it.first == st.progress }?.second ?: "Fuel gauge"
    val bar = TAB_BARS.first { it.first == tabBarStyle(st) }.second
    // In the sheet the value is a second line; on the Look page it sits at the end (r35).
    fun d(v: String) = if (flat) v else null
    fun e(v: String) = if (flat) null else v
    // Sound effects sits at the top of this card, not in a card of its own (Krishna, 2026-12-12).
    // On the Look page this card gets a header band like the Theme card above it (Krishna, 12-19).
    ListCard(flat = flat, rows = !flat, title = if (flat) null else "Sound & style") {
        ListRow("Sound effects", icon = "volume", trailing = { Switch(st.sounds, "Sound effects", { toggle("sounds") }) })
        Hairline(66.dp)
        // A row with the current style; the sheet shows the styles drawn out (Krishna, 2026-12-12).
        ListRow("Tab bar", d(bar), icon = "grid", end = e(bar), onClick = { open("pick-tabbar") })
        Hairline(66.dp)
        ListRow("Icons", d("$appIcon · $look"), icon = "sparkles", end = e(look), onClick = { open("pick-brand") })
        Hairline(66.dp)
        ListRow("Fonts", d("$title · $body"), icon = "font", end = e(title), onClick = { open("pick-font") })
        Hairline(66.dp)
        ListRow("Ride chart", d(chart), icon = "trips", end = e(chart), onClick = { open("pick-ridechart") })
        Hairline(66.dp)
        ListRow("Progress style", d(prog), icon = "progress", end = e(prog), onClick = { open("pick-progress") })
    }
}

/** The tab bar sheet: one short list, each style as a small drawn thumbnail with its name, line and a check. */
@Composable
internal fun TabBarPicker(cur: String, onPick: (String) -> Unit) {
    // Three tiny phones side by side, each with its tab bar drawn at the bottom (Krishna's pick C, 2026-12-12).
    val c = W.c
    Row(Modifier.fillMaxWidth().padding(bottom = 6.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        listOf("pill" to "Pill", "float" to "Floating", "classic" to "Classic").forEach { (k, name) ->
            val on = k == cur
            Column(
                Modifier.weight(1f).semantics { selected = on }.pressable(label = "$name tab bar", scale = 0.96f) { onPick(k) },
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                val frame = RoundedCornerShape(18.dp * CORNER)
                Box(
                    Modifier.fillMaxWidth().aspectRatio(0.72f).clip(frame).background(c.card)
                        .border(if (on) 2.dp else 1.5.dp, if (on) c.ink else c.line, frame).padding(5.dp)
                        .clip(RoundedCornerShape(13.dp * CORNER)).background(c.bg).padding(horizontal = 8.dp, vertical = 10.dp),
                ) {
                    // A hint of a page: a title, a card and a line.
                    Column {
                        Box(Modifier.fillMaxWidth(0.6f).height(8.dp).clip(CircleShape).background(c.inkA(0.08f)))
                        Spacer(Modifier.height(7.dp))
                        Box(Modifier.fillMaxWidth().height(30.dp).clip(RoundedCornerShape(7.dp)).background(c.inkA(0.08f)))
                        Spacer(Modifier.height(7.dp))
                        Box(Modifier.fillMaxWidth(0.8f).height(6.dp).clip(CircleShape).background(c.inkA(0.08f)))
                    }
                    Box(Modifier.align(Alignment.BottomCenter).fillMaxWidth()) { BarSketch(k) }
                }
                Spacer(Modifier.height(8.dp))
                Txt(name, T.rowSub.copy(fontWeight = if (on) FontWeight.Bold else FontWeight.Medium), if (on) c.ink else c.ink3, maxLines = 1)
            }
        }
    }
}

/** A tab bar in miniature: what each style looks like with the three tabs (the bar ones add Settings). */
@Composable
private fun BarSketch(k: String) {
    val c = W.c
    val solid = if (c.dark) c.inkA(0.16f) else c.ink
    val onSolid = if (c.dark) c.ink else c.bg
    val four = listOf("today", "route", "bike", "settings")
    when (k) {
        "float" -> Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Row(
                Modifier.height(20.dp).clip(CircleShape).background(c.card).border(1.dp, c.line, CircleShape).padding(2.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                listOf("today", "route", "bike").forEachIndexed { i, ic ->
                    Box(Modifier.width(18.dp).fillMaxHeight().clip(CircleShape).background(if (i == 0) solid else Color.Transparent), contentAlignment = Alignment.Center) {
                        Ic(ic, size = 9.dp, tint = if (i == 0) onSolid else c.ink3)
                    }
                }
            }
            Spacer(Modifier.weight(1f))
            Box(Modifier.size(18.dp).clip(CircleShape).background(solid), contentAlignment = Alignment.Center) { Ic("plus", size = 9.dp, tint = onSolid) }
        }
        "classic" -> Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
            four.forEachIndexed { i, ic ->
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                    Box(Modifier.width(8.dp).height(2.dp).clip(CircleShape).background(if (i == 0) c.ink else Color.Transparent))
                    Spacer(Modifier.height(3.dp))
                    Ic(ic, size = 10.dp, tint = if (i == 0) c.ink else c.ink3)
                    Spacer(Modifier.height(2.dp))
                    Box(Modifier.width(11.dp).height(2.dp).clip(CircleShape).background(if (i == 0) c.ink2 else c.inkA(0.18f)))
                }
            }
        }
        else -> Row(Modifier.fillMaxWidth().height(18.dp), verticalAlignment = Alignment.CenterVertically) {
            four.forEachIndexed { i, ic ->
                Box(Modifier.weight(1f).fillMaxHeight().padding(horizontal = 1.dp).clip(CircleShape).background(if (i == 0) c.inkA(0.08f) else Color.Transparent), contentAlignment = Alignment.Center) {
                    Ic(ic, size = 10.dp, tint = if (i == 0) c.ink else c.ink3)
                }
            }
        }
    }
}

/** Record a log (Krishna, 12-21): start it, reproduce the problem, then Stop and share sends the file. */
@Composable
private fun TroubleshootCard() {
    val ctx = androidx.compose.ui.platform.LocalContext.current
    val log = app.waylink.data.DiagLog
    ListCard(title = "Troubleshooting") {
        if (log.on) {
            ListRow("Recording a log", "${log.count} lines so far. Do what went wrong, then stop.", icon = "list", chevron = false, trailing = {
                androidx.compose.foundation.layout.Box(Modifier.size(10.dp).clip(androidx.compose.foundation.shape.CircleShape).background(W.c.red))
            })
            Column(Modifier.padding(vertical = 12.dp), verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
                app.waylink.ui.components.Btn("Stop and share", { if (!log.stopAndShare(ctx)) android.widget.Toast.makeText(ctx, "Couldn’t open the share sheet.", android.widget.Toast.LENGTH_SHORT).show() }, Modifier.fillMaxWidth(), icon = "share")
                app.waylink.ui.components.Btn("Discard", { log.discard() }, Modifier.fillMaxWidth(), kind = app.waylink.ui.components.BtnKind.SOFT)
            }
        } else {
            ListRow("Record a log", "Collects what the app does while you repeat a problem, to send us", icon = "list", chevron = false, onClick = { log.start(APP_VERSION) })
        }
    }
}
