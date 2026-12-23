package app.waylink.ui.route

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import app.waylink.core.AppState
import app.waylink.core.NavSource
import app.waylink.core.Place
import app.waylink.core.Platform
import app.waylink.core.SpeedAlert
import app.waylink.data.AppViewModel
import app.waylink.data.BikeLink
import app.waylink.data.Live
import app.waylink.data.NavApps
import app.waylink.data.NavFeed
import app.waylink.ui.components.Btn
import app.waylink.ui.components.BtnKind
import app.waylink.ui.components.Chip
import app.waylink.ui.components.FormField
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.Hint
import app.waylink.ui.components.Ic
import app.waylink.ui.components.IconTile
import app.waylink.ui.components.Input
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.ListRow
import app.waylink.ui.components.Txt
import app.waylink.ui.components.card
import app.waylink.ui.components.pressable
import app.waylink.ui.logbook.SheetNav
import app.waylink.ui.logbook.SheetSpec
import app.waylink.ui.shell.ExtraHost
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W

/**
 * Live turns, saved places, the speed alert and the permissions hub. Every part asks [Platform.caps] first, so an
 * iPhone build hides what iOS can't do (reading another app's turns) instead of showing a dead switch.
 */

/** Ticks each time the app comes back to the front, so states that change in Android settings are read again. */
@Composable
fun rememberResumeTick(): Int {
    var tick by remember { mutableIntStateOf(0) }
    val owner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    DisposableEffect(owner) {
        val o = LifecycleEventObserver { _, e -> if (e == Lifecycle.Event.ON_RESUME) tick++ }
        owner.lifecycle.addObserver(o)
        onDispose { owner.lifecycle.removeObserver(o) }
    }
    return tick
}

/** One thing Waylink may need Android to allow. [required] ones count as "needed"; the rest are suggestions. */
data class Perm(val key: String, val title: String, val why: String, val icon: String, val ok: Boolean, val required: Boolean)

object Perms {
    private fun granted(ctx: Context, p: String) = ContextCompat.checkSelfPermission(ctx, p) == PackageManager.PERMISSION_GRANTED

    fun list(ctx: Context, s: AppState): List<Perm> = buildList {
        val loc = granted(ctx, android.Manifest.permission.ACCESS_FINE_LOCATION) || granted(ctx, android.Manifest.permission.ACCESS_COARSE_LOCATION)
        add(Perm("location", "Location", "Rides, parking and local weather", "pin", loc, true))
        if (Platform.caps.bluetooth) add(Perm("nearby", "Nearby devices", "Finds your bike over Bluetooth", "bt", BikeLink.hasPermissions(ctx), true))
        if (Platform.caps.readNavApps) {
            val src = NavSource.of(s.settings.navSource)
            add(Perm("navaccess", "Notification access", if (src.readsNotifications) "Turns from ${src.name} and caller names" else "Caller and WhatsApp names for your bike", "nav", NavFeed.allowed(ctx), src.readsNotifications || s.settings.alerts.let { it.calls || it.waCalls || it.waMsgs }))
        }
        if (android.os.Build.VERSION.SDK_INT >= 33) add(Perm("notify", "Notifications", "Reminds you when service, papers or fuel are due", "bell", app.waylink.data.Reminders.allowed(ctx), s.settings.reminders))
        val pm = ctx.getSystemService(Context.POWER_SERVICE) as? PowerManager
        add(Perm("battery", "Battery unrestricted", "Keeps the bike linked while the screen is off", "battery", pm?.isIgnoringBatteryOptimizations(ctx.packageName) ?: true, false))
    }

    fun needed(ctx: Context, s: AppState) = list(ctx, s).count { it.required && !it.ok }

