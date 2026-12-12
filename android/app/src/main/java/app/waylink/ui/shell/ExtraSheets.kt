package app.waylink.ui.shell

import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import app.waylink.core.AppState
import app.waylink.core.Due
import app.waylink.core.Fmt
import app.waylink.core.dFull
import app.waylink.core.dShort
import app.waylink.core.fuelStats
import app.waylink.core.rowValue
import app.waylink.core.sortedService
import app.waylink.core.tShort
import app.waylink.core.vehicleTitle
import app.waylink.data.AppViewModel
import app.waylink.data.Live
import app.waylink.ui.components.Btn
import app.waylink.ui.components.BtnKind
import app.waylink.ui.components.Chip
import app.waylink.ui.components.DateField
import app.waylink.ui.components.FormField
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.Hint
import app.waylink.ui.components.Ic
import app.waylink.ui.components.IconTile
import app.waylink.ui.components.rowPress
import androidx.compose.foundation.layout.offset
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.ListRow
import app.waylink.ui.components.Txt
import app.waylink.ui.components.card
import app.waylink.ui.components.pressable
import app.waylink.ui.logbook.SheetNav
import app.waylink.ui.logbook.SheetSpec
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

private fun clip(t: String, n: Int = 18) = if (t.length > n) t.take(n - 1).trimEnd() + "…" else t

/** What the extra sheets need from the screen around them. */
interface ExtraHost {
    /** Runs [then] once location is allowed (asks the first time). */
    fun withLocation(then: () -> Unit)
    fun startRec()
    fun rideMode()
    /** Opens an inner page ("profile"). */
    fun page(key: String) {}
    /** Any Today target: "tab:<key>", "page:<key>", "weather", or a sheet key (closes this sheet first). */
    fun open(key: String) {}
}

private val DOC_NAMES = mapOf("rc" to "Registration (RC)", "insurance" to "Insurance", "puc" to "Pollution (PUC)", "licence" to "Driving licence", "other" to "Other")

