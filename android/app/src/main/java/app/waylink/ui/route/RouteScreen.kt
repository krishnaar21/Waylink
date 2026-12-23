package app.waylink.ui.route

import android.content.Intent
import android.net.Uri
import androidx.compose.animation.core.animateFloat
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.animation.animateContentSize
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentHeight
import app.waylink.ui.components.LinkText
import app.waylink.ui.components.CircleBtn
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.draw.drawBehind
import androidx.compose.foundation.border
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.core.AppState
import app.waylink.core.Fmt
import app.waylink.core.Maneuvers
import app.waylink.core.Rehearsal
import app.waylink.core.distText
import app.waylink.core.tShort
import app.waylink.data.AppViewModel
import app.waylink.data.LinkState
import androidx.compose.ui.text.withStyle
import app.waylink.data.Live
import app.waylink.data.Nav
import app.waylink.data.WayUi
import app.waylink.data.Arrival
import app.waylink.core.ShortTurn
import app.waylink.core.WayStep
import app.waylink.core.minsText
import app.waylink.ui.components.Btn
import app.waylink.ui.components.BtnKind
import app.waylink.ui.components.Chip
import app.waylink.ui.components.FormField
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.Hint
import app.waylink.ui.components.Ic
import app.waylink.ui.components.Input
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.ListRow
import app.waylink.ui.components.Page
import app.waylink.ui.components.PageHead
import app.waylink.ui.components.SectionGap
import app.waylink.ui.components.SectionHead
import app.waylink.ui.components.Switch
import app.waylink.ui.components.Txt
import app.waylink.ui.components.card
import app.waylink.ui.components.pressable
import app.waylink.ui.logbook.SheetNav
import app.waylink.ui.logbook.SheetSpec
import app.waylink.ui.theme.Serif
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W

/** What the Route tab can do. The view model implements it. */
interface RouteActions {
    fun toast(text: String)
    fun toggleSetting(key: String)
    fun startRehearsal()
    fun sendTurn()
    fun setNavSpeed(x: Int)
    fun nextTurn()
    fun setNavDistance(m: Double)
    fun endNav()
    /** The slider's throttle blip. */
    fun uiTick(p: Float) {}
    /** Ride with Waylink: plan a route to a place (or typed words) and send each turn to the bike. */
    fun rideWithWaylink(lat: Double, lng: Double, name: String) {}
    fun rideWithWaylink(query: String) {}
    fun switchRoute(id: Int) {}
    fun toggleDemo() {}
    fun cycleDemoRate() {}
    fun closeArrival() {}
}

/** Set false to hide the Fake ride button (it can move to Developer settings later). */
/** Developer switches kept on this phone only. Fake ride shows on En route when Settings › Developer turns it on (Krishna, 12-21). */
object DevFlags {
    private var loaded = false
    var fakeRide by androidx.compose.runtime.mutableStateOf(false)
        private set
    fun load(ctx: android.content.Context) {
        if (loaded) return
        loaded = true
        fakeRide = ctx.getSharedPreferences("dev", android.content.Context.MODE_PRIVATE).getBoolean("fakeRide", false)
    }
    fun setFakeRide(ctx: android.content.Context, on: Boolean) {
        fakeRide = on
        ctx.getSharedPreferences("dev", android.content.Context.MODE_PRIVATE).edit().putBoolean("fakeRide", on).apply()
    }
}

/** The Route tab, a port of route() in web-v0/js/views.js. */
@Composable
fun RouteScreen(
    s: AppState, live: Live, vm: RouteActions, openSheet: (String) -> Unit, bottom: Dp, way: WayUi = WayUi(),
    /** The Ride tab puts your rides under the planner (Krishna, 2026-12-12: Route and Rides on one page). */
    rides: (@Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit)? = null,
) {
    val n = live.nav
    if (n != null) EnRoute(s, live, n, vm, openSheet, bottom, way) else Planner(s, live, vm, openSheet, bottom, way, rides)
}

