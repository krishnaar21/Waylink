package app.waylink.ui.shell

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.text.font.FontWeight
import app.waylink.ui.components.card
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.core.AppState
import app.waylink.core.vehicleTitle
import app.waylink.data.AppViewModel
import app.waylink.data.BikeLink
import app.waylink.data.Live
import app.waylink.data.LinkState
import app.waylink.ui.components.Btn
import app.waylink.ui.components.BtnKind
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.Ic
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.ListRow
import app.waylink.ui.components.Txt
import app.waylink.ui.components.pressable
import app.waylink.ui.logbook.SheetNav
import app.waylink.ui.logbook.SheetSpec
import app.waylink.ui.theme.Motion
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W

/** The link sheets: "pair" (web sheet 'bike', the link's state and what to do) and "pick" (choose a bike from a scan). */
internal fun linkSheet(key: String, s: AppState, live: Live, vm: AppViewModel, nav: SheetNav, allDevices: Boolean = false): SheetSpec? = when (key) {
    "pair" -> {
        val known = s.vehicle.bike.id != null
        val title = when (live.link) {
            LinkState.CONNECTED -> "Connected"
            LinkState.CONNECTING -> "Connecting"
            LinkState.SCANNING, LinkState.RECONNECTING -> "Searching"
            LinkState.IDLE -> if (known) "Not connected" else "Not paired"
        }
        SheetSpec(title, "Bluetooth · ${vehicleTitle(s)}") { BikeSheet(s, live, vm, nav) }
    }
    "pick", "pick-all" -> SheetSpec("Pair a bike", "Bluetooth") { PickSheet(live, vm, nav, key == "pick-all" || allDevices) }
    else -> null
}

@Composable
private fun ColumnScope.BikeSheet(s: AppState, live: Live, vm: AppViewModel, nav: SheetNav) {
    val c = W.c
    val known = s.vehicle.bike.id != null
    val st = live.link
    val lead = when {
        st == LinkState.CONNECTED -> "${if (live.simulated) "Simulated cluster" else live.linkName ?: s.vehicle.bike.name ?: "Bike cluster"}. ${app.waylink.core.Fmt(s.country.locale).num(live.frameCount.toDouble())} frames sent."
        st == LinkState.CONNECTING -> "Linking with ${live.linkName ?: s.vehicle.bike.name ?: "your bike"}. Keep the ignition on."
        st == LinkState.RECONNECTING -> "Bike went quiet. Switch on the ignition to reconnect."
        !vm.btSupported() -> "No Bluetooth LE here. Try the simulated bike."
        // Paired before: say so, and lead with Reconnect, not "Pair a bike" (Krishna, 12-13: mixed labels).
        known -> "Paired with ${s.vehicle.bike.name ?: "your bike"}. Switch on the ignition, then reconnect."
        else -> "Switch on the ignition, then pick your bike."
    }
    Spacer(Modifier.height(12.dp))
    Txt(lead, T.sheetLead, c.ink2, Modifier.padding(horizontal = 16.dp))
    Spacer(Modifier.height(24.dp))
    when (st) {
        LinkState.CONNECTED -> Btn("Disconnect", { vm.disconnect(); nav.close() }, Modifier.fillMaxWidth(), kind = BtnKind.LINE)
        LinkState.CONNECTING, LinkState.SCANNING, LinkState.RECONNECTING ->
            Btn(if (st == LinkState.CONNECTING) "Cancel" else "Stop", { vm.disconnect() }, Modifier.fillMaxWidth(), kind = BtnKind.LINE)
        LinkState.IDLE -> if (vm.btSupported()) {
            if (known) {
                Btn("Reconnect", { vm.reconnect(); nav.close() }, Modifier.fillMaxWidth(), icon = "bt")
                Spacer(Modifier.height(8.dp))
                Btn("Pair another bike", { nav.open("pick") }, Modifier.fillMaxWidth(), kind = BtnKind.LINE)
            } else Btn("Pair a bike", { nav.open("pick") }, Modifier.fillMaxWidth(), icon = "bt")
        }
    }
    if (!live.simulated || st != LinkState.CONNECTED) {
        Spacer(Modifier.height(8.dp))
        Btn("Use the simulated bike", { vm.simOn(); nav.close() }, Modifier.fillMaxWidth(), kind = BtnKind.LINE)
    }
    if (known || live.simulated) {
        Spacer(Modifier.height(8.dp))
        Btn("Forget this bike", { vm.forgetBike(); nav.close() }, Modifier.fillMaxWidth(), kind = BtnKind.DANGER)
    }
    // .divider + .sheet-row: the connection log, one tap away
    Spacer(Modifier.height(20.dp))
    Hairline()
    Row(Modifier.fillMaxWidth().pressable(label = "Connection log", scale = 1f) { nav.open("log") }.padding(vertical = 16.dp), verticalAlignment = Alignment.CenterVertically) {
        Txt("Connection log", T.body.copy(fontSize = 16.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), c.ink, Modifier.weight(1f))
        Ic("chev", size = 16.dp, tint = c.ink3)
    }
}

/**
 * Android's take on the browser's Bluetooth chooser: asks for "Nearby devices" (or location on Android 11 and
 * below), asks to switch Bluetooth on, scans 15 s and lists what answers. Tap one to link.
 */