/** "parking[:new]", "rec-start", "glovebox", "doc:<slot>", "quick". */
fun extraSheet(key: String, s: AppState, live: Live, vm: AppViewModel, nav: SheetNav, host: ExtraHost): SheetSpec? {
    val arg = key.substringAfter(':', "")
    val v = s.vehicle
    return when (key.substringBefore(':')) {
        // The saved spot, or (no spot yet, or "parking:new") a fresh fix to look over before it's saved.
        "parking" -> if (v.parking == null || arg == "new") SheetSpec("Save parking", null) { ParkingNew(s, vm, nav, host) }
        else SheetSpec("Parking", null) {
            val c = W.c
            val ctx = LocalContext.current
            val f = Fmt(s.country.locale)
            val p = v.parking ?: return@SheetSpec
            Spacer(Modifier.height(8.dp))
            app.waylink.ui.components.MapPeek(p.lat, p.lng, Modifier.fillMaxWidth().height(170.dp))
            Spacer(Modifier.height(14.dp))
            Txt(p.address ?: "%.5f, %.5f".format(java.util.Locale.ROOT, p.lat, p.lng), T.rowTitle, c.ink, maxLines = 2)
            Txt("Saved ${f.ago(p.ts)}, at ${tShort(p.ts)}", T.rowSub, c.ink3, Modifier.padding(top = 2.dp))
            p.photo?.let { ParkingPhoto(it, Modifier.padding(top = 14.dp)) }
            Spacer(Modifier.height(20.dp))
            Btn("Walk back with Google Maps", {
                val url = "https://www.google.com/maps/dir/?api=1&destination=${p.lat},${p.lng}&travelmode=walking"
                try { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) } catch (e: Exception) { vm.toast("No app can open maps.") }
            }, Modifier.fillMaxWidth(), icon = "map")
            Spacer(Modifier.height(8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Btn("Park again", { nav.open("parking:new") }, Modifier.weight(1f), kind = BtnKind.LINE, icon = "pin")
                Btn("Clear", { vm.clearParking(); nav.close() }, Modifier.weight(1f), kind = BtnKind.LINE)
            }
        }
        "rec-start" -> SheetSpec("Start recording?", null) {
            val c = W.c
            Spacer(Modifier.height(8.dp))
            Txt("Logs your route by GPS. Keep the phone on you.", T.sheetLead.copy(fontSize = 15.sp, lineHeight = 22.sp), c.ink2, Modifier.padding(horizontal = 16.dp))
            Spacer(Modifier.height(22.dp))
            Btn("Start recording", { nav.close(); host.startRec() }, Modifier.fillMaxWidth(), icon = "play")
            Spacer(Modifier.height(8.dp))
            Btn("Not now", { nav.back() }, Modifier.fillMaxWidth(), kind = BtnKind.LINE)
        }
        "glovebox" -> SheetSpec("Papers", clip(vehicleTitle(s))) {
            val c = W.c
            val title = vehicleTitle(s)
            Spacer(Modifier.height(8.dp))
            Txt("Offline copies of your papers, for a quick check.", T.sheetLead, c.ink2, Modifier.padding(horizontal = 16.dp))
            Spacer(Modifier.height(16.dp))
            ListCard(flat = true) {
                listOf("${v.id}:rc" to title, "${v.id}:insurance" to title, "${v.id}:puc" to title, "rider:licence" to "You", "${v.id}:other" to title).forEachIndexed { i, (slot, who) ->
                    if (i > 0) Hairline(66.dp)
                    val d = s.glove.firstOrNull { it.slot == slot }
                    val exp = d?.expiry
                    val now = System.currentTimeMillis()
                    val desc = when {
                        d == null -> "Not added · $who"
                        exp != null -> (if (exp < now) "Expired " else "Valid till ") + dFull(exp)
                        else -> "Added ${dShort(d.added)}"
                    }
                    ListRow(DOC_NAMES[slot.substringAfter(':')] ?: "Document", desc, icon = "doc", onClick = { nav.open("doc:$slot") }, trailing = {
                        if (d != null) Box(Modifier.size(8.dp).clip(CircleShape).background(if (exp != null && exp - now < 30L * 86_400_000) c.red else c.sage))
                    })
                }
            }
        }
        "doc" -> SheetSpec(DOC_NAMES[arg.substringAfter(':')] ?: "Document", "Papers") { DocBody(s, arg, vm, nav) }
        "quick" -> SheetSpec("Quick actions", "${clip(vehicleTitle(s))} · ${Fmt(s.country.locale).short(v.odo)} km") { QuickBody(s, live, nav, host) }
        else -> null
    }
}