@Composable
@OptIn(androidx.compose.foundation.ExperimentalFoundationApi::class)
private fun Planner(
    s: AppState, live: Live, vm: RouteActions, openSheet: (String) -> Unit, bottom: Dp, way: WayUi,
    rides: (@Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit)? = null,
) {
    val c = W.c
    val ctx = LocalContext.current
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    var dest by rememberSaveable { mutableStateOf("") }
    // A picked suggestion: navigation goes straight to it. Typing again lets go of it.
    var pickLat by rememberSaveable { mutableStateOf<Double?>(null) }
    var pickLng by rememberSaveable { mutableStateOf<Double?>(null) }
    var pickFor by rememberSaveable { mutableStateOf<String?>(null) }
    var hits by remember { mutableStateOf<List<app.waylink.data.PlaceSearch.Hit>>(emptyList()) }
    var searching by remember { mutableStateOf(false) }
    var empty by remember { mutableStateOf<String?>(null) }
    // The chosen maps app, or Google Maps when Waylink only rehearses (or on a phone that can't read other apps).
    val src = app.waylink.core.NavSource.of(s.settings.navSource).let { if (it.readsNotifications) it else app.waylink.core.NavSource.of("gmaps") }
    val near = s.profile.weatherAt?.let { it.lat to it.lon } ?: s.vehicle.parking?.let { it.lat to it.lng }
    val picked = pickLat != null && pickLng != null && pickFor == dest.trim()
    // Suggestions while typing, after a short pause, the same search as saved places use.
    androidx.compose.runtime.LaunchedEffect(dest) {
        val q = dest.trim()
        if (q.length < 3 || q == pickFor) { hits = emptyList(); searching = false; empty = null; return@LaunchedEffect }
        kotlinx.coroutines.delay(450)
        searching = true
        // A pasted Maps link or coordinates goes straight to that spot.
        if (app.waylink.core.GeoLink.isLink(q) || app.waylink.core.GeoLink.parse(q) != null) {
            hits = emptyList()
            val spot = app.waylink.data.PlaceSearch.spotFrom(q)
            if (spot != null) {
                val label = "%.5f, %.5f".format(java.util.Locale.ROOT, spot.first, spot.second)
                pickLat = spot.first; pickLng = spot.second; pickFor = label; dest = label; empty = null
            } else empty = if (app.waylink.core.GeoLink.isLink(q)) "Opens this link in ${src.name}. Tap Start there." else "Not a place Waylink can read."
            searching = false
            return@LaunchedEffect
        }
        val r = app.waylink.data.PlaceSearch.search(ctx, q, near?.first, near?.second)
        hits = r.hits
        empty = when { r.hits.isNotEmpty() -> null; r.failed -> "Can’t search right now. ${src.name} can still search it."; else -> "No matches here. ${src.name} can search it." }
        searching = false
    }
    val openMaps = {
        val d = dest.trim()
        if (d.isEmpty()) vm.toast("Where to?")
        else if (!app.waylink.data.NavApps.go(ctx, src, d, if (picked) pickLat else null, if (picked) pickLng else null, near)) vm.toast("No app can open maps.")
    }
    /** Waylink's own navigation: a picked place or a link goes straight there; typed words are looked up first. */
    val rideWaylink = {
        val d = dest.trim()
        when {
            d.isEmpty() -> vm.toast("Where to?")
            way.planning -> {}
            picked -> vm.rideWithWaylink(pickLat!!, pickLng!!, d)
            app.waylink.core.GeoLink.isLink(d) -> {
                val g = app.waylink.core.GeoLink.parse(d)
                if (g != null) vm.rideWithWaylink(g.first, g.second, "the pinned place") else vm.toast("Can’t read that link. Pick a place instead.")
            }
            else -> vm.rideWithWaylink(d)
        }
    }
    Page(bottom) {
        if (rides != null) PageHead("Ride", "Plan, ride, look back") { CircleBtn("sos", "Emergency SOS", { openSheet("sos") }, tint = c.red) }
        else PageHead("Route", "Turns on your bike")
        val arr = way.arrival
        androidx.compose.animation.AnimatedVisibility(arr != null, enter = androidx.compose.animation.fadeIn() + androidx.compose.animation.scaleIn(initialScale = 0.97f), exit = androidx.compose.animation.fadeOut() + androidx.compose.animation.shrinkVertically()) {
            val last = remember { mutableStateOf(arr) }
            if (arr != null) last.value = arr
            last.value?.let { Column { ArrivedCard(it, s, vm::closeArrival); Spacer(Modifier.height(16.dp)) } }
        }
        AttentionChip(s, live, openSheet)
        Spacer(Modifier.height(if (attentionOf(androidx.compose.ui.platform.LocalContext.current, s, live) == null) 0.dp else 12.dp))  // only under a chip
        // The plan card (r35 Ride 2): search (takes a pasted Maps link), saved places as chips, then Ride with Waylink.
        Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
            // A header band like every other card (Krishna, 12-19).
            app.waylink.ui.today.CardTitle("Plan a ride")
            Row(
                Modifier.fillMaxWidth().height(52.dp).clip(RoundedCornerShape(12.dp)).background(c.inkA(0.05f)).padding(start = 16.dp, end = 8.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                app.waylink.ui.today.Magnifier(c.ink3)
                Box(Modifier.weight(1f)) {
                    if (dest.isEmpty()) Txt("Search or paste a Maps link", T.body.copy(fontSize = 16.5.sp, fontWeight = FontWeight.Medium), c.ink3, maxLines = 1)
                    androidx.compose.foundation.text.BasicTextField(
                        dest, { x ->
                            dest = x.take(600)
                            if (pickFor != null && x.trim() != pickFor) { pickLat = null; pickLng = null; pickFor = null }
                        },
                        Modifier.fillMaxWidth().semantics { contentDescription = "Destination" },
                        singleLine = true,
                        textStyle = T.body.copy(fontSize = 16.5.sp, fontWeight = FontWeight.Medium, color = c.ink),
                        cursorBrush = androidx.compose.ui.graphics.SolidColor(c.accent),
                        keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(capitalization = KeyboardCapitalization.Words, imeAction = ImeAction.Go),
                        keyboardActions = androidx.compose.foundation.text.KeyboardActions(onGo = { rideWaylink() }),
                    )
                }
                // No Paste button: the field takes a pasted link (Krishna, 12-13: too many touch points).
                if (dest.isNotEmpty()) Box(Modifier.size(40.dp).pressable(label = "Clear", scale = 0.9f) { dest = ""; hits = emptyList() }, contentAlignment = Alignment.Center) { Ic("x", size = 23.dp, tint = c.ink2) }
            }
            // Saved places that match come first, then search results.
            val q = dest.trim()
            val mine = if (q.length >= 2 && !picked) s.places.filter { it.name.contains(q, true) || it.address.contains(q, true) }.take(3) else emptyList()
            if (mine.isNotEmpty() || hits.isNotEmpty()) {
                Column(Modifier.padding(top = 6.dp)) {
                    mine.forEachIndexed { i, p ->
                        if (i > 0) Hairline(36.dp)
                        ListRow(p.name, p.address.ifBlank { null }, icon = if (p.kind == "home") "home" else "pin", chevron = false, compact = true, onClick = {
                            dest = p.address.ifBlank { p.name }; hits = emptyList()
                            if (p.lat != null && p.lng != null) { pickLat = p.lat; pickLng = p.lng; pickFor = dest.trim() }
                        })
                    }
                    hits.forEachIndexed { i, h ->
                        if (i > 0 || mine.isNotEmpty()) Hairline(36.dp)
                        ListRow(h.title, h.detail.ifEmpty { null }, icon = "pin", chevron = false, compact = true, onClick = {
                            dest = h.label; pickLat = h.lat; pickLng = h.lng; pickFor = h.label; hits = emptyList()
                        })
                    }
                }
            } else if (searching) {
                Txt("Searching…", T.rowSub, c.ink3, Modifier.padding(top = 10.dp, start = 4.dp))
            } else if (empty != null && !picked && q.length >= 3) {
                Txt(empty!!, T.rowSub, c.ink3, Modifier.padding(top = 10.dp, start = 4.dp))
            }
            // Saved places as chips: tap to fill, hold to edit; + adds one.
            Row(Modifier.padding(top = 14.dp).fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                val order = mapOf("home" to 0, "work" to 1)
                s.places.sortedWith(compareBy<app.waylink.core.Place> { order[it.kind] ?: 2 }.thenByDescending { it.added }).forEach { p ->
                    Row(
                        Modifier.height(36.dp).clip(RoundedCornerShape(999.dp)).background(c.inkA(0.05f))
                            .combinedClickable(onLongClick = { openSheet("place-open:${p.id}") }, onClickLabel = p.name) {
                                dest = p.address.ifBlank { p.name }; hits = emptyList()
                                if (p.lat != null && p.lng != null) { pickLat = p.lat; pickLng = p.lng; pickFor = dest.trim() }
                            }.padding(horizontal = 12.dp),
                        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Ic(if (p.kind == "home") "home" else if (p.kind == "work") "flag" else "pin", size = 15.dp, tint = c.ink2)
                        Txt(p.name, T.rowSub.copy(fontSize = 13.5.sp, fontWeight = FontWeight(550)), c.ink2, maxLines = 1)
                    }
                }
                // The way to change, replace or delete a saved place (Krishna, 12-19): a quiet chip at the end.
                if (s.places.isNotEmpty()) Row(
                    Modifier.height(36.dp).clip(RoundedCornerShape(999.dp)).border(1.dp, c.inkA(0.10f), RoundedCornerShape(999.dp))
                        .pressable(label = "Edit saved places", scale = 0.95f) { openSheet("places") }.padding(horizontal = 12.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Ic("edit", size = 14.dp, tint = c.ink3)
                    Txt("Edit", T.rowSub.copy(fontSize = 13.5.sp, fontWeight = FontWeight(550)), c.ink3, maxLines = 1)
                }
                // Only with no places yet; after that, places are added from the link under Ride with Waylink or a place's sheet.
                if (s.places.isEmpty()) Row(
                    Modifier.height(36.dp).clip(RoundedCornerShape(999.dp)).background(c.inkA(0.05f))
                        .pressable(label = "Save a place", scale = 0.95f) { openSheet("place:new") }.padding(horizontal = 12.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Ic("plus", size = 15.dp, tint = c.ink2)
                    Txt("Save a place", T.rowSub.copy(fontSize = 13.5.sp, fontWeight = FontWeight(550)), c.ink2, maxLines = 1)
                }
            }
            // The ride buttons show once there's somewhere to go (Krishna, 12-13: too many touch points).
            androidx.compose.animation.AnimatedVisibility(dest.isNotBlank(), enter = androidx.compose.animation.fadeIn(), exit = androidx.compose.animation.fadeOut()) {
                Column(Modifier.padding(top = 14.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    // Waylink's own navigation is the main action; the maps app (its turns read from its notification) is the other way.
                    Btn(if (way.planning) "Finding your route…" else "Ride with Waylink", rideWaylink, Modifier.fillMaxWidth().alpha(if (way.planning) 0.6f else 1f), icon = "nav")
                    // Two quiet buttons in a row, edge to edge with the main one (Krishna, 12-13: loose links looked off).
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Btn(src.name, { openMaps() }, Modifier.weight(1f), kind = BtnKind.SOFT, icon = "map", small = true)
                        if (s.places.isNotEmpty()) Btn("Save place", { openSheet("place:new") }, Modifier.weight(1f), kind = BtnKind.SOFT, icon = "pin", small = true)
                    }
                }
            }
        }
        Spacer(Modifier.height(12.dp))
        rides?.invoke(this)

        // Turns on the bike: trying it at home (r35).
        var trying by androidx.compose.runtime.saveable.rememberSaveable { androidx.compose.runtime.mutableStateOf(false) }
        Spacer(Modifier.height(20.dp))
        ListCard(title = "Turns on the bike") {
            // The chevron turns down while the rehearsal is open (Krishna, 12-22).
            val turn by androidx.compose.animation.core.animateFloatAsState(if (trying) 90f else 0f, label = "rehearse")
            ListRow("Rehearse a route", icon = "route", chevron = false, compact = true, onClick = { trying = !trying }, trailing = {
                Spacer(Modifier.width(6.dp))
                Ic("chev", Modifier.graphicsLayer { rotationZ = turn }, size = 15.dp, tint = c.ink3)
            })
            Hairline()
            ListRow("Test one turn", icon = "turnRight", compact = true, onClick = { openSheet("turn-test") })
            Hairline()
            ListRow("How this works", icon = "info", compact = true, onClick = { openSheet("route-howto") })
        }
        androidx.compose.animation.AnimatedVisibility(trying, enter = androidx.compose.animation.expandVertically() + androidx.compose.animation.fadeIn(), exit = androidx.compose.animation.shrinkVertically() + androidx.compose.animation.fadeOut()) {
            Column {
                Spacer(Modifier.height(20.dp))
                Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
                    app.waylink.ui.today.CardTitle("Rehearse a route") { app.waylink.ui.today.HeadNote(null, icon = "info") { openSheet("help:rehearse") } }
                    Txt(Rehearsal.NAME, T.title.copy(fontSize = 22.sp, lineHeight = 28.sp), c.ink)
                    Spacer(Modifier.height(6.dp))
                    Txt("${f.num(Rehearsal.totalMeters / 1000, 1)} km · ${Rehearsal.STEPS.size} turns · NH 44", T.rowSub, c.ink3)
                    Spacer(Modifier.height(14.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Rehearsal.STEPS.forEach { st -> TurnArrow(Maneuvers.of(st.maneuver).glyph, Modifier.size(24.dp, 30.dp), faint = 0.25f, sw = 9f) }
                    }
                    Spacer(Modifier.height(14.dp))
                    Btn("Start rehearsal", vm::startRehearsal, Modifier.fillMaxWidth(), kind = BtnKind.ACCENT, icon = "play")
                }
            }
        }
        SectionGap()
        LiveTurnsCard(s, openSheet)
        if (s.settings.devFrames) FrameCard(live)
    }
}

/** Developer: the last Bluetooth message in hex, the arrow id and checksum in bold (web frameCard). */
@Composable
private fun FrameCard(live: Live) {
    val c = W.c
    val (name, b) = live.lastFrame ?: return
    SectionGap()
    SectionHead("Last Bluetooth message · ${b.size} bytes", right = { Txt(name, T.eyebrow, c.ink3) })
    Column(Modifier.fillMaxWidth().card(20.dp).padding(18.dp)) {
        val hex = app.waylink.core.Protocol.hex(b).split(' ')
        val text = androidx.compose.ui.text.buildAnnotatedString {
            hex.forEachIndexed { i, h ->
                if (i > 0) append(' ')
                if ((i == 1 && b.size == 48) || i == b.size - 1) withStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.Bold, color = c.ink)) { append(h) } else append(h)
            }
        }
        Txt(text, androidx.compose.ui.text.TextStyle(fontFamily = app.waylink.ui.theme.Mono, fontSize = 12.sp, lineHeight = 19.sp), c.ink2)
        app.waylink.ui.components.Hint(if (live.link == LinkState.CONNECTED) "${live.frameCount} frames sent this session." else "Not linked. Frames are built, not sent.")
    }
}