    fun openAppSettings(ctx: Context) {
        runCatching { ctx.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", ctx.packageName, null)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
    }

    /**
     * True when Android 13+ will block notification access with "restricted setting": the app came from a file
     * (the preview APK), not from Play. The rider then has to allow it once from App info.
     */
    fun restricted(ctx: Context): Boolean {
        if (android.os.Build.VERSION.SDK_INT < 33) return false
        val from = runCatching { ctx.packageManager.getInstallSourceInfo(ctx.packageName).installingPackageName }.getOrNull()
        return from != "com.android.vending"
    }

    fun openBattery(ctx: Context) {
        val ok = runCatching { ctx.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }.isSuccess
        if (!ok) openAppSettings(ctx)
    }
}

/** "nav-source", "place:<id|new>", "speed", "perms", "navaccess". */
fun navSheet(key: String, s: AppState, live: Live, vm: AppViewModel, nav: SheetNav, host: ExtraHost): SheetSpec? {
    val arg = key.substringAfter(':', "")
    return when (key.substringBefore(':')) {
        "nav-source" -> SheetSpec("Live turns from", null) { SourceBody(s, vm, nav) }
        "place" -> {
            val p = s.places.firstOrNull { it.id == arg }
            if (arg != "new" && p == null) return null
            SheetSpec(if (p == null) "New place" else p.name, "Saved places", SheetSpec.LIST) { PlaceBody(s, p, vm, nav, host) }
        }
        // Every saved place in one list: tap one to change or delete it (Krishna, 12-19: no way to fix a wrong Home).
        "places" -> SheetSpec("Saved places", app.waylink.core.plural(s.places.size, "place", "places")) { PlacesListBody(s, nav) }
        "place-delete" -> {
            val p = s.places.firstOrNull { it.id == arg } ?: return null
            SheetSpec("Delete ${p.name}?", "Saved places") {
                Spacer(Modifier.height(12.dp))
                Txt("It goes from your saved places. Rides you took there stay.", T.sheetLead, W.c.ink2, Modifier.padding(horizontal = 16.dp))
                Spacer(Modifier.height(24.dp))
                Btn("Delete place", { vm.deletePlace(p.id); nav.backTo("places") }, Modifier.fillMaxWidth(), kind = BtnKind.DANGER)
                Spacer(Modifier.height(8.dp))
                Btn("Keep it", nav::back, Modifier.fillMaxWidth(), kind = BtnKind.SOFT)
            }
        }
        "place-open" -> {
            val p = s.places.firstOrNull { it.id == arg } ?: return null
            SheetSpec(p.name, "Saved places") { PlaceOpenBody(s, p, vm, nav) }
        }
        "speed" -> SheetSpec("Speed alert", "Riding") { SpeedBody(s, vm) }
        "autoreply" -> SheetSpec("Auto-reply", "Riding") { AutoReplyBody(s, vm, nav) }
        "crash" -> SheetSpec("Crash detection", "Riding") { CrashBody(s, vm, nav, host) }
        "perms" -> SheetSpec("Permissions", null) { PermsBody(s, nav) }
        "navaccess" -> SheetSpec("Notification access", null) { NavAccessBody(s) }
        "navlog" -> SheetSpec("Check live turns", "Live turns") { NavLogBody(s, vm, nav) }
        "handlebar" -> SheetSpec("Handlebar button", null) { HandlebarBody(s.model) }
        // From the Open button (open the app after choosing) or from Settings ("wa-pick:set", only save).
        "wa-pick" -> SheetSpec("Open which WhatsApp?", "Alerts") { WaPickBody(s, vm, nav, thenOpen = arg != "set") }
        "route-howto" -> SheetSpec("How this works", "Route") {
            val src = NavSource.of(s.settings.navSource).let { if (it.readsNotifications) it else NavSource.of("gmaps") }
            Spacer(Modifier.height(20.dp))
            HowToSteps(src.name)
            Spacer(Modifier.height(20.dp))
            Txt("On your bike", T.eyebrow, W.c.ink3, Modifier.padding(start = 16.dp, bottom = 8.dp))
            ClusterSample("turn", street = s.settings.streetNames)
            Hint("A sample. The exact look differs by model.")
        }
        "cluster" -> SheetSpec("On your bike", "Sample display") {
            // The Street names switch lives here, beside the sample it changes.
            ClusterSheetBody(arg.ifEmpty { "all" }, s.settings.streetNames) { vm.toggleSetting("streetNames") }
        }
        "nearby" -> {
            val k = app.waylink.data.Nearby.Kind.of(arg) ?: return null
            SheetSpec("${k.title} nearby", "Nearest first", SheetSpec.LIST) { NearbyBody(k, s, live, vm, host) }
        }
        else -> null
    }
}

@Composable
private fun SourceBody(s: AppState, vm: AppViewModel, nav: SheetNav) {
    val c = W.c
    val ctx = LocalContext.current
    val tick = rememberResumeTick()
    val cur = NavSource.of(s.settings.navSource)
    val allowed = remember(tick) { NavFeed.allowed(ctx) }
    Spacer(Modifier.height(8.dp))
    Txt("Waylink reads your maps app’s turn card and sends it to your bike. Nothing is stored.", T.sheetLead.copy(fontSize = 14.sp, lineHeight = 21.sp), c.ink2, Modifier.padding(horizontal = 16.dp))
    Spacer(Modifier.height(18.dp))
    ListCard(flat = true) {
        NavSource.available().forEachIndexed { i, src ->
            if (i > 0) Hairline(66.dp)
            val have = src.packages.isEmpty() || remember(tick, src.key) { NavApps.installed(ctx, src) }
            ListRow(
                src.name, if (have) src.note else "Not on this phone", icon = navIcon(src),
                chevron = false, onClick = { vm.setNavSource(src.key) }, compact = true,
                trailing = { if (src.key == cur.key) Ic("check", size = 20.dp, tint = c.accent) },
            )
        }
    }
    if (cur.readsNotifications) {
        Spacer(Modifier.height(18.dp))
        if (allowed) {
            StatusLine(true, "Notification access is on. Start navigating in ${cur.name}.")
            Spacer(Modifier.height(14.dp))
            Btn("Check live turns", { nav.open("navlog") }, Modifier.fillMaxWidth(), kind = BtnKind.LINE, icon = "nav", small = true)
        } else {
            StatusLine(false, "Waylink needs notification access to read ${cur.name}.")
            Spacer(Modifier.height(14.dp))
            Btn("Allow notification access", { nav.open("navaccess") }, Modifier.fillMaxWidth(), icon = "bell")
        }
    }
}

/** Asked once when both WhatsApps are on the phone; Settings → Phone → "WhatsApp opens" changes it later. */
@Composable
private fun WaPickBody(s: AppState, vm: AppViewModel, nav: SheetNav, thenOpen: Boolean) {
    val c = W.c
    val ctx = LocalContext.current
    val cur = s.settings.waApp
    Spacer(Modifier.height(8.dp))
    Txt("Which WhatsApp should Waylink open? You can change it later in Settings.", T.sheetLead.copy(fontSize = 14.sp, lineHeight = 21.sp), c.ink2, Modifier.padding(horizontal = 16.dp))
    Spacer(Modifier.height(18.dp))
    ListCard(flat = true) {
        listOf(
            Triple("personal", "WhatsApp", "Your regular chats"),
            Triple("business", "WhatsApp Business", "Your business account"),
        ).forEachIndexed { i, (key, name, note) ->
            if (i > 0) Hairline(66.dp)
            ListRow(
                name, note, icon = "chat", chevron = false, compact = true,
                onClick = {
                    vm.setWaApp(key)
                    nav.close()
                    if (thenOpen) app.waylink.data.WhatsApps.open(ctx, key)
                },
                trailing = { if (key == cur) Ic("check", size = 20.dp, tint = c.accent) },
            )
        }
    }
}

/**
 * Every turn card that reached Waylink this session, newest first, and what was read from each. Shows at a glance
 * whether the maps app's updates arrive (a new row every few seconds while moving) and whether they read right.
 */
@Composable
private fun NavLogBody(s: AppState, vm: AppViewModel, nav: SheetNav) {
    val c = W.c
    val ctx = LocalContext.current
    val tick = rememberResumeTick()
    val src = NavSource.of(s.settings.navSource)
    val allowed = remember(tick) { NavFeed.allowed(ctx) }
    val connected by NavFeed.connected.collectAsState()
    val log by NavFeed.log.collectAsState()
    val count by NavFeed.received.collectAsState()
    Spacer(Modifier.height(8.dp))
    Txt("While ${src.name} navigates, cards arrive every few seconds. Nothing is saved.", T.sheetLead.copy(fontSize = 14.sp, lineHeight = 21.sp), c.ink2, Modifier.padding(horizontal = 16.dp))
    Spacer(Modifier.height(16.dp))
    when {
        !allowed -> {
            StatusLine(false, "Notification access is off, so nothing can arrive.")
            Spacer(Modifier.height(14.dp))
            Btn("Allow notification access", { nav.open("navaccess") }, Modifier.fillMaxWidth(), icon = "bell")
        }
        !connected -> StatusLine(false, "Access is on, but the reader hasn’t started. Turn access off and on.")
        count == 0 -> StatusLine(false, "Ready. Start navigating in ${src.name}.")
        else -> StatusLine(true, "$count ${if (count == 1) "card" else "cards"} received this session.")
    }
    if (log.isNotEmpty()) {
        Spacer(Modifier.height(18.dp))
        ListCard(flat = true) {
            log.forEachIndexed { i, e ->
                if (i > 0) Hairline()
                Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Txt(java.text.DateFormat.getTimeInstance(java.text.DateFormat.MEDIUM).format(java.util.Date(e.at)), T.plate.copy(fontSize = 11.5.sp), c.ink3, Modifier.weight(1f))
                        Txt(e.app, T.rowSub.copy(fontSize = 12.sp), c.ink3)
                    }
                    Spacer(Modifier.height(4.dp))
                    Txt(e.read ?: "Not a turn, skipped", T.row.copy(fontSize = 14.sp, fontWeight = FontWeight.Medium), if (e.read == null) c.ink3 else c.ink, maxLines = 2)
                    Txt(e.fields.joinToString("  ·  "), T.rowSub.copy(fontSize = 12.sp, lineHeight = 17.sp), c.ink3, maxLines = 4)
                }
            }
        }
        Spacer(Modifier.height(14.dp))
        Btn("Copy for support", {
            val text = log.joinToString("\n") { e -> "${java.text.DateFormat.getTimeInstance(java.text.DateFormat.MEDIUM).format(java.util.Date(e.at))} ${e.app}: ${e.fields.joinToString(" | ")} => ${e.read ?: "skipped"}" }
            val cm = ctx.getSystemService(android.content.ClipboardManager::class.java)
            cm?.setPrimaryClip(android.content.ClipData.newPlainText("Waylink live turns", text))
            vm.toast("Copied.")
        }, Modifier.fillMaxWidth(), kind = BtnKind.LINE, icon = "copy", small = true)
    }
}

