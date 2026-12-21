package app.waylink.ui.shell

import androidx.compose.animation.AnimatedVisibility
import app.waylink.ui.components.rowPress
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.draw.shadow
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import kotlinx.coroutines.launch
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.unit.em
import androidx.compose.foundation.layout.widthIn
import app.waylink.core.AppState
import app.waylink.core.Catalog
import app.waylink.core.Fmt
import app.waylink.core.modelName
import app.waylink.core.needsYou
import app.waylink.core.shortName
import app.waylink.core.vehicleTitle
import app.waylink.data.LinkState
import app.waylink.data.Live
import app.waylink.ui.components.Avatar
import app.waylink.ui.components.BikeArt
import app.waylink.ui.components.CircleBtn
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.Ic
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.ListRow
import app.waylink.ui.components.Page
import app.waylink.ui.components.PageHead
import app.waylink.ui.components.SectionGap
import app.waylink.ui.components.SectionHead
import app.waylink.ui.components.Switch
import app.waylink.ui.components.Txt
import app.waylink.ui.components.card
import app.waylink.ui.components.IconTile
import app.waylink.ui.components.pressable
import app.waylink.ui.theme.Accent
import app.waylink.ui.theme.Serif
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W

/** What Settings can do. Sheet keys follow the web app ("vehicle:<id>", "specs", "backup"). */
interface SettingsActions {
    fun sheet(key: String)
    fun page(key: String)
    fun help(key: String)
    fun toggle(key: String)
    fun setDisplay(on: Boolean)
    fun theme(key: String)
    fun accent(key: String)
    fun sim(on: Boolean)
    fun soon(what: String)
    /** Developer actions: "onboarding", "splash", "loading", "pair-all". */
    fun dev(key: String)
    /** Preview states: null for my data, "empty" or "edge". */
    fun scenario(key: String?)
    /** The switch click sound, for local toggles like the Look disclosure. */
    fun click(on: Boolean)
    /** Switches tab ("route"). */
    fun tab(key: String) {}
    /** Seven taps on the version line show (or hide) the Developer section. */
    fun unlockDev() {}
    fun hideDev() = unlockDev()
    /** Tab bar style: "pill", "float" or "classic". */
    fun setTabBar(key: String) {}
}

val RIDE_CHARTS = listOf("Calendar", "Km per week", "Km by weekday")

/** Tab bar styles: key, name, line. */
val TAB_BARS = listOf(
    Triple("pill", "Pill", "A soft pill on the current tab"),
    Triple("float", "Floating", "Three tabs and a round button"),
    Triple("classic", "Classic", "Icons with names"),
)
fun tabBarStyle(st: app.waylink.core.Settings): String = if (st.classicTabBar) "classic" else if (st.floatTabBar) "float" else "pill"

/** Bluetooth state in a word, as on the vehicle card. */
fun connText(s: AppState, live: Live) = when {
    live.link == LinkState.CONNECTED -> if (live.simulated) "Simulated" else "Connected"
    live.link == LinkState.CONNECTING -> "Connecting"
    live.link == LinkState.SCANNING || live.link == LinkState.RECONNECTING -> "Searching"
    s.vehicle.bike.id != null -> "Not connected"
    else -> "Not paired"
}