@Composable
private fun EnRoute(s: AppState, live: Live, n: Nav, vm: RouteActions, openSheet: (String) -> Unit, bottom: Dp, way: WayUi) {
    val c = W.c
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    val man = Maneuvers.of(n.maneuver)
    val (dv, du) = distText(n.stepMeters, f)
    val (tv, tu) = distText(n.totalMeters, f)
    val linked = live.link == LinkState.CONNECTED
    val ways = n.mode == "way"
    // Under 100 m the bike blinks the arrow; the phone does the same.
    val blink = n.stepMeters < 100 && !app.waylink.ui.theme.Motion.still
    val pulse = if (blink) {
        val tr = androidx.compose.animation.core.rememberInfiniteTransition(label = "blink")
        tr.animateFloat(1f, 0.25f, androidx.compose.animation.core.infiniteRepeatable(androidx.compose.animation.core.tween(450), androidx.compose.animation.core.RepeatMode.Reverse), label = "a").value
    } else 1f
    var now by remember { mutableStateOf(System.currentTimeMillis()) }
    androidx.compose.runtime.LaunchedEffect(Unit) { while (true) { kotlinx.coroutines.delay(15_000); now = System.currentTimeMillis() } }
    Page(bottom) {
        val srcName = app.waylink.core.NavSource.of(s.settings.navSource).name
        // Title row: what's running on the left, End on the right, always in reach.
        // Title, card text and the speed pills all start where the card's corner ends, 16 in (Krishna, 12-19).
        Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 6.dp, top = 7.dp, bottom = 24.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Txt("En route", T.title, c.ink, Modifier.semantics { heading() })
                Txt(when (n.mode) {
                    "rehearse" -> "Rehearsing a route"; "maps" -> "Following $srcName"
                    "way" -> if (way.via.isEmpty()) "Waylink navigation" else "Via ${way.via}"
                    else -> "Testing one turn"
                }, T.subtitle, c.ink3, maxLines = 1)
            }
            DevFlags.load(androidx.compose.ui.platform.LocalContext.current)
            if (ways && DevFlags.fakeRide) {
                // A fake ride along this route, to see the riding view without moving. Tap the speed to change it.
                if (way.demo) { Btn("${way.demoRate}×", vm::cycleDemoRate, kind = BtnKind.LINE, small = true); Spacer(Modifier.width(8.dp)) }
                Btn(if (way.demo) "Stop" else "Fake", vm::toggleDemo, kind = if (way.demo) BtnKind.ACCENT else BtnKind.LINE, icon = if (way.demo) "stop" else "play", small = true)
                Spacer(Modifier.width(8.dp))
            }
            // Waylink's own route asks first (Krishna, 12-13); following a maps app just stops reading it.
            // End lives in the bottom right corner while riding (Krishna, 12-21).
        }
        Column(Modifier.fillMaxWidth().card(20.dp).padding(horizontal = 16.dp, vertical = 22.dp)) {
            // The arrow takes the top-right corner; the bike status and the distance stack on the left.
            Row(verticalAlignment = Alignment.Top) {
                Column(Modifier.weight(1f)) {
                    val paused = live.navPaused && ways
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(7.dp).clip(CircleShape).background(if (paused) c.amber else if (linked) c.sage else c.ink4))
                        Spacer(Modifier.width(8.dp))
                        Txt(if (paused) "Paused · moves on when you do" else if (linked) "On the bike" else "Phone only · link the bike", T.rowSub.copy(fontWeight = FontWeight.Medium),
                            if (paused) c.amber else if (linked) c.sageInk else c.ink3, maxLines = 1)
                    }
                    Spacer(Modifier.height(10.dp))
                    Row(verticalAlignment = Alignment.Bottom) {
                        Txt(dv, T.big(76f).copy(fontFeatureSettings = "tnum"), c.ink, maxLines = 1)
                        Txt(" $du", Serif.copy(fontSize = 26.sp), c.ink2, Modifier.padding(bottom = 8.dp))
                    }
                }
                Spacer(Modifier.width(16.dp))
                TurnArrow(man.glyph, Modifier.size(84.dp, 104.dp).alpha(pulse), exit = n.exit)
            }
            TurnSay(n.say.ifEmpty { man.label }, n.maneuver, n.exit, T.body.copy(fontSize = 22.sp, lineHeight = 28.sp), Modifier.padding(top = 10.dp, bottom = 24.dp))
            DashedRule()
            // Close to a turn that needs care, what to do takes the place of the figures.
            val att = if (ways) ShortTurn.attention(n.maneuver, n.exit, ShortTurn.parts(n.say, n.maneuver, n.exit).name, n.stepMeters, n.say) else null
            androidx.compose.animation.AnimatedContent(att, label = "att", transitionSpec = {
                androidx.compose.animation.fadeIn(androidx.compose.animation.core.tween(220)) togetherWith androidx.compose.animation.fadeOut(androidx.compose.animation.core.tween(160))
            }) { a ->
                if (a != null) AttentionRow(a, done = n.maneuver == "DESTINATION_REACHED", modifier = Modifier.padding(top = 18.dp))
                else Row(Modifier.fillMaxWidth().padding(top = 22.dp)) {
                    EnStat("Arrive", tShort(n.eta), Modifier.weight(1f))
                    EnStat("Left", "$tv $tu", Modifier.weight(1f))
                    if (ways) EnStat("Time", minsText((n.eta - now) / 1000.0), Modifier.weight(1f))
                }
            }
            if (n.mode != "way" && n.mode != "single") Txt(
                if (s.settings.streetNames) "Bike shows turns, distance, arrival and street." else "Bike shows turns, distance and arrival.",
                T.row.copy(fontSize = 13.5.sp), c.ink3, Modifier.padding(top = 14.dp),
            )
        }
        Spacer(Modifier.height(16.dp))
        when (n.mode) {
            "rehearse" -> Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(1, 4, 16).forEach { x -> Chip("×$x", { vm.setNavSpeed(x) }, on = live.navSpeed == x) }
                }
                Chip("Next turn", vm::nextTurn, icon = "chev")
            }
            "maps" -> MapsFreshness(srcName, openSheet)
            "way" -> {}
            else -> Column(Modifier.fillMaxWidth().card(20.dp).padding(18.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Txt("Distance to turn", T.eyebrow, c.ink3, Modifier.weight(1f))
                    Txt("${f.num(Math.round(n.stepMeters).toDouble())} m", T.plate.copy(fontSize = 13.sp), c.ink2)
                }
                Spacer(Modifier.height(12.dp))
                Slider(n.stepMeters.toFloat() / 3000f, { vm.uiTick(it); vm.setNavDistance(Math.round(it * 300) * 10.0) }, "Distance to turn")
                Scale()
                Hint("Under 100 m, the bike blinks the arrow.")
            }
        }
        if (ways) {
            Spacer(Modifier.height(8.dp))
            // Next turns first; other routes wait behind a small chip in the heading.
            var showOthers by remember { mutableStateOf(false) }
            SectionHead("Next turns", right = {
                if (way.options.isNotEmpty()) Chip("${way.options.size} other route${if (way.options.size == 1) "" else "s"}", { showOthers = !showOthers }, icon = "route", on = showOthers)
            })
            androidx.compose.animation.AnimatedVisibility(showOthers && way.options.isNotEmpty(), enter = androidx.compose.animation.expandVertically() + androidx.compose.animation.fadeIn(), exit = androidx.compose.animation.shrinkVertically() + androidx.compose.animation.fadeOut()) {
                Column {
                    ListCard {
                        val leftMin = Math.round((n.eta - now) / 60000.0).toInt()
                        way.options.forEachIndexed { i, o ->
                            if (i > 0) Hairline(66.dp)
                            val diff = o.minutes - leftMin
                            ListRow(if (o.via.isEmpty()) "Another way" else "Via ${o.via}", "${f.num(o.km, 0)} km · ${if (diff > 0) "+$diff min" else if (diff < 0) "$diff min" else "same time"}", icon = "route",
                                onClick = { showOthers = false; vm.switchRoute(o.id) })
                        }
                    }
                    Spacer(Modifier.height(12.dp))
                }
            }
            TurnTimeline(way.steps, n.idx, n.stepMeters, f, way.places, n.eta, now)
            Spacer(Modifier.height(20.dp))
            Btn("End ride", { vm.endNav(); vm.toast("Navigation ended.") }, Modifier.fillMaxWidth(), kind = BtnKind.LINE, icon = "x")
        }
        if (n.mode == "rehearse") {
            SectionGap()
            SectionHead("Turns")
            ListCard {
                Rehearsal.STEPS.forEachIndexed { i, st ->
                    if (i > 0) Hairline(66.dp)
                    val done = i < n.idx
                    val cur = i == n.idx
                    Row(Modifier.fillMaxWidth().alpha(if (done) 0.45f else 1f).padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)).background(if (cur) c.accent.copy(alpha = 0.12f) else c.bg), contentAlignment = Alignment.Center) {
                            TurnArrow(Maneuvers.of(st.maneuver).glyph, Modifier.size(22.dp, 28.dp), exit = 0, faint = 0.25f, sw = 10f)
                        }
                        Spacer(Modifier.width(14.dp))
                        Column(Modifier.weight(1f)) {
                            Txt(st.say, T.body.copy(fontSize = 15.sp, fontWeight = if (cur) FontWeight.SemiBold else FontWeight.Normal), c.ink, maxLines = 2)
                            val (v, u) = distText(st.m, f)
                            Txt("$v $u", T.row, c.ink3)
                        }
                    }
                }
            }
        }
        if (s.settings.devFrames) FrameCard(live)
    }
}