@Composable
internal fun StatusLine(ok: Boolean, text: String) {
    val c = W.c
    Row(verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(8.dp).clip(CircleShape).background(if (ok) c.sage else c.amber))
        Spacer(Modifier.width(10.dp))
        Txt(text, T.row.copy(fontSize = 13.sp, lineHeight = 19.sp), c.ink2)
    }
}

@Composable
private fun PlaceBody(s: AppState, p: Place?, vm: AppViewModel, nav: SheetNav, host: ExtraHost) {
    val c = W.c
    val ctx = LocalContext.current
    val key = p?.id ?: "new"
    var name by rememberSaveable(key) { mutableStateOf(p?.name ?: "") }
    var kind by rememberSaveable(key) { mutableStateOf(p?.kind ?: "pin") }
    var label by rememberSaveable(key) { mutableStateOf(p?.label ?: "") }
    var address by rememberSaveable(key) { mutableStateOf(p?.address ?: "") }
    var lat by rememberSaveable(key) { mutableStateOf(p?.lat) }
    var lng by rememberSaveable(key) { mutableStateOf(p?.lng) }
    // The address text the saved spot belongs to; typing something else lets go of it.
    var spotFor by rememberSaveable(key) { mutableStateOf(if (p?.lat != null) p.address else null) }
    var busy by remember { mutableStateOf(false) }
    var hits by remember { mutableStateOf<List<app.waylink.data.PlaceSearch.Hit>>(emptyList()) }
    var searching by remember { mutableStateOf(false) }
    // The last search found nothing (or couldn't reach anything): say so instead of showing a blank.
    var empty by remember { mutableStateOf<String?>(null) }
    androidx.compose.runtime.LaunchedEffect(busy) { if (busy) { kotlinx.coroutines.delay(20_000); busy = false } }
    // Suggestions while typing: a short pause first, so a search goes out per word, not per letter.
    androidx.compose.runtime.LaunchedEffect(address) {
        val q = address.trim()
        if (q.length < 3 || q == spotFor) { hits = emptyList(); searching = false; empty = null; return@LaunchedEffect }
        kotlinx.coroutines.delay(450)
        searching = true
        // A pasted Maps link or coordinates: that exact spot, no search.
        if (app.waylink.core.GeoLink.isLink(q) || app.waylink.core.GeoLink.parse(q) != null) {
            hits = emptyList()
            val spot = app.waylink.data.PlaceSearch.spotFrom(q)
            if (spot != null) {
                lat = spot.first; lng = spot.second
                if (app.waylink.core.GeoLink.isLink(q)) address = "%.5f, %.5f".format(java.util.Locale.ROOT, spot.first, spot.second)
                spotFor = address.trim(); empty = null
            } else empty = if (app.waylink.core.GeoLink.isLink(q)) "Saved as a link. Navigate opens it in Google Maps." else null
            searching = false
            return@LaunchedEffect
        }
        val near = s.profile.weatherAt
        val r = app.waylink.data.PlaceSearch.search(ctx, q, near?.lat ?: s.vehicle.parking?.lat, near?.lon ?: s.vehicle.parking?.lng)
        hits = r.hits
        empty = when { r.hits.isNotEmpty() -> null; r.failed -> "Can’t search right now. Check your connection."; else -> "No matches. Try a nearby landmark or area." }
        searching = false
    }

    FormField("Name") { Input(name, { name = it }, placeholder = "Chai stop", label = "Name", caps = KeyboardCapitalization.Words, maxLength = 30) }
    FormField("Kind") {
        // Pills hug their words; Other opens a box for the rider's own kind.
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("home" to "Home", "work" to "Work", "pin" to "Other").forEach { (k, t) ->
                Chip(t, {
                    kind = k
                    if (name.isBlank() || name == "Home" || name == "Work") name = if (k == "pin") "" else t
                }, on = kind == k)
            }
        }
        val old = if (kind == "pin") null else s.places.firstOrNull { it.kind == kind && it.id != p?.id }
        if (old != null) {
            val where = if (old.address.isBlank() || app.waylink.core.GeoLink.isLink(old.address)) "" else ": " + old.address.take(40)
            Txt("Replaces your saved ${if (kind == "home") "Home" else "Work"}$where.", T.row.copy(fontSize = 13.5.sp, lineHeight = 20.sp), c.ink3,
                Modifier.padding(start = 16.dp, end = 16.dp, top = 10.dp), maxLines = 2)
        }
        androidx.compose.animation.AnimatedVisibility(kind == "pin", enter = androidx.compose.animation.expandVertically() + androidx.compose.animation.fadeIn(), exit = androidx.compose.animation.shrinkVertically() + androidx.compose.animation.fadeOut()) {
            Column {
                Spacer(Modifier.height(10.dp))
                Input(label, { label = it }, placeholder = "Cafe, garage, friend’s place", label = "Kind of place", caps = KeyboardCapitalization.Sentences, maxLength = 20)
            }
        }
    }
    FormField("Address") {
        Input(address, { x ->
            address = x
            if (spotFor != null && x.trim() != spotFor) { lat = null; lng = null; spotFor = null }
        }, placeholder = "Search, or paste a Maps link", label = "Address", caps = KeyboardCapitalization.Words, maxLength = 600)
    }
    if (hits.isNotEmpty()) {
        Spacer(Modifier.height(8.dp))
        ListCard(flat = true) {
            hits.forEachIndexed { i, h ->
                if (i > 0) Hairline(66.dp)
                ListRow(h.title, h.detail.ifEmpty { null }, icon = "pin", chevron = false, onClick = {
                    address = h.label; lat = h.lat; lng = h.lng; spotFor = h.label; hits = emptyList()
                    if (name.isBlank()) name = h.title.take(30)
                })
            }
        }
    } else if (searching) {
        Txt("Searching…", T.rowSub, c.ink3, Modifier.padding(top = 8.dp, start = 4.dp))
    } else if (empty != null && address.trim() != spotFor) {
        Txt(empty!!, T.rowSub, c.ink3, Modifier.padding(top = 8.dp, start = 4.dp))
    }
    Spacer(Modifier.height(12.dp))
    val pinned = lat != null && lng != null
    if (pinned) {
        Row(Modifier.fillMaxWidth().card(16.dp).padding(horizontal = 14.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Ic("check", size = 18.dp, tint = c.sageInk)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Txt("Exact spot saved", T.rowTitle.copy(fontSize = 14.sp), c.ink)
                Txt("%.5f, %.5f".format(java.util.Locale.ROOT, lat, lng), T.plate.copy(fontSize = 11.5.sp), c.ink3)
            }
            Txt("Clear", T.link, c.ink2, Modifier.pressable(label = "Clear exact spot") { lat = null; lng = null; spotFor = null })
        }
    } else {
        Btn(if (busy) "Finding you…" else "Use my current location", {
            if (!busy) host.withLocation {
                busy = true
                vm.placeHere { la, ln, label ->
                    busy = false; lat = la; lng = ln
                    if (address.isBlank() && label.isNotBlank()) address = label
                    spotFor = address.trim()
                }
            }
        }, Modifier.fillMaxWidth(), kind = BtnKind.LINE, icon = "pin")
    }
    Hint(if (pinned) "Navigation goes straight to this spot." else "Pick a suggestion, paste a Maps link or coordinates, or use your location.")
    Spacer(Modifier.height(24.dp))
    Btn("Save", {
        val err = vm.savePlace(p?.id, name, kind, address, lat, lng, label)
        if (err != null) vm.toast(err) else nav.backTo("places")
    }, Modifier.fillMaxWidth())
    if (p != null) {
        Spacer(Modifier.height(8.dp))
        Btn("Delete place", { nav.open("place-delete:${p.id}") }, Modifier.fillMaxWidth(), kind = BtnKind.DANGER) // asks first
    }
}