@Composable
private fun DocBody(s: AppState, slot: String, vm: AppViewModel, nav: SheetNav) {
    val c = W.c
    val ctx = LocalContext.current
    val d = s.glove.firstOrNull { it.slot == slot }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? -> if (uri != null) vm.addDoc(slot, uri) }
    var img by remember(d?.added) { mutableStateOf<ImageBitmap?>(null) }
    if (d != null && d.type.startsWith("image/")) LaunchedEffect(d.added) {
        img = withContext(Dispatchers.IO) {
            try {
                val file = vm.docFile(slot)
                val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(file.path, o)
                var sample = 1
                while (maxOf(o.outWidth, o.outHeight) / sample > 1600) sample *= 2
                BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample })?.asImageBitmap()
            } catch (e: Exception) { null }
        }
    }
    Spacer(Modifier.height(16.dp))
    if (d == null) Txt("Add a clear photo or a PDF.", T.sheetLead, c.ink2, Modifier.padding(horizontal = 16.dp))
    else if (d.type.startsWith("image/")) {
        val b = img
        Box(Modifier.fillMaxWidth().heightIn(min = 160.dp).clip(RoundedCornerShape(16.dp)).background(c.raised), contentAlignment = Alignment.Center) {
            if (b != null) Image(b, DOC_NAMES[slot.substringAfter(':')], Modifier.fillMaxWidth(), contentScale = ContentScale.FillWidth)
            else Txt("Loading…", T.row, c.ink3)
        }
    } else {
        Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(c.raised).pressable(label = "Open ${d.name}") {
                try {
                    val uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".files", vm.docFile(slot))
                    ctx.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, d.type).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                } catch (e: Exception) { vm.toast("No app can open this file.") }
            }.padding(16.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Ic("doc", size = 20.dp, tint = c.ink2)
            Spacer(Modifier.width(12.dp))
            Txt(d.name, T.body, c.ink, Modifier.weight(1f), maxLines = 1)
            Txt("Open", T.link, c.ink2)
        }
    }
    Spacer(Modifier.height(16.dp))
    Btn(if (d != null) "Replace" else "Choose photo or PDF", { pick.launch(arrayOf("image/*", "application/pdf")) }, Modifier.fillMaxWidth(), kind = if (d != null) BtnKind.LINE else BtnKind.INK, icon = "up")
    if (d != null) {
        FormField("Valid till") {
            val e = d.expiry
            if (e == null) Btn("Add the date", { vm.setDocExpiry(slot, System.currentTimeMillis() + 365L * 86_400_000) }, Modifier.fillMaxWidth(), kind = BtnKind.LINE, icon = "plus")
            else Column {
                DateField(e, { vm.setDocExpiry(slot, it) }, label = "Valid till")
                Txt("Remove the date", T.link, c.ink3, Modifier.padding(top = 10.dp).pressable(label = "Remove the date") { vm.setDocExpiry(slot, null) })
            }
        }
        Spacer(Modifier.height(16.dp))
        Btn("Remove", { vm.deleteDoc(slot); nav.back() }, Modifier.fillMaxWidth(), kind = BtnKind.DANGER)
    }
}