/** A turn's words cut short for a glance: the lead in grey ("Exit 3 onto"), the road or place in full ink. TalkBack reads the whole sentence. */
@Composable
fun TurnSay(say: String, maneuver: String, exit: Int, style: androidx.compose.ui.text.TextStyle, modifier: Modifier = Modifier, maxLines: Int = 2) {
    val c = W.c
    val p = ShortTurn.parts(say, maneuver, exit)
    // The grey lead on its own line, the road under it a step bigger and bolder (Krishna, 12-13).
    Column(modifier.fillMaxWidth().semantics(mergeDescendants = true) { contentDescription = say.ifEmpty { p.plain } }, verticalArrangement = Arrangement.spacedBy(1.dp)) {
        if (p.name.isEmpty()) Txt(p.lead, style, c.ink, maxLines = maxLines)
        else {
            Txt(p.lead, style, c.ink3, maxLines = 1)
            Txt(p.name, style.copy(fontSize = (style.fontSize.value + 2).sp, lineHeight = if (style.lineHeight.isSp) (style.lineHeight.value + 2).sp else style.lineHeight, fontWeight = FontWeight.SemiBold), c.ink, maxLines = maxLines)
        }
    }
}

/** A dashed hairline, between the turn and its figures. */
@Composable
fun DashedRule(modifier: Modifier = Modifier) {
    val col = W.c.inkA(0.18f)
    androidx.compose.foundation.Canvas(modifier.fillMaxWidth().height(1.dp)) {
        drawLine(col, androidx.compose.ui.geometry.Offset(0f, 0.5f), androidx.compose.ui.geometry.Offset(size.width, 0.5f), 1.dp.toPx(),
            pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 5.dp.toPx())))
    }
}