/** The bike card with its spec sheet, odometer and Bluetooth rows. It lives on the Bike tab (Krishna, 2026-12-12). */
@Composable
internal fun GarageCard(s: AppState, live: Live, head: String = "Garage", sheet: (String) -> Unit) {
    val c = W.c
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    val v = s.vehicle
    val conn = connText(s, live)
    SectionHead(head, right = { if (s.vehicles.size > 1) Txt("Switch", T.link, c.ink2, Modifier.pressable(label = "Switch vehicle") { sheet("garage") }) })
    Column(Modifier.fillMaxWidth().card(20.dp)) {
        Box {
            Row(
                Modifier.fillMaxWidth().pressable(label = "Switch vehicle") { sheet("garage") }.padding(start = 12.dp, end = 58.dp, top = 12.dp, bottom = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                // .art.card-art 96 × 96, radius 16; .vc-name 20/23 semibold; .vc-line 14 ink-2; eyebrow 13.5 ink-3
                BikeArt(Modifier.size(96.dp), 16.dp, s.vehicle.colour, s.vehicle.photo)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Txt(vehicleTitle(s), T.cardTitle.copy(fontSize = 20.sp, lineHeight = 23.sp), c.ink, maxLines = 2)
                    Spacer(Modifier.height(3.dp))
                    Txt((if (v.nickname.isNotBlank()) modelName(s, s.model) + " · " else "") + v.plate.ifBlank { "No plate" }, T.row, c.ink2, maxLines = 1)
                    Spacer(Modifier.height(8.dp))
                    Txt("${f.short(v.odo)} km · $conn", T.eyebrow, c.ink3, maxLines = 1)
                }
            }
            // .vcard .edit: 36 dp, flat ink 6 %, 42 down and 14 in from the corner
            CircleBtn("edit", "Edit vehicle", { sheet("vehicle:${v.id}") }, Modifier.align(Alignment.TopEnd).padding(top = 42.dp, end = 14.dp), size = 36.dp, flat = true, iconSize = 15.dp)
        }
        Hairline()
        ListRow("Spec sheet", "Oil, tyres, chain, plugs", icon = "spec", onClick = { sheet("specs") })
        Hairline(66.dp)
        ListRow("Odometer", "Correct it if it drifts", icon = "gauge", end = "${f.num(Math.floor(v.odo))} km", onClick = { sheet("odo") })
        Hairline(66.dp)
        ListRow("Bluetooth", "Pair and check the link", icon = "bt", end = conn, onClick = { sheet("pair") })
    }
}