@Composable
private fun ColumnScope.PickSheet(live: Live, vm: AppViewModel, nav: SheetNav, startAll: Boolean) {
    val c = W.c
    val ctx = LocalContext.current
    val all = startAll
    var granted by remember { mutableStateOf(BikeLink.hasPermissions(ctx)) }
    var denied by remember { mutableStateOf(false) }
    var on by remember { mutableStateOf(vm.btEnabled()) }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { r ->
        granted = r.values.all { it }; denied = !granted
    }
    val enable = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { on = vm.btEnabled() }
    LaunchedEffect(Unit) { if (!granted) ask.launch(BikeLink.PERMISSIONS) }
    LaunchedEffect(granted, on, all) {
        if (!granted) return@LaunchedEffect
        if (!on) { runCatching { enable.launch(Intent(android.bluetooth.BluetoothAdapter.ACTION_REQUEST_ENABLE)) }; return@LaunchedEffect }
        vm.pair(all)
    }
    androidx.compose.runtime.DisposableEffect(Unit) { onDispose { if (vm.live.value.link == LinkState.SCANNING) vm.stopScan() } }

    Spacer(Modifier.height(12.dp))
    when {
        !granted -> {
            Txt(if (denied) "“Nearby devices” is used only to find your bike." else "Allow “Nearby devices” so Waylink can find your bike.", T.sheetLead, c.ink2, Modifier.padding(horizontal = 16.dp))
            Spacer(Modifier.height(20.dp))
            Btn(if (denied) "Open app settings" else "Allow", {
                if (denied) runCatching { ctx.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + ctx.packageName))) }
                else ask.launch(BikeLink.PERMISSIONS)
            }, Modifier.fillMaxWidth(), icon = "bt")
            return
        }
        !on -> {
            Txt("Bluetooth is off. Switch it on.", T.sheetLead, c.ink2, Modifier.padding(horizontal = 16.dp))
            Spacer(Modifier.height(20.dp))
            Btn("Turn on Bluetooth", { runCatching { enable.launch(Intent(android.bluetooth.BluetoothAdapter.ACTION_REQUEST_ENABLE)) } }, Modifier.fillMaxWidth(), icon = "bt")
            return
        }
    }
    val scanning = live.link == LinkState.SCANNING
    // r35: a scan card with a soft pulse, the devices in a titled card, then the simulated bike.
    ScanCard(scanning, all, live.found.isEmpty())
    if (live.found.isNotEmpty()) {
        Spacer(Modifier.height(12.dp))
        ListCard(flat = true, title = "Nearby devices") {
            live.found.forEachIndexed { i, b ->
                if (i > 0) Hairline()
                ListRow(b.name, "${b.address} · ${signal(b.rssi)}", "bt", onClick = { vm.connectTo(b); nav.close() })
            }
        }
    }
    Spacer(Modifier.height(12.dp))
    ListCard(flat = true, rows = true) {
        ListRow("Use the simulated bike", "Try Waylink without the bike", "bolt", onClick = { vm.simOn(); nav.close() })
    }
    // Listing every device stays in Developer › Pair from all devices, as in v0; riders only see bikes.
    if (!scanning) {
        Spacer(Modifier.height(12.dp))
        Btn("Search again", { vm.pair(all) }, Modifier.fillMaxWidth(), kind = app.waylink.ui.components.BtnKind.SOFT, icon = "btSearch")
    }
}

/** .scan: a 52 soft circle that breathes while looking, then what to do. */
@Composable
private fun ScanCard(scanning: Boolean, all: Boolean, none: Boolean) {
    val c = W.c
    val pulse = if (Motion.still || !scanning) 0f else rememberInfiniteTransition(label = "pulse").animateFloat(0f, 1f, infiniteRepeatable(tween(900), RepeatMode.Reverse), label = "pulse").value
    val halo = c.inkA(0.04f)
    Row(Modifier.fillMaxWidth().card(16.dp).padding(horizontal = 16.dp, vertical = 20.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        Box(Modifier.size(52.dp).drawBehind { drawCircle(halo, size.minDimension / 2 + (6 + 4 * pulse).dp.toPx()) }.clip(CircleShape).background(c.inkA(0.06f)), contentAlignment = Alignment.Center) {
            Ic(if (scanning) "btSearch" else "bt", size = 18.dp, tint = c.ink2)
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Txt(if (scanning) "Looking for bikes…" else if (none) "No bike found" else "Done looking", T.body.copy(fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold, lineHeight = 21.sp), c.ink, maxLines = 1)
            Txt(if (scanning) (if (all) "All nearby devices. Up to 15 seconds." else "Switch on the ignition. Up to 15 seconds.") else "Ignition on? Then search again.",
                T.row.copy(fontSize = 13.sp, lineHeight = 18.sp), c.ink3, maxLines = 2)
        }
    }
}

@Composable
private fun SearchingRow() {
    val c = W.c
    val a = if (Motion.still) 1f else rememberInfiniteTransition(label = "scan").animateFloat(0.35f, 1f, infiniteRepeatable(tween(700, easing = LinearEasing), RepeatMode.Reverse), label = "scan").value
    ListRow("Looking for bikes…", "Up to 15 seconds", "btSearch", chevron = false, trailing = {
        Txt("●", T.rowSub, c.accent, Modifier.alpha(a).padding(start = 8.dp))
    })
    Spacer(Modifier.width(0.dp))
}

private fun signal(rssi: Int) = when {
    rssi >= -60 -> "strong signal"
    rssi >= -75 -> "good signal"
    else -> "weak signal"
}