/** One figure under the turn: a small grey label over a big value. */
@Composable
fun EnStat(k: String, v: String, modifier: Modifier = Modifier) {
    val c = W.c
    Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Txt(k, T.rowSub, c.ink3, maxLines = 1)
        Txt(v, T.big(22f).copy(fontFeatureSettings = "tnum"), c.ink, maxLines = 1)
    }
}

/** The guidance that replaces the arrival figures near a turn that needs care: amber, or green for the finish. */
@Composable
fun AttentionRow(a: ShortTurn.Parts, done: Boolean = false, big: Boolean = false, modifier: Modifier = Modifier) {
    val c = W.c
    val tint = if (done) c.sage else c.amber
    Row(
        modifier.fillMaxWidth().height(IntrinsicSize.Min).clip(RoundedCornerShape(16.dp)).background(tint.copy(alpha = 0.12f)).padding(12.dp)
            .semantics(mergeDescendants = true) {},
    ) {
        Box(Modifier.width(4.dp).fillMaxHeight().clip(RoundedCornerShape(2.dp)).background(tint))
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Txt(a.lead, T.big(if (big) 30f else 26f), if (done) c.sageInk else c.ink, maxLines = 1)
            if (a.name.isNotEmpty()) Txt(a.name, T.body.copy(fontSize = if (big) 18.sp else 16.sp, lineHeight = if (big) 23.sp else 21.sp), c.ink2, maxLines = 2)
        }
    }
}

/**
 * Every turn still ahead, grouped by the place it's in (the town on a long ride, the area within a city), so the route
 * reads as a few stops rather than one long list. The group you're in is open; tap the others to open them.
 * A passed turn slides up and out.
 */