/** The Quick actions sheet's body; internal so the screen pictures can draw it. */
@Composable
internal fun QuickBody(s: AppState, live: Live, nav: SheetNav, host: ExtraHost) {
    val c = W.c
    val f = Fmt(s.country.locale)
    val v = s.vehicle
    val lastFill = v.fuel.maxByOrNull { it.ts }
    val rec = live.rec
    val due = sortedService(v).count { it.st.status != Due.OK }
    // Krishna's mix (2026-12-12): Log fuel and Record as rows with a live line on top (option B), then every other
    // action as a tinted icon tile with its name under it (option A).
    val left = app.waylink.core.fuelStats(v).litresLeft
    val fuelLine = when {
        lastFill != null && left != null -> "${f.num((v.odo - lastFill.odo).coerceAtLeast(0.0))} km since the last fill · ${f.num(left, 1)} L left"
        lastFill != null -> "${f.num((v.odo - lastFill.odo).coerceAtLeast(0.0))} km since the last fill"
        else -> "At the pump"
    }
    Spacer(Modifier.height(20.dp))
    Column(Modifier.fillMaxWidth().card(20.dp).padding(vertical = 4.dp)) {
        TopAction("fuel", "Log fuel", fuelLine, c.amber) { nav.open("fuel:new") }
        if (rec != null) TopAction("stop", "End ride", "${f.num(rec.km, 1)} km so far", c.accent) { nav.open("rec-end") }
        else TopAction("play", "Record a ride", "Asks first, uses GPS", c.sageInk) { nav.open("rec-start") }
    }
    val blue = if (c.dark) androidx.compose.ui.graphics.Color(0xFF9DB6DC) else androidx.compose.ui.graphics.Color(0xFF3B5B8C)
    val rest: List<Triple<Pair<String, androidx.compose.ui.graphics.Color>, String, () -> Unit>> = listOf(
        Triple("speed" to c.accent, "Ride mode") { nav.close(); host.rideMode() },
        Triple("parking" to blue, "Parking") { nav.open("parking") },
        Triple("wrench" to c.amber, "Service") { host.page("logbook") },
        Triple("fuel" to c.red, "Pumps") { nav.open("nearby:fuel") },
        Triple("wxPart" to blue, "Weather") { host.open("weather") },
        Triple("alert" to c.red, "Speed alert") { nav.open("speed") },
        Triple("folder" to c.sageInk, "Papers") { nav.open("glovebox") },
        Triple("doc" to c.accent, "Workshop") { nav.open("rec:new") },
    )
    Spacer(Modifier.height(22.dp))
    rest.chunked(4).forEachIndexed { r, row ->
        if (r > 0) Spacer(Modifier.height(18.dp))
        Row(Modifier.fillMaxWidth()) {
            row.forEach { (look, name, go) ->
                val (icon, tone) = look
                Column(Modifier.weight(1f).pressable(label = name, scale = 0.94f, onClick = go), horizontalAlignment = Alignment.CenterHorizontally) {
                    Box {
                        Box(
                            Modifier.size(56.dp).clip(RoundedCornerShape(18.dp * app.waylink.ui.components.CORNER)).background(tone.copy(alpha = if (c.dark) 0.16f else 0.13f)),
                            contentAlignment = Alignment.Center,
                        ) { Ic(icon, size = 22.dp, tint = tone) }
                        if (icon == "wrench" && due > 0) Box(Modifier.align(Alignment.TopEnd).offset(x = 3.dp, y = (-3).dp).size(12.dp).clip(CircleShape).background(c.sheet).padding(2.dp).clip(CircleShape).background(c.red))
                    }
                    Spacer(Modifier.height(8.dp))
                    Txt(name, T.row.copy(fontSize = 12.5.sp, lineHeight = 16.sp, fontWeight = FontWeight.Medium), c.ink2, maxLines = 1)
                }
            }
        }
    }
    // SOS isn't repeated here: the red button in Today's header is always one tap away.
    // An ad sits last, well clear of the actions above, so it can't be hit when reaching for one.
    if (app.waylink.ui.components.DummyAds.top(s)) app.waylink.ui.components.AdBanner(4, Modifier.padding(top = 24.dp)) { nav.open(app.waylink.ui.components.DummyAds.REMOVE) }
}

/** A main action as a row: a tinted icon, its name and a live line (Log fuel, Record a ride). */
@Composable
private fun TopAction(icon: String, title: String, desc: String, tone: androidx.compose.ui.graphics.Color, onClick: () -> Unit) {
    val c = W.c
    Row(
        Modifier.fillMaxWidth().rowPress(label = "$title, $desc", onClick = onClick).padding(horizontal = 14.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(44.dp).clip(RoundedCornerShape(13.dp * app.waylink.ui.components.CORNER)).background(tone.copy(alpha = if (c.dark) 0.16f else 0.13f)), contentAlignment = Alignment.Center) {
            Ic(icon, size = 21.dp, tint = tone)
        }
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Txt(title, T.body.copy(fontSize = 15.5.sp, lineHeight = 21.sp, fontWeight = FontWeight.SemiBold), c.ink, maxLines = 1)
            Txt(desc, T.row.copy(fontSize = 13.sp, lineHeight = 18.sp), c.ink3, maxLines = 1)
        }
        Spacer(Modifier.width(8.dp))
        Ic("chev", size = 15.dp, tint = c.ink4)
    }
}

/**
 * A new parking spot: finds where you are, shows it on a small map with the street, lets you add a photo of the
 * spot (level, pillar number), and saves only when you say so. A photo you don't keep is deleted.
 */