@Composable
private fun SpeedBody(s: AppState, vm: AppViewModel) {
    val c = W.c
    val limit = s.settings.speedAlert
    Spacer(Modifier.height(8.dp))
    Txt("Buzzes when you go over it on a ride.", T.sheetLead, c.ink2, Modifier.padding(horizontal = 16.dp))
    Spacer(Modifier.height(20.dp))
    Row(Modifier.fillMaxWidth().card(20.dp).padding(horizontal = 14.dp, vertical = 16.dp), verticalAlignment = Alignment.CenterVertically) {
        Step(false, "Lower", enabled = limit > 0) { vm.setSpeedAlert(if (limit <= 30) 0 else limit - 5) }
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
            Txt(if (limit == 0) "Off" else "$limit", T.big(40f), c.ink, maxLines = 1)
            Txt(if (limit == 0) "No alert" else "km/h", T.rowSub, c.ink3)
        }
        Step(true, "Higher", enabled = limit < 200) { vm.setSpeedAlert(if (limit == 0) 60 else limit + 5) }
    }
    Spacer(Modifier.height(14.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        SpeedAlert.PRESETS.forEach { k -> Chip(if (k == 0) "Off" else "$k", { vm.setSpeedAlert(k) }, Modifier.weight(1f), on = limit == k) }
    }
}