@Composable
private fun TurnTimeline(steps: List<WayStep>, idx: Int, stepMeters: Double, f: Fmt, places: Map<Int, Pair<String, String>>, eta: Long, now: Long) {
    val c = W.c
    val open = remember { androidx.compose.runtime.mutableStateListOf<String>() }
    // Turns just passed stay a moment to animate out.
    var shownFrom by remember { mutableStateOf(idx) }
    androidx.compose.runtime.LaunchedEffect(idx) { if (idx < shownFrom) shownFrom = idx else { kotlinx.coroutines.delay(450); shownFrom = idx } }
    val from = minOf(shownFrom, idx)
    val ahead = steps.withIndex().filter { it.index > from }
    val base = steps.getOrNull(idx)?.at ?: 0.0
    fun away(st: WayStep) = maxOf(0.0, st.at - base + stepMeters)
    // A ride that stays in one town groups by area; otherwise by town.
    val towns = ahead.mapNotNull { places[it.index]?.first }.filter { it.isNotEmpty() }.toSet()
    val byArea = towns.size <= 1
    data class G(val name: String, val items: MutableList<IndexedValue<WayStep>>)
    val gs = ArrayList<G>()
    for (e in ahead) {
        val p = places[e.index]
        val name = (if (byArea) p?.second else p?.first)?.takeIf { it.isNotEmpty() } ?: gs.lastOrNull()?.name ?: "Ahead"
        if (gs.lastOrNull()?.name == name) gs.last().items += e else gs += G(name, mutableListOf(e))
    }
    Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp).animateContentSize(androidx.compose.animation.core.spring(stiffness = 300f))) {
        gs.forEachIndexed { gi, g ->
            androidx.compose.runtime.key(g.name + gi) {
                val isOpen = gi == 0 || g.name in open
                val live = g.items.filter { it.index > idx }
                val (fv, fu) = distText(away(g.items.first().value), f)
                val count = live.size.coerceAtLeast(1)
                val turnDeg by androidx.compose.animation.core.animateFloatAsState(if (isOpen) 90f else 0f, label = "g")
                Row(
                    Modifier.fillMaxWidth().then(if (gi > 0) Modifier.pressable(label = g.name) { if (g.name in open) open.remove(g.name) else open.add(g.name) } else Modifier)
                        .padding(top = if (gi == 0) 2.dp else 18.dp, bottom = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Txt(g.name, T.rowTitle.copy(fontSize = 16.sp), c.ink, maxLines = 1)
                        Txt(if (gi == 0) "Now · $count turn${if (count == 1) "" else "s"}" else "In $fv $fu · $count turn${if (count == 1) "" else "s"}", T.rowSub, c.ink3, maxLines = 1)
                    }
                    if (gi > 0) Ic("chev", size = 15.dp, tint = c.ink3, modifier = Modifier.graphicsLayer { rotationZ = turnDeg })
                }
                if (isOpen) g.items.forEachIndexed { k, e ->
                    androidx.compose.runtime.key(e.index) {
                        val passed = e.index <= idx
                        val vis = remember { androidx.compose.animation.core.MutableTransitionState(true) }
                        vis.targetState = !passed
                        androidx.compose.animation.AnimatedVisibility(vis,
                            exit = androidx.compose.animation.fadeOut(androidx.compose.animation.core.tween(300)) + androidx.compose.animation.shrinkVertically(androidx.compose.animation.core.tween(400)) +
                                androidx.compose.animation.slideOutVertically(androidx.compose.animation.core.tween(400)) { -it / 3 }) {
                            Column {
                                if (k > 0) Hairline(74.dp)
                                val (v, u) = distText(away(e.value), f)
                                if (e.value.maneuver == "DESTINATION_REACHED") DestinationItem(e.value, v, u, eta, now)
                                else Row(Modifier.fillMaxWidth().padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Box(Modifier.size(58.dp).clip(RoundedCornerShape(16.dp)).background(c.raised), contentAlignment = Alignment.Center) {
                                        TurnArrow(Maneuvers.of(e.value.maneuver).glyph, Modifier.size(34.dp, 42.dp), exit = e.value.exit, faint = 0.25f)
                                    }
                                    Spacer(Modifier.width(16.dp))
                                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                        Row(verticalAlignment = Alignment.Bottom) {
                                            Txt(v, T.big(22f).copy(fontFeatureSettings = "tnum"), c.ink, maxLines = 1)
                                            Txt(" $u", T.rowSub, c.ink3, Modifier.padding(bottom = 2.dp))
                                        }
                                        TurnSay(e.value.say, e.value.maneuver, e.value.exit, T.body.copy(fontSize = 16.sp, lineHeight = 22.sp))
                                    }
                                }
                            }
                        }
                    }
                }
                if (gi < gs.size - 1) Hairline(Modifier.padding(top = 6.dp))
            }
        }
        if (ahead.none { it.index > idx }) Txt("Nothing after this. You’re nearly there.", T.row, c.ink3)
    }
}

@Composable
private fun Hairline(modifier: Modifier) = Box(modifier.fillMaxWidth().height(1.dp).background(W.c.line))

/** The finish, in green: the place big, then how far, when, and how long from here. */
@Composable
private fun DestinationItem(st: WayStep, v: String, u: String, eta: Long, now: Long) {
    val c = W.c
    Column(
        Modifier.padding(top = 10.dp).fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(c.sage.copy(alpha = 0.10f))
            .border(1.dp, c.sage.copy(alpha = 0.35f), RoundedCornerShape(22.dp)).padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(68.dp).clip(RoundedCornerShape(18.dp)).background(c.sage.copy(alpha = 0.2f)), contentAlignment = Alignment.Center) {
                TurnArrow("destination", Modifier.size(40.dp, 50.dp), faint = 0.25f)
            }
            Spacer(Modifier.width(16.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Txt("Destination", T.rowSub.copy(fontWeight = FontWeight.SemiBold), c.sageInk, maxLines = 1)
                Txt(ShortTurn.parts(st.say, st.maneuver).name, T.rowTitle.copy(fontSize = 20.sp, lineHeight = 25.sp), c.ink, maxLines = 2)
            }
        }
        Row(Modifier.fillMaxWidth()) {
            EnStat("Arrive", tShort(eta), Modifier.weight(1f))
            EnStat("Distance", "$v $u", Modifier.weight(1f))
            EnStat("Time", minsText((eta - now) / 1000.0), Modifier.weight(1f))
        }
    }
}