@Composable
private fun ParkingNew(s: AppState, vm: AppViewModel, nav: SheetNav, host: ExtraHost) {
    val c = W.c
    val ctx = LocalContext.current
    var fix by remember { mutableStateOf<Triple<Double, Double, Float?>?>(null) }
    var street by remember { mutableStateOf<String?>(null) }
    // Saveable, so a photo survives the app being recreated while the camera is open.
    var photo by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf<String?>(null) }
    var pending by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf<String?>(null) }
    var saved by remember { mutableStateOf(false) }
    var tries by remember { mutableStateOf(0) }
    LaunchedEffect(tries) {
        host.withLocation { vm.locateOnce { la, ln, acc -> fix = Triple(la, ln, acc); vm.streetOf(la, ln) { street = it } } }
    }
    androidx.compose.runtime.DisposableEffect(Unit) { onDispose { if (!saved) vm.discardParkingPhoto(photo) } }
    val camera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        val f = pending?.let { java.io.File(it) }
        if (ok && f != null && f.length() > 0) { vm.discardParkingPhoto(photo); photo = f.path } else f?.delete()
        pending = null
    }
    fun shoot() {
        val f = vm.newParkingPhoto()
        pending = f.path
        runCatching { camera.launch(FileProvider.getUriForFile(ctx, ctx.packageName + ".files", f)) }
            .onFailure { pending = null; f.delete(); vm.toast("No camera app found.") }
    }
    Spacer(Modifier.height(8.dp))
    val here = fix
    if (here == null) {
        Box(Modifier.fillMaxWidth().height(170.dp).clip(RoundedCornerShape(16.dp)).background(c.inkA(0.04f)).pressable(label = "Try again") { tries++ }, contentAlignment = Alignment.Center) {
            Txt("Finding where you are…", T.row, c.ink3)
        }
    } else app.waylink.ui.components.MapPeek(here.first, here.second, Modifier.fillMaxWidth().height(170.dp))
    Spacer(Modifier.height(14.dp))
    Txt(street ?: here?.let { "%.5f, %.5f".format(java.util.Locale.ROOT, it.first, it.second) } ?: "Waiting for a location fix", T.rowTitle, c.ink, maxLines = 2)
    Txt(here?.third?.let { "Accurate to about ${it.toInt().coerceAtLeast(3)} m" } ?: "Step outside if it takes long", T.rowSub, c.ink3, Modifier.padding(top = 2.dp))
    Spacer(Modifier.height(14.dp))
    val ph = photo
    if (ph == null) Btn("Add a photo of the spot", { shoot() }, Modifier.fillMaxWidth(), kind = BtnKind.LINE, icon = "camera")
    else {
        ParkingPhoto(ph)
        Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Chip("Retake", { shoot() }, icon = "camera")
            Chip("Remove", { vm.discardParkingPhoto(ph); photo = null })
        }
    }
    Spacer(Modifier.height(20.dp))
    Btn(if (here == null) "Finding you…" else "Save parking", {
        val h = fix ?: return@Btn
        saved = true
        vm.confirmParking(h.first, h.second, street, photo)
        nav.close()
    }, Modifier.fillMaxWidth(), icon = "pin")
    Spacer(Modifier.height(8.dp))
    Btn("Cancel", { nav.back() }, Modifier.fillMaxWidth(), kind = BtnKind.LINE)
}

/** The parking photo, scaled down to fit. */
@Composable
private fun ParkingPhoto(path: String, modifier: Modifier = Modifier) {
    val c = W.c
    var img by remember(path) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(path) {
        img = withContext(Dispatchers.IO) {
            runCatching {
                val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeFile(path, o)
                var sample = 1
                while (maxOf(o.outWidth, o.outHeight) / sample > 1200) sample *= 2
                BitmapFactory.decodeFile(path, BitmapFactory.Options().apply { inSampleSize = sample })?.asImageBitmap()
            }.getOrNull()
        }
    }
    Box(modifier.fillMaxWidth().height(180.dp).clip(RoundedCornerShape(16.dp)).background(c.raised), contentAlignment = Alignment.Center) {
        val b = img
        if (b != null) Image(b, "Photo of the parking spot", Modifier.fillMaxWidth().height(180.dp), contentScale = ContentScale.Crop)
        else Txt("Photo missing", T.row, c.ink3)
    }
}