@Composable
private fun Step(plus: Boolean, label: String, enabled: Boolean, onClick: () -> Unit) {
    val c = W.c
    Box(
        Modifier.size(48.dp).clip(CircleShape).background(c.raised).pressable(enabled = enabled, label = label, scale = 0.9f, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        val tint = if (enabled) c.ink else c.ink4
        if (plus) Ic("plus", size = 18.dp, tint = tint)
        else Box(Modifier.size(14.dp, 2.dp).clip(RoundedCornerShape(1.dp)).background(tint))
    }
}

@Composable
private fun PermsBody(s: AppState, nav: SheetNav) {
    val c = W.c
    val ctx = LocalContext.current
    val tick = rememberResumeTick()
    var asked by rememberSaveable { mutableStateOf(setOf<String>()) }
    var after by remember { mutableIntStateOf(0) }
    val perms = remember(tick, after, s.settings.navSource) { Perms.list(ctx, s) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { after++ }
    Spacer(Modifier.height(8.dp))
    ListCard(flat = true) {
        perms.forEachIndexed { i, p ->
            if (i > 0) Hairline(66.dp)
            val toggle: () -> Unit = {
                when {
                    // Android only lets an app ask; turning one off happens in its settings.
                    p.ok -> if (p.key == "navaccess") NavFeed.openAccess(ctx) else if (p.key == "battery") Perms.openBattery(ctx) else Perms.openAppSettings(ctx)
                    p.key == "navaccess" -> nav.open("navaccess")
                    p.key == "battery" -> Perms.openBattery(ctx)
                    // Android stops showing its prompt after a refusal; the second tap goes to settings.
                    p.key in asked -> Perms.openAppSettings(ctx)
                    else -> {
                        asked = asked + p.key
                        launcher.launch(when (p.key) {
                            "location" -> arrayOf(android.Manifest.permission.ACCESS_FINE_LOCATION, android.Manifest.permission.ACCESS_COARSE_LOCATION)
                            "notify" -> arrayOf(android.Manifest.permission.POST_NOTIFICATIONS)
                            else -> BikeLink.PERMISSIONS
                        })
                    }
                }
            }
            ListRow(p.title, p.why, icon = p.icon, chevron = false, compact = true, trailing = { app.waylink.ui.components.Switch(p.ok, p.title, toggle) })
        }
    }
}

/**
 * Before sending the rider to Android's notification access screen: what Waylink reads and why, that Android's
 * warning is shown for every app that reads notifications, and (preview APK on Android 13+) how to get past the
 * "restricted setting" block, which greys out the switch until it's allowed from App info.
 */
@Composable
private fun NavAccessBody(s: AppState) {
    val c = W.c
    val ctx = LocalContext.current
    val tick = rememberResumeTick()
    val allowed = remember(tick) { NavFeed.allowed(ctx) }
    val src = NavSource.of(s.settings.navSource).let { if (it.readsNotifications) it else NavSource.of("gmaps") }
    val restricted = remember { Perms.restricted(ctx) }
    Spacer(Modifier.height(8.dp))
    Txt("Waylink reads only ${src.name}’s turns and caller names, never messages. Android shows this warning for all such apps.",
        T.sheetLead.copy(fontSize = 15.sp, lineHeight = 22.sp), c.ink2, Modifier.padding(horizontal = 16.dp))
    Spacer(Modifier.height(18.dp))
    if (allowed) StatusLine(true, "Notification access is on.")
    else {
        val steps = buildList {
            if (restricted) {
                add("Open App info below, tap ⋮, then Allow restricted settings.")
                add("Come back and tap Turn on access.")
            }
            add("Find Waylink and switch on access.")
            add("Come back here. It shows as on.")
        }
        steps.forEachIndexed { i, t ->
            Row(Modifier.padding(bottom = 10.dp), verticalAlignment = Alignment.Top) {
                Box(Modifier.size(22.dp).clip(CircleShape).background(c.inkA(0.07f)), contentAlignment = Alignment.Center) {
                    Txt("${i + 1}", T.rowSub.copy(fontSize = 12.sp, fontWeight = FontWeight.SemiBold), c.ink2)
                }
                Spacer(Modifier.width(10.dp))
                Txt(t, T.row.copy(lineHeight = 20.sp), c.ink2)
            }
        }
        Spacer(Modifier.height(8.dp))
        if (restricted) {
            Btn("Open App info", { Perms.openAppSettings(ctx) }, Modifier.fillMaxWidth(), kind = BtnKind.LINE, icon = "settings")
            Spacer(Modifier.height(8.dp))
        }
        Btn("Turn on access", { NavFeed.openAccess(ctx) }, Modifier.fillMaxWidth(), icon = "bell")
    }
}

@Composable
private fun PermPill(p: Perm) {
    val c = W.c
    val (t, fg, bg) = when {
        p.ok -> Triple("Allowed", c.sageInk, c.tintSage)
        p.required -> Triple("Needed", c.red, c.tintRed)
        else -> Triple("Suggested", c.ink3, c.raised)
    }
    Txt(t, T.rowSub.copy(fontSize = 12.sp), fg, Modifier.clip(RoundedCornerShape(999.dp)).background(bg).padding(horizontal = 9.dp, vertical = 3.dp))
}

/** The Route tab's live-turns card: which app, and whether it's ready. Android only. */
@Composable
fun LiveTurnsCard(s: AppState, openSheet: (String) -> Unit) {
    if (!Platform.caps.readNavApps) return
    val c = W.c
    val ctx = LocalContext.current
    val tick = rememberResumeTick()
    val src = NavSource.of(s.settings.navSource)
    val allowed = remember(tick) { NavFeed.allowed(ctx) }
    val (state, ok) = when {
        !src.readsNotifications -> "Off · Waylink only" to null
        !allowed -> "${src.name} · Needs access" to false
        else -> "${src.name} · Ready" to true
    }
    Column(Modifier.fillMaxWidth().card(20.dp).padding(horizontal = 18.dp, vertical = 16.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconTile("nav", size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON)
            Spacer(Modifier.width(14.dp))
            Column(Modifier.weight(1f)) {
                Txt("Live turns", T.rowTitle, c.ink, maxLines = 1)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (ok != null) { Box(Modifier.size(7.dp).clip(CircleShape).background(if (ok) c.sage else c.amber)); Spacer(Modifier.width(7.dp)) }
                    Txt(state, T.rowSub, c.ink3, maxLines = 1)
                }
            }
            Box(Modifier.size(34.dp).clip(CircleShape).pressable(label = "What the bike shows", scale = 0.9f) { openSheet("cluster:turn") }, contentAlignment = Alignment.Center) {
                Ic("info", size = 18.dp, tint = c.ink3)
            }
            Spacer(Modifier.width(4.dp))
            Chip("Change", { openSheet("nav-source") })
        }
        if (ok == false) {
            Spacer(Modifier.height(14.dp))
            Btn("Allow notification access", { openSheet("navaccess") }, Modifier.fillMaxWidth(), kind = BtnKind.LINE, icon = "bell", small = true)
        }
    }
}

/** Saved places on the Route tab: tap one to navigate there or edit it. */
@Composable
fun PlacesCard(s: AppState, toast: (String) -> Unit, openSheet: (String) -> Unit, extra: @Composable () -> Unit = {}) {
    val c = W.c
    val ctx = LocalContext.current
    val src = NavSource.of(s.settings.navSource).let { if (it.readsNotifications) it else NavSource.of("gmaps") }
    val order = mapOf("home" to 0, "work" to 1)
    val places = s.places.sortedWith(compareBy<Place>({ order[it.kind] ?: 2 }, { -it.added }))
    ListCard {
        places.forEachIndexed { i, p ->
            if (i > 0) Hairline(66.dp)
            ListRow(p.name, placeLine(p), icon = placeIcon(p), chevron = false, onClick = { openSheet("place-open:${p.id}") }, trailing = {
                // One tap to go; the row itself opens Navigate / Edit.
                Box(
                    Modifier.size(40.dp).clip(CircleShape).background(c.inkA(0.06f))
                        .pressable(label = "Navigate to ${p.name}", scale = 0.9f) { if (!NavApps.go(ctx, src, p.address.ifBlank { p.name }, p.lat, p.lng)) toast("No app can open maps.") },
                    contentAlignment = Alignment.Center,
                ) { Ic("nav", size = 18.dp, tint = c.ink) }
            })
        }
        if (places.isNotEmpty()) Hairline(66.dp)
        ListRow(if (places.isEmpty()) "Add a place" else "Add another", if (places.isEmpty()) "Home, work, or a pasted Maps link" else null, icon = "plus", onClick = { openSheet("place:new") })
        extra()
    }
}

/** The "places" sheet: every saved place, tap to edit or delete, then Add a place. */
@Composable
private fun PlacesListBody(s: AppState, nav: SheetNav) {
    val order = mapOf("home" to 0, "work" to 1)
    val places = s.places.sortedWith(compareBy<Place> { order[it.kind] ?: 2 }.thenByDescending { it.added })
    Spacer(Modifier.height(8.dp))
    ListCard(flat = true, rows = true) {
        places.forEachIndexed { i, p ->
            if (i > 0) Hairline()
            ListRow(p.name, placeLine(p), icon = placeIcon(p), end = "Edit", onClick = { nav.open("place:${p.id}") })
        }
        if (places.isNotEmpty()) Hairline()
        ListRow("Add a place", if (places.isEmpty()) "Home, work, or a pasted Maps link" else null, icon = "plus", onClick = { nav.open("place:new") })
    }
}

private fun placeIcon(p: Place) = when (p.kind) { "home" -> "home"; "work" -> "flag"; else -> "pin" }

/** The address, or the coordinates when that's all there is. */
private fun placeLine(p: Place): String = (if (app.waylink.core.GeoLink.isLink(p.address)) "Google Maps link" else p.address.ifBlank {
    if (p.lat != null && p.lng != null) "%.5f, %.5f".format(java.util.Locale.ROOT, p.lat, p.lng) else "Pinned spot"
}).let { line -> if (p.kind == "pin" && p.label.isNotBlank()) "${p.label} · $line" else line }

/** A saved place, tapped: navigate there (the main action), or edit it. */
@Composable
private fun PlaceOpenBody(s: AppState, p: Place, vm: AppViewModel, nav: SheetNav) {
    val c = W.c
    val ctx = LocalContext.current
    val src = NavSource.of(s.settings.navSource).let { if (it.readsNotifications) it else NavSource.of("gmaps") }
    val exact = p.lat != null && p.lng != null
    Spacer(Modifier.height(8.dp))
    Row(Modifier.fillMaxWidth().card(16.dp).padding(horizontal = 14.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        IconTile(placeIcon(p), size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Txt(placeLine(p), T.rowTitle.copy(fontSize = 14.sp), c.ink, maxLines = 2)
            Txt(when { exact -> "Exact spot · goes straight there"; app.waylink.core.GeoLink.isLink(p.address) -> "Link · opens in Google Maps"; else -> "Address · ${src.name} searches it" }, T.rowSub, c.ink3, maxLines = 1)
        }
    }
    Spacer(Modifier.height(18.dp))
    // Waylink's own navigation first: an exact spot goes straight there, an address is looked up.
    Btn("Ride with Waylink", {
        nav.close()
        val la = p.lat; val ln = p.lng
        if (la != null && ln != null) vm.rideWithWaylink(la, ln, p.name) else vm.rideWithWaylink(p.address.ifBlank { p.name })
    }, Modifier.fillMaxWidth(), kind = BtnKind.ACCENT, icon = "nav")
    Spacer(Modifier.height(8.dp))
    Btn(if (exact || app.waylink.core.GeoLink.isLink(p.address)) "Navigate in ${src.name}" else "Search in ${src.name}", {
        if (NavApps.go(ctx, src, p.address.ifBlank { p.name }, p.lat, p.lng)) nav.close() else vm.toast("No app can open maps.")
    }, Modifier.fillMaxWidth(), kind = BtnKind.LINE, icon = navIcon(src))
    Spacer(Modifier.height(8.dp))
    Btn("Edit place", { nav.open("place:${p.id}") }, Modifier.fillMaxWidth(), kind = BtnKind.LINE, icon = "edit")
    if (Platform.caps.readNavApps) Hint("Waylink follows ${src.name}’s turns and sends them to your bike.")
}

@Composable
private fun NearbyBody(kind: app.waylink.data.Nearby.Kind, s: AppState, live: Live, vm: AppViewModel, host: ExtraHost) {
    val c = W.c
    val ctx = LocalContext.current
    // The chosen maps app, or Google Maps when Waylink only rehearses.
    val src = NavSource.of(s.settings.navSource).let { if (it.readsNotifications) it else NavSource.of("gmaps") }
    var spots by remember { mutableStateOf<List<app.waylink.data.Nearby.Spot>?>(null) }
    var err by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    // Asked once here and still no location: the next tap goes to Android's app settings.
    var asked by remember { mutableStateOf(false) }
    var tick by remember { mutableStateOf(0) }
    // Asks for location right here (Krishna, 12-19: it went to Maps instead), then searches.
    val load = {
        if (!busy) { err = null; asked = true; host.withLocation { busy = true; vm.findNearby(kind) { list, why -> spots = list; err = why; busy = false } } }
    }
    androidx.compose.runtime.LaunchedEffect(Unit) { load() }
    // Back from settings with location on: search straight away.
    androidx.lifecycle.compose.LifecycleResumeEffect(Unit) {
        tick++
        if (spots == null && !busy && (live.simulated || vm.hasLocation()) && asked) load()
        onPauseOrDispose {}
    }
    // A stuck search ends in a message and Try again, never in a blank wait.
    androidx.compose.runtime.LaunchedEffect(busy) { if (busy) { kotlinx.coroutines.delay(40_000); if (busy) { busy = false; err = "This is taking too long. Try again, or use ${src.name}." } } }
    val list = spots
    val blocked = tick >= 0 && !busy && list == null && err == null && !live.simulated && !vm.hasLocation()
    val failed = err != null || (list != null && list.isEmpty()) || blocked
    Spacer(Modifier.height(8.dp))
    when {
        blocked -> {
            Txt("Location is off for Waylink, so it can’t see what’s near you.", T.sheetLead, c.ink2, Modifier.padding(horizontal = 16.dp))
            Spacer(Modifier.height(16.dp))
            Btn("Allow location", {
                if (!asked) load()
                else runCatching { ctx.startActivity(Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${ctx.packageName}")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            }, Modifier.fillMaxWidth(), icon = "pin")
        }
        list == null && err == null -> Row(Modifier.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(8.dp).clip(CircleShape).background(c.amber))
            Spacer(Modifier.width(10.dp))
            Txt(if (live.locating) "Finding where you are…" else "Looking for ${kind.one}s near you…", T.sheetLead, c.ink2)
        }
        err != null -> {
            Txt(err ?: "", T.sheetLead, c.ink2, Modifier.padding(horizontal = 16.dp))
            Spacer(Modifier.height(14.dp))
            Btn("Try again", { load() }, Modifier.fillMaxWidth(), kind = BtnKind.LINE, icon = "refresh")
        }
        list != null && list.isEmpty() -> Txt("No ${kind.one}s within 15 km. Try your maps app.", T.sheetLead, c.ink2, Modifier.padding(horizontal = 16.dp))
        list != null -> {
            ListCard(flat = true) {
                list.forEachIndexed { i, p ->
                    if (i > 0) Hairline(66.dp)
                    val d = if (p.meters < 1000) "${(Math.round(p.meters / 10) * 10)} m" else "%.1f km".format(java.util.Locale.ROOT, p.meters / 1000)
                    ListRow(
                        p.name, listOf(d, p.detail).filter { it.isNotEmpty() }.joinToString(" · "), icon = kind.icon, chevron = false,
                        onClick = { if (!NavApps.go(ctx, src, p.name, p.lat, p.lng)) vm.toast("No app can open maps.") },
                        trailing = p.phone?.let { ph -> {
                            Box(Modifier.size(38.dp).clip(CircleShape).background(c.raised).pressable(label = "Call ${p.name}", scale = 0.9f) {
                                runCatching { ctx.startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$ph")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                            }, contentAlignment = Alignment.Center) { Ic("phone", size = 17.dp, tint = c.ink) }
                        } },
                    )
                }
            }
        }
    }
    Spacer(Modifier.height(16.dp))
    // When the list can't help, the maps app's own search is the main way on.
    Btn("Search in ${src.name}", { if (!NavApps.search(ctx, src, kind.search)) vm.toast("No app can open maps.") }, Modifier.fillMaxWidth(), kind = if (failed) BtnKind.INK else BtnKind.LINE, icon = navIcon(src))
    Hint("Tap one to go there${if (kind == app.waylink.data.Nearby.Kind.HOSPITAL) ". Emergency? Call 112 first" else ""}.")
}

/** What stops turns or calls reaching the bike, worst first; null when nothing does. Key is the sheet that fixes it. */
data class Attention(val text: String, val key: String)

fun attentionOf(ctx: Context, s: AppState, live: Live): Attention? {
    val v = s.vehicle
    if (!live.simulated && Platform.caps.bluetooth && v.bike.id != null) {
        val bt = runCatching { (ctx.getSystemService(Context.BLUETOOTH_SERVICE) as? android.bluetooth.BluetoothManager)?.adapter?.isEnabled }.getOrNull()
        if (bt == false) return Attention("Bluetooth is off", "pair")
    }
    val need = Perms.needed(ctx, s)
    if (need > 0) return Attention(if (need == 1) "1 permission needed" else "$need permissions needed", "perms")
    val online = runCatching {
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
        cm.getNetworkCapabilities(cm.activeNetwork)?.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
    }.getOrDefault(true)
    if (!online) return Attention("Offline · weather and search wait", "")
    return null
}

/** A small amber chip under a page title when something needs the rider; tap to fix it. */
@Composable
fun AttentionChip(s: AppState, live: Live, open: (String) -> Unit) {
    val c = W.c
    val ctx = LocalContext.current
    val tick = rememberResumeTick()
    var beat by remember { mutableIntStateOf(0) }
    androidx.compose.runtime.LaunchedEffect(Unit) { while (true) { kotlinx.coroutines.delay(10_000); beat++ } }
    val a = remember(tick, beat, s.settings.navSource, live.simulated, s.vehicle.bike.id) { attentionOf(ctx, s, live) } ?: return
    Row(
        Modifier.padding(top = 14.dp).clip(RoundedCornerShape(999.dp)).background(c.tintAmber)
            .then(if (a.key.isEmpty()) Modifier else Modifier.pressable(label = "${a.text}. Fix it") { open(a.key) }).padding(horizontal = 12.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Ic("alert", size = 15.dp, tint = c.ink)
        Spacer(Modifier.width(7.dp))
        Txt(a.text, T.rowSub.copy(fontSize = 13.sp), c.ink, maxLines = 1)
        if (a.key.isNotEmpty()) { Spacer(Modifier.width(6.dp)); Ic("chev", size = 13.dp, tint = c.ink3) }
    }
}

/** The glyph for a maps app: drawn in the app's own icon style, suggesting the app without using its logo. */
internal fun navIcon(src: NavSource): String = if (src.readsNotifications) "app-${src.key}" else "route"