/** After the finish: where you got to and how the ride went, until you close it. */
@Composable
private fun ArrivedCard(a: Arrival, s: AppState, onClose: () -> Unit) {
    val c = W.c
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    val (dv, du) = distText(a.meters, f)
    val avg = if (a.seconds > 30) a.meters / a.seconds * 3.6 else 0.0
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(c.sage.copy(alpha = 0.10f))
            .border(1.dp, c.sage.copy(alpha = 0.35f), RoundedCornerShape(24.dp)).padding(20.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        Row(verticalAlignment = Alignment.Top) {
            Box(Modifier.size(72.dp).clip(RoundedCornerShape(20.dp)).background(c.sage.copy(alpha = 0.2f)), contentAlignment = Alignment.Center) {
                TurnArrow("destination", Modifier.size(40.dp, 50.dp))
            }
            Spacer(Modifier.width(16.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Txt(if (a.demo) "Fake ride finished" else "You’ve arrived", T.rowSub.copy(fontWeight = FontWeight.SemiBold), c.sageInk, maxLines = 1)
                Txt(a.name, T.big(26f), c.ink, maxLines = 2)
                Txt("at ${tShort(a.at)}", T.row, c.ink3, maxLines = 1)
            }
            Box(Modifier.size(36.dp).clip(CircleShape).pressable(label = "Close", onClick = onClose), contentAlignment = Alignment.Center) { Ic("x", size = 16.dp, tint = c.ink3) }
        }
        Hairline()
        Row(Modifier.fillMaxWidth()) {
            EnStat("Ridden", "$dv $du", Modifier.weight(1f))
            EnStat("Ride time", minsText(a.seconds), Modifier.weight(1f))
            EnStat("Average", if (avg > 0) "${Math.round(avg)} km/h" else "–", Modifier.weight(1f))
        }
    }
}

/** While following a maps app: when its last turn card came, so a rider can tell at a glance that turns are flowing. */
@Composable
private fun MapsFreshness(srcName: String, openSheet: (String) -> Unit) {
    val c = W.c
    val last by app.waylink.data.NavFeed.lastAt.collectAsState()
    var now by remember { mutableStateOf(System.currentTimeMillis()) }
    androidx.compose.runtime.LaunchedEffect(Unit) { while (true) { now = System.currentTimeMillis(); kotlinx.coroutines.delay(1000) } }
    val ago = ((now - last) / 1000).coerceAtLeast(0)
    // Maps updates its card every few seconds while moving; a minute of nothing is worth a look.
    val stale = last > 0 && ago >= 60
    val agoText = when { last == 0L -> "waiting"; ago < 5 -> "just now"; ago < 60 -> "$ago s ago"; else -> "${ago / 60} min ago" }
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(if (stale) c.tintAmber else c.raised)
            .pressable(label = "Check live turns") { openSheet("navlog") }.padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(if (stale) c.amber else c.sage))
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Txt(if (stale) "No new turn from $srcName for ${ago / 60} min" else "Following $srcName · updated $agoText", T.row.copy(fontSize = 13.5.sp, fontWeight = FontWeight.Medium), c.ink, maxLines = 1)
            Txt(if (stale) "Is it still navigating? Tap to see what arrived." else "Change the route in $srcName. Tap to see each update.", T.rowSub, c.ink3, maxLines = 1)
        }
        Ic("chev", size = 15.dp, tint = c.ink3)
    }
}

@Composable
private fun Kv(k: String, v: String) {
    val c = W.c
    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
        Txt(k, T.row.copy(fontSize = 15.sp), c.ink3, Modifier.weight(1f))
        Txt(v, T.row.copy(fontSize = 15.sp, fontWeight = FontWeight.Medium), c.ink)
    }
}

/** .range-scale: a ruler (major ticks every sixth, minor every thirtieth) over 0 · 1.5 km · 3 km in 10 sp mono. */
@Composable
private fun Scale() {
    val c = W.c
    Box(Modifier.fillMaxWidth().padding(top = 2.dp)) {
        androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().height(10.dp)) {
            val minor = c.ink4; val major = c.ink3
            for (i in 0..30) { val x = (size.width - 1.dp.toPx()) * i / 30; drawRect(minor, androidx.compose.ui.geometry.Offset(x, 2.dp.toPx()), androidx.compose.ui.geometry.Size(1.dp.toPx(), 6.dp.toPx())) }
            for (i in 0..6) { val x = (size.width - 1.5.dp.toPx()) * i / 6; drawRect(major, androidx.compose.ui.geometry.Offset(x, 0f), androidx.compose.ui.geometry.Size(1.5.dp.toPx(), 10.dp.toPx())) }
        }
        Row(Modifier.fillMaxWidth().padding(top = 14.dp)) {
            val st = app.waylink.ui.theme.T.plate.copy(fontSize = 10.sp, letterSpacing = 0.sp, lineHeight = 14.sp)
            Txt("0", st, c.ink3)
            Spacer(Modifier.weight(1f))
            Txt("1.5 km", st, c.ink3)
            Spacer(Modifier.weight(1f))
            Txt("3 km", st, c.ink3)
        }
    }
}

/**
 * .range: a 6 dp track, ink up to the value and seg-off after it, under a 28 × 22 pill thumb (soft vertical
 * gradient, two grip lines, inset highlight, layered shadow) that swells to 1.1 × 1.14 while held. Drag or tap anywhere.
 */