/** The Settings tab, a port of settings() in web-v0/js/views.js. */
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
@Composable
fun SettingsScreen(s: AppState, live: Live, act: SettingsActions, bottom: Dp, onFocused: () -> Unit = {}, computers: Int = 0) {
    val c = W.c
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    val v = s.vehicle
    val st = s.settings
    val conn = connText(s, live)
    Page(bottom) { androidx.compose.runtime.CompositionLocalProvider(app.waylink.ui.components.LocalBigRowIcons provides true) {
        PageHead("Settings", "Profile, look and alerts")
        live.scenario?.let { app.waylink.ui.components.PreviewBar(it, { act.scenario(null) }); Spacer(Modifier.height(12.dp)) }
        ProfileCard(s) { act.page("profile") }

        // Settings A (Krishna, 2026-12-12): like iPhone Settings. Three everyday switches up top, then the groups with
        // coloured icon tiles and their state on the right, then Support and Help together.
        val ctx = androidx.compose.ui.platform.LocalContext.current
        val tick = app.waylink.ui.route.rememberResumeTick()
        val need = androidx.compose.runtime.remember(tick, st.navSource, st.reminders) { app.waylink.ui.route.Perms.needed(ctx, s) }
        val wine = if (c.dark) androidx.compose.ui.graphics.Color(0xFFE4A1A8) else androidx.compose.ui.graphics.Color(0xFF7A2E3A)
        val blue = if (c.dark) androidx.compose.ui.graphics.Color(0xFF9DB6DC) else androidx.compose.ui.graphics.Color(0xFF3B5B8C)
        Spacer(Modifier.height(14.dp))
        androidx.compose.runtime.CompositionLocalProvider(app.waylink.ui.components.LocalBigRowIcons provides false) {
            ListCard {
                ListRow("Ride mode by itself", icon = "speed", tone = wine, trailing = { Switch(st.autoRide, "Ride mode by itself", { act.toggle("autoRide") }) })
                Hairline(66.dp)
                // Turning it on goes through its sheet, which asks for the call permission it needs.
                ListRow("Crash detection", icon = "siren", tone = c.red, trailing = { Switch(st.crashDetect, "Crash detection", { if (st.crashDetect) act.toggle("crashDetect") else act.sheet("crash") }) })
                Hairline(66.dp)
                ListRow("Sound effects", icon = "volume", tone = blue, trailing = { Switch(st.sounds, "Sound effects", { act.toggle("sounds") }) })
            }
            Spacer(Modifier.height(14.dp))
            ListCard {
                val on = ridingOn(st)
                ListRow("Riding", icon = "speed", tone = wine, end = if (on == 0) "Off" else "$on on", onClick = { act.page("set:riding") })
                Hairline(66.dp)
                ListRow("Phone & alerts", icon = "phone", tone = c.sage, end = if (need == 0) "All set" else "$need needed", onClick = { act.page("set:phone") })
                Hairline(66.dp)
                ListRow("Look", icon = "palette", tone = c.amber, end = lookSummary(st), onClick = { act.page("set:look") })
                Hairline(66.dp)
                ListRow("Data & region", icon = "globe", tone = blue, end = s.country.name, onClick = { act.page("set:data") })
            }
            Spacer(Modifier.height(14.dp))
            ListCard {
                ListRow("Support Waylink", icon = "love", tone = c.red, onClick = { act.sheet("support") })
                Hairline(66.dp)
                ListRow("Help & about", icon = "info", tone = c.sage, onClick = { act.page("set:help") })
                Hairline(66.dp)
                // Troubleshooting (Krishna, 12-21): asks before it starts, stops by itself after 20 minutes.
                val log = app.waylink.data.DiagLog
                var mins by remember { mutableStateOf(0L) }
                LaunchedEffect(log.on, log.started) { while (log.on) { mins = (System.currentTimeMillis() - log.started) / 60000; kotlinx.coroutines.delay(30_000) } }
                ListRow("Record a log", if (log.on) null else "Catch errors to send our support team", icon = "list", tone = c.amber, end = if (log.on) "Recording · $mins min" else null, onClick = { act.sheet("log-record") })
            }
        }

        if (st.devUnlocked || live.scenario != null) {
        SectionGap()
        SectionHead("Developer", help = { act.help("developer") }, right = { Txt("Hide", T.link, c.ink2, Modifier.pressable(label = "Hide developer tools") { act.hideDev() }) })
        ListCard {
            val simOn = live.simulated && live.link == LinkState.CONNECTED
            // One item for the three full-screen previews.
            ListRow("Show a screen", "First launch, the logo, or loading", icon = "sparkles", trailing = {})
            Row(Modifier.fillMaxWidth().horizontalScroll(androidx.compose.foundation.rememberScrollState()).padding(start = 66.dp, end = 16.dp, bottom = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                app.waylink.ui.components.Chip("Onboarding", { act.dev("onboarding") })
                app.waylink.ui.components.Chip("Splash", { act.dev("splash") })
                app.waylink.ui.components.Chip("Loading", { act.dev("loading") })
            }
            Hairline(66.dp)
            // The thank-you sheet as each plan sees it after paying.
            ListRow("Thank-you sheet", "What each plan sees after paying", icon = "love", trailing = {})
            Row(Modifier.fillMaxWidth().horizontalScroll(androidx.compose.foundation.rememberScrollState()).padding(start = 66.dp, end = 16.dp, bottom = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                app.waylink.data.Support.TIERS.forEach { t -> app.waylink.ui.components.Chip(t.name, { act.sheet("thanks:${t.id}") }) }
            }
            Hairline(66.dp)
            ListRow("Friend", "Unlocks Paper, as if you’d paid", icon = "palette", trailing = { Switch(st.supporter, "Friend", { act.toggle("supporter") }) })
            Hairline(66.dp)
            ListRow("Patron", "As if you’d given ₹520", icon = "sparkles", trailing = { Switch(st.supporterPlus, "Patron", { act.toggle("supporterPlus") }) })
            Hairline(66.dp)
            // One item for the placeholder ads: where they show, and the paid "no ads" state that hides them.
            ListRow("Ads", app.waylink.ui.components.AdMob.status.collectAsState().value, icon = "image", trailing = {})
            Row(Modifier.fillMaxWidth().horizontalScroll(androidx.compose.foundation.rememberScrollState()).padding(start = 66.dp, end = 16.dp, bottom = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                app.waylink.ui.components.Chip("At the top", { act.toggle("hideAds") }, on = !st.hideAds)
                app.waylink.ui.components.Chip("Under Rides", { act.toggle("adRides") }, on = st.adRides)
                app.waylink.ui.components.Chip("In lists", { act.toggle("adLists") }, on = st.adLists)
                app.waylink.ui.components.Chip("No ads", { act.toggle("adFree") }, on = st.adFree)
            }
            Hairline(66.dp)
            ListRow("Simulated bike", "Try it all without a bike", icon = "bolt", trailing = { Switch(simOn, "Simulated bike", { act.sim(!simOn) }) })
            Hairline(66.dp)
            val devCtx = androidx.compose.ui.platform.LocalContext.current
            app.waylink.ui.route.DevFlags.load(devCtx)
            ListRow("Fake ride", "Play a route without moving", icon = "play", trailing = { Switch(app.waylink.ui.route.DevFlags.fakeRide, "Fake ride", { app.waylink.ui.route.DevFlags.setFakeRide(devCtx, !app.waylink.ui.route.DevFlags.fakeRide) }) })
            Hairline(66.dp)
            ListRow("Show Bluetooth messages", "Raw bytes on the Route tab", icon = "btMsgs", trailing = { Switch(st.devFrames, "Show Bluetooth messages", { act.toggle("devFrames") }) })
            Hairline(66.dp)
            ListRow("Pair from all devices", "If your bike isn’t listed", icon = "bt", onClick = { act.dev("pair-all") })
            Hairline(66.dp)
            ListRow("Connection log", "Each step of the Bluetooth link", icon = "list", end = "${live.linkLog.size}", onClick = { act.sheet("log") })
            Hairline(66.dp)
            ListRow("Protocol", "Service, frames and timings", icon = "protocol", onClick = { act.sheet("protocol") })
        }
        // Preview states: a made-up garage, the real one is put aside and comes back on Exit.
        Spacer(Modifier.height(20.dp))
        Column(Modifier.fillMaxWidth().card(20.dp).padding(18.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Txt("Preview states", T.msT, c.ink, Modifier.weight(1f))
                Txt("Your data is safe", T.eyebrow, c.ink3)
            }
            Spacer(Modifier.height(12.dp))
            SegPills(listOf("real" to "My data", "demo" to "Demo", "empty" to "Empty", "edge" to "Edge"), live.scenario ?: "real") { act.scenario(it.takeIf { k -> k != "real" }) }
            app.waylink.ui.components.Hint("Preview only. Nothing is saved.")
        }
        }

        // footer.about: 36 + 15vh down, the Loop wordmark (web brandOf() is always "loop"), version in the body face, legal line
        val vh = androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp
        Spacer(Modifier.height(36.dp + (vh * 0.15f).dp))
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            app.waylink.ui.components.LoopWordmark(24f, animate = false)
            Spacer(Modifier.height(4.dp))
            // Like Android's build number: seven taps show the Developer section (and seven more hide it).
            var taps by androidx.compose.runtime.remember { androidx.compose.runtime.mutableIntStateOf(0) }
            Txt("Version $APP_VERSION · MIT licence", T.rowSub.copy(fontSize = 13.5.sp, lineHeight = 20.sp), c.ink3,
                Modifier.pressable(label = "Version $APP_VERSION", scale = 1f) { taps++; if (taps >= 7) { taps = 0; act.unlockDev() } }.padding(horizontal = 12.dp, vertical = 6.dp))
            Spacer(Modifier.height(8.dp))
            Txt("Not affiliated with Bajaj Auto, OTC, Google or WhatsApp.", T.rowSub.copy(fontSize = 12.5.sp, lineHeight = 18.75.sp, textAlign = TextAlign.Center), c.ink4, Modifier.widthIn(max = 250.dp))
        }
    } }
}

/** .seg pills: the chosen one filled with ink, the rest outlined on raised paper. */
@Composable
fun SegPills(items: List<Pair<String, String>>, on: String, onPick: (String) -> Unit) {
    val c = W.c
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        items.forEach { (k, l) ->
            val sel = k == on
            Box(
                Modifier.weight(1f).height(38.dp).clip(CircleShape).background(if (sel) c.ink else c.raised)
                    .then(if (sel) Modifier else Modifier.border(1.dp, c.line, CircleShape))
                    .semantics { selected = sel }.pressable(label = l, role = Role.RadioButton) { onPick(k) },
                contentAlignment = Alignment.Center,
            ) { Txt(l, T.row.copy(fontSize = 13.5.sp, fontWeight = if (sel) androidx.compose.ui.text.font.FontWeight.Medium else androidx.compose.ui.text.font.FontWeight.Normal), if (sel) c.bg else c.ink2, maxLines = 1) }
        }
    }
}

const val APP_VERSION = "1.0"

/** The profile card (.profile-card): avatar, name, and the emergency info folded underneath (.pc-more). */
@Composable
private fun ProfileCard(s: AppState, onOpen: () -> Unit) {
    val c = W.c
    val p = s.profile
    val rows = listOfNotNull(
        p.blood.takeIf { it.isNotBlank() }?.let { Triple("drop", "Blood", it) },
        p.iceName.takeIf { it.isNotBlank() }?.let { Triple("phone", "Emergency contact", it) },
        p.medical.takeIf { it.isNotBlank() }?.let { Triple("hospital", "Medical notes", it) },
    )
    var open by rememberSaveable { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().card(20.dp)) {
        Row(Modifier.fillMaxWidth().pressable(label = "Your profile", onClick = onOpen).padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Avatar(p.avatar, photo = p.photo)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Txt(shortName(p.name).ifEmpty { "Add your name" }, T.cardTitle.copy(lineHeight = 24.15.sp), c.ink, maxLines = 1)
                Txt(if (rows.isNotEmpty()) "Rider profile" else "Licence, blood group, SOS contact", T.row, c.ink3, maxLines = 1)
            }
            Spacer(Modifier.width(12.dp))
            Ic("chev", size = 16.dp, tint = c.ink3)
        }
        if (rows.isNotEmpty()) {
            val sum = listOfNotNull(
                p.blood.takeIf { it.isNotBlank() }?.let { "Blood $it" },
                "ICE".takeIf { p.iceName.isNotBlank() },
                "Medical".takeIf { p.medical.isNotBlank() },
            ).joinToString(" · ")
            // summary chevron points down, and up when open (rotate 90 → -90 over .2s)
            val turn by animateFloatAsState(if (open) -90f else 90f, androidx.compose.animation.core.tween(200), label = "pc")
            Hairline()
            Row(
                Modifier.fillMaxWidth().rowPress(label = "Emergency info") { open = !open }.padding(horizontal = 16.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Ic("shield", size = 17.dp, tint = c.ink3)
                Spacer(Modifier.width(10.dp))
                Txt("Emergency info", T.row.copy(fontSize = 14.5.sp, lineHeight = 21.75.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), c.ink)
                Spacer(Modifier.width(10.dp))
                Txt(sum, T.rowSub, c.ink3, Modifier.weight(1f), maxLines = 1)
                Spacer(Modifier.width(10.dp))
                Ic("chev", Modifier.rotate(turn), size = 17.dp, tint = c.ink3)
            }
            // A tray at the card's foot (Krishna, 12-13: the soft cells looked bad): one row each, grey tile,
            // small label over the value, dashed lines between; the contact calls on tap.
            val ctx = androidx.compose.ui.platform.LocalContext.current
            AnimatedVisibility(open) {
                val edge = c.inkA(0.07f)
                Column(
                    Modifier.fillMaxWidth().background(c.inkA(0.045f)).drawBehind {
                        drawLine(edge, androidx.compose.ui.geometry.Offset(0f, 0.5f), androidx.compose.ui.geometry.Offset(size.width, 0.5f), 1.dp.toPx(),
                            pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
                    }.padding(vertical = 4.dp),
                ) {
                    rows.forEachIndexed { i, r ->
                        if (i > 0) Box(Modifier.padding(horizontal = 16.dp)) { Hairline() }
                        val call = if (r.second == "Emergency contact" && p.icePhone.isNotBlank()) ({
                            runCatching { ctx.startActivity(android.content.Intent(android.content.Intent.ACTION_DIAL, android.net.Uri.parse("tel:" + android.net.Uri.encode(p.icePhone.replace(" ", "")))).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)) }
                            Unit
                        }) else null
                        PcRow(r, call)
                    }
                }
            }
        }
    }
}

@Composable
private fun PcRow(row: Triple<String, String, String>, call: (() -> Unit)?) {
    val c = W.c
    Row(
        Modifier.fillMaxWidth().then(if (call != null) Modifier.pressable(label = "Call ${row.third}", scale = 0.99f, onClick = call) else Modifier)
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        IconTile(row.first, size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Txt(row.second, T.rowSub, c.ink3, maxLines = 1)
            Txt(row.third, T.rowTitle, c.ink, maxLines = if (row.second == "Medical notes") 3 else 1)
        }
        if (call != null) Box(Modifier.size(36.dp).clip(CircleShape).background(c.inkA(0.06f)), contentAlignment = Alignment.Center) { Ic("phone", size = 17.dp, tint = c.ink2) }
    }
}

/** Themes, accents, and the "Sound, icons & fonts" disclosure (.themecard, .tc-more). */
@Composable
internal fun LookCard(s: AppState, act: SettingsActions) {
    val c = W.c
    Column(Modifier.fillMaxWidth().card(20.dp)) {
        Column(Modifier.padding(16.dp)) {
            // Auto follows the phone: Paper and Paper dark for supporters, Light and Dark otherwise. Off, every theme is there to pick.
            val auto = s.settings.theme == "auto"
            val sysDark = androidx.compose.foundation.isSystemInDarkTheme()
            val sup = s.settings.supporter
            val pair = if (sup) listOf("sketch", "sketchdark") else listOf("paper", "obsidian")
            val nowKey = if (sysDark) pair[1] else pair[0]
            fun nameOf(k: String) = app.waylink.ui.theme.THEMES.firstOrNull { it[0] == k }?.get(1) ?: ""
            // Redesign (Krishna, 12-13: the Match-the-phone switch looked off): Auto is simply the first theme tile, beside
            // the others, in a 3-column grid of small previews with full names; then the accents.
            app.waylink.ui.today.CardTitle("Theme") { app.waylink.ui.today.HeadNote(if (auto) "Auto · ${nameOf(nowKey)} now" else nameOf(s.settings.theme)) }
            app.waylink.ui.theme.THEMES.chunked(3).forEachIndexed { r, row ->
                if (r > 0) Spacer(Modifier.height(12.dp))
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    row.forEach { t ->
                        val key = t[0]
                        val locked = key in app.waylink.ui.theme.PREMIUM_THEMES && !sup
                        val on = s.settings.theme == key
                        ThemeTile(t, if (key == "auto") pair else null, on, locked,
                            Modifier.weight(1f).semantics { selected = on }
                                .pressable(label = if (locked) "${t[1]}, for supporters" else if (key == "auto") "Auto, follows the phone" else t[1], role = Role.RadioButton, scale = 0.95f) {
                                    if (locked) act.sheet("paper") else act.theme(key)
                                })
                    }
                    repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
            Box(Modifier.padding(vertical = 14.dp)) { Hairline() }
            app.waylink.ui.today.CardTitle("Accent", band = false) { Txt(Accent.entries.firstOrNull { it.key == s.settings.accent }?.label ?: "", T.rowSub, c.ink3, maxLines = 1) }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Accent.entries.forEach { a ->
                    val on = s.settings.accent == a.key
                    val col = if (c.dark) a.dark else a.light
                    // .accentopt .dot: 32 dp glossy dot with a white inner ring; on, it shrinks to .92 inside a 1.5 dp accent ring
                    val k by animateFloatAsState(if (on) 0.92f else 1f, androidx.compose.animation.core.tween(200, easing = app.waylink.ui.theme.Spring), label = "acc")
                    val density = androidx.compose.ui.platform.LocalDensity.current.density
                    Box(
                        Modifier.size(46.dp).semantics { selected = on }.pressable(label = a.label, role = Role.RadioButton, scale = 0.9f) { act.accent(a.key) },
                        contentAlignment = Alignment.Center,
                    ) {
                        if (on) Box(Modifier.size(36.dp).border(1.5.dp, col, CircleShape))
                        Box(
                            Modifier.size(32.dp).graphicsLayer { scaleX = k; scaleY = k }
                                .shadow(if (on) 0.dp else 1.5.dp, CircleShape).clip(CircleShape)
                                .background(col)
                                .background(androidx.compose.ui.graphics.Brush.radialGradient(
                                    0f to Color.White.copy(alpha = 0.45f), 0.55f to Color.White.copy(alpha = 0f),
                                    center = androidx.compose.ui.geometry.Offset(32f * 0.32f * density, 32f * 0.28f * density), radius = 32f * density,
                                ))
                                .border(2.dp, Color.White.copy(alpha = if (on) 0.7f else 0.55f), CircleShape),
                        )
                    }
                }
            }
        }
    }
}

/** A theme as a small preview: its page colour, a card with two ink lines, the name under it. Auto shows its pair split on the diagonal. */
@Composable
private fun ThemeTile(t: List<String>, pair: List<String>?, on: Boolean, locked: Boolean, modifier: Modifier) {
    // A theme as a tiny screen (Krishna, 12-13): page colour, a title bar, a card with a tile, two lines and an accent
    // button; the picked one gets a ring set off by a gap. Auto splits its light and dark pair on the diagonal.
    val c = W.c
    fun hex(h: String) = Color(android.graphics.Color.parseColor(h))
    val shape = RoundedCornerShape(14.dp)
    val accent = c.accent
    fun colours(k: String) = app.waylink.ui.theme.THEMES.first { it[0] == k }
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Box(Modifier.fillMaxWidth().border(2.dp, if (on) c.accent else Color.Transparent, RoundedCornerShape(17.dp)).padding(3.dp)) {
            Box(Modifier.fillMaxWidth().height(86.dp).clip(shape).border(1.dp, c.inkA(0.08f), shape)) {
                val a = if (pair != null) colours(pair[0]) else t
                val b = if (pair != null) colours(pair[1]) else null
                androidx.compose.foundation.Canvas(Modifier.matchParentSize()) {
                    fun rr(col: Color, x: Float, y: Float, w: Float, h: Float, r: Float) =
                        drawRoundRect(col, androidx.compose.ui.geometry.Offset(x.dp.toPx(), y.dp.toPx()), androidx.compose.ui.geometry.Size(w.dp.toPx(), h.dp.toPx()), androidx.compose.ui.geometry.CornerRadius(r.dp.toPx()))
                    fun page(th: List<String>) {
                        val ink = hex(th[4])
                        drawRect(hex(th[2]))
                        rr(ink.copy(alpha = 0.85f), 9f, 9f, 24f, 4f, 1.5f)
                        // The card: from 19 down to the bottom padding, full width less 9 a side.
                        drawRoundRect(hex(th[3]), androidx.compose.ui.geometry.Offset(9.dp.toPx(), 19.dp.toPx()),
                            androidx.compose.ui.geometry.Size(size.width - 18.dp.toPx(), 40.dp.toPx()), androidx.compose.ui.geometry.CornerRadius(6.dp.toPx()))
                        rr(ink.copy(alpha = 0.12f), 16f, 26f, 11f, 11f, 3f)
                        rr(ink.copy(alpha = 0.8f), 32f, 27f, 22f, 3f, 1f)
                        rr(ink.copy(alpha = 0.3f), 32f, 33f, 15f, 3f, 1f)
                        rr(accent, 16f, 43f, 26f, 6f, 3f)
                    }
                    page(a)
                    if (b != null) {
                        val tri = androidx.compose.ui.graphics.Path().apply { moveTo(size.width, 0f); lineTo(size.width, size.height); lineTo(0f, size.height); close() }
                        clipPath(tri) { page(b) }
                    }
                }
            }
            if (locked) Box(Modifier.align(Alignment.TopEnd).padding(8.dp).size(20.dp).clip(CircleShape).background(c.raised), contentAlignment = Alignment.Center) { Ic("lock", size = 10.dp, tint = c.ink2) }
        }
        Spacer(Modifier.height(8.dp))
        Txt(t[1], T.rowSub.copy(fontSize = 13.sp, fontWeight = if (on) androidx.compose.ui.text.font.FontWeight(650) else androidx.compose.ui.text.font.FontWeight.Normal), if (on) c.ink else c.ink2, maxLines = 1)
    }
}