@Composable
fun Slider(value: Float, onChange: (Float) -> Unit, label: String) {
    val c = W.c
    val cb by rememberUpdatedState(onChange)
    val v = value.coerceIn(0f, 1f)
    var held by remember { mutableStateOf(false) }
    val sx by androidx.compose.animation.core.animateFloatAsState(if (held) 1.1f else 1f, androidx.compose.animation.core.tween(200, easing = app.waylink.ui.theme.Spring), label = "thx")
    val sy by androidx.compose.animation.core.animateFloatAsState(if (held) 1.14f else 1f, androidx.compose.animation.core.tween(200, easing = app.waylink.ui.theme.Spring), label = "thy")
    val dark = c.dark
    BoxWithConstraints(
        Modifier.fillMaxWidth().height(32.dp)
            .semantics {
                contentDescription = label
                progressBarRangeInfo = ProgressBarRangeInfo(v, 0f..1f, 300)
                setProgress { cb(it.coerceIn(0f, 1f)); true }
            }
            .pointerInput(Unit) {
                detectTapGestures(onPress = { held = true; tryAwaitRelease(); held = false }) { cb(((it.x - 14.dp.toPx()) / (size.width - 28.dp.toPx())).coerceIn(0f, 1f)) }
            }
            .pointerInput(Unit) {
                detectHorizontalDragGestures(onDragStart = { held = true }, onDragEnd = { held = false }, onDragCancel = { held = false }) { ch, _ ->
                    cb(((ch.position.x - 14.dp.toPx()) / (size.width - 28.dp.toPx())).coerceIn(0f, 1f))
                }
            },
        contentAlignment = Alignment.CenterStart,
    ) {
        val w = maxWidth
        val fillTo = 14.dp + (w - 28.dp) * v
        Box(Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(3.dp)).background(c.segOff))
        Box(Modifier.width(fillTo).height(6.dp).clip(RoundedCornerShape(3.dp)).background(c.ink))
        Box(
            Modifier.offset(x = (w - 28.dp) * v).size(28.dp, 22.dp)
                .graphicsLayer { scaleX = sx; scaleY = sy }
                .shadow(4.dp, RoundedCornerShape(9.dp), ambientColor = Color.Black.copy(alpha = 0.3f), spotColor = Color.Black.copy(alpha = 0.3f))
                .clip(RoundedCornerShape(9.dp))
                .background(androidx.compose.ui.graphics.Brush.verticalGradient(
                    0f to Color.White, 0.55f to (if (dark) Color(0xFFEDEAE4) else Color(0xFFF7F5F1)), 1f to (if (dark) Color(0xFFD2CEC6) else Color(0xFFE4E0D9)),
                ))
                .border(0.5.dp, Color.Black.copy(alpha = 0.14f), RoundedCornerShape(9.dp))
                .drawBehind {
                    val px = size.width / 28f
                    val top = (size.height - 13 * px) / 2; val h = 13 * px
                    // the inset top highlight, then the two grips, each a dark line with a bright edge
                    drawRect(Color.White.copy(alpha = 0.9f), androidx.compose.ui.geometry.Offset(9 * px, 0f), androidx.compose.ui.geometry.Size(10 * px, px))
                    for (x0 in listOf(10f, 15.2f)) {
                        drawRect(Color.Black.copy(alpha = 0.34f), androidx.compose.ui.geometry.Offset(x0 * px, top), androidx.compose.ui.geometry.Size(2 * px, h))
                        drawRect(Color.White.copy(alpha = 0.95f), androidx.compose.ui.geometry.Offset((x0 + 2) * px, top), androidx.compose.ui.geometry.Size(0.8f * px, h))
                    }
                },
        )
    }
}

/** "turn-test": pick a turn, slide its distance, add a street, send it. */
fun routeSheet(key: String, s: AppState, live: Live, vm: AppViewModel, nav: SheetNav): SheetSpec? {
    if (key != "turn-test") return null
    return SheetSpec("Test one turn", "Route") {
        val c = W.c
        val f = Fmt(s.country.locale)
        val t = live.turn
        val sel = Maneuvers.of(t.maneuver)
        Maneuvers.GROUPS.forEach { (g, keys) ->
            Txt(g, T.rowTitle, c.ink, Modifier.padding(top = 20.dp, bottom = 8.dp))
            keys.map(Maneuvers::of).chunked(4).forEach { row ->
                Row(Modifier.fillMaxWidth().padding(bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    row.forEach { m ->
                        val on = m.key == sel.key
                        Column(
                            Modifier.weight(1f).clip(RoundedCornerShape(14.dp)).background(if (on) c.ink.copy(alpha = 0.08f) else c.raised)
                                .then(if (on) Modifier.background(c.accent.copy(alpha = 0.06f)) else Modifier)
                                .pressable(label = m.label) { vm.setTurn(t.copy(maneuver = m.key)) }.padding(vertical = 10.dp, horizontal = 4.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            TurnArrow(m.glyph, Modifier.size(28.dp, 34.dp), faint = 0.3f, sw = 9f)
                            Spacer(Modifier.height(6.dp))
                            Txt(m.label, T.rowSub.copy(fontSize = 11.5.sp, lineHeight = 14.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center, fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal), if (on) c.ink else c.ink2, maxLines = 2)
                        }
                    }
                    repeat(4 - row.size) { Spacer(Modifier.weight(1f)) }
                }
            }
        }
        Spacer(Modifier.height(20.dp))
        Column(Modifier.fillMaxWidth().card(20.dp, c.raised).padding(18.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Txt("Distance", T.eyebrow, c.ink3, Modifier.weight(1f))
                Txt("${f.num(t.m)} m", T.plate.copy(fontSize = 13.sp), c.ink2)
            }
            Spacer(Modifier.height(12.dp))
            Slider(t.m / 3000f, { vm.uiTick(it); vm.setTurn(t.copy(m = Math.round(it * 300) * 10)) }, "Distance")
            Scale()
            if (sel.glyph.startsWith("roundabout")) {
                Txt("Roundabout exit", T.eyebrow, c.ink3, Modifier.padding(top = 16.dp, bottom = 8.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    (1..7).forEach { e -> Chip("$e", { vm.setTurn(t.copy(exit = e)) }, on = t.exit == e) }
                }
            }
            FormField("Street · ${t.street.length}/31") {
                Input(t.street, { vm.setTurn(t.copy(street = it)) }, placeholder = "Outer Ring Road", label = "Street", caps = KeyboardCapitalization.Words, maxLength = 31)
            }
        }
        Spacer(Modifier.height(20.dp))
        Btn("Send to bike", { nav.close(); vm.sendTurn() }, Modifier.fillMaxWidth(), kind = BtnKind.ACCENT)
    }
}

/** The three steps behind "How this works" on the Route tab. */
@Composable
fun HowToSteps(srcName: String) {
    val c = W.c
    Column(Modifier.fillMaxWidth().card(20.dp).padding(horizontal = 20.dp, vertical = 18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        listOf(
            "Start navigation in $srcName," to " and turns go to your bike on their own.",
            "Rehearse a route" to " to preview turns on your bike.",
            "Test one turn" to " to check one arrow.",
        ).forEachIndexed { i, (b, rest) ->
            Row {
                Box(Modifier.padding(top = 1.dp).size(24.dp).clip(CircleShape).background(c.ink), contentAlignment = Alignment.Center) {
                    Txt("${i + 1}", T.chip.copy(fontSize = 12.5.sp, lineHeight = 12.5.sp), c.bg)
                }
                Spacer(Modifier.width(12.dp))
                Txt(androidx.compose.ui.text.buildAnnotatedString {
                    pushStyle(androidx.compose.ui.text.SpanStyle(fontWeight = FontWeight.SemiBold, color = c.ink)); append(b); pop()
                    append(rest)
                }, T.row.copy(fontSize = 15.sp, lineHeight = 22.5.sp), c.ink2)
            }
        }
    }
}
