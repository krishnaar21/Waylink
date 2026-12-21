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
import androidx.compose.ui.draw.drawBehind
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
    /** Records the ride and opens the riding screen (Krishna, 12-13). */
    fun startRide()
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
        else SheetSpec("Parking", clip(vehicleTitle(s))) {
            val c = W.c
            val ctx = LocalContext.current
            val p = v.parking ?: return@SheetSpec
            var showPhoto by remember { mutableStateOf(false) }
            // .w-plan (r35): map inset 8 at the top of the card, then when and where, the photo, and Walk back.
            Column(Modifier.fillMaxWidth().card(20.dp)) {
                Box(Modifier.padding(start = 8.dp, end = 8.dp, top = 8.dp)) { ParkMap(p.lat, p.lng, 200.dp) }
                Column(Modifier.padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 16.dp)) {
                    Txt("Parked ${tShort(p.ts)}", T.body.copy(fontSize = 17.sp, fontWeight = FontWeight(650)), c.ink)
                    Txt(p.address ?: "%.5f, %.5f".format(java.util.Locale.ROOT, p.lat, p.lng), T.row.copy(fontSize = 13.sp, lineHeight = 18.sp), c.ink3, Modifier.padding(top = 2.dp), maxLines = 2)
                    p.photo?.let { ph ->
                        if (showPhoto) ParkingPhoto(ph, Modifier.padding(top = 12.dp))
                        val dash = c.inkA(0.18f)
                        Row(
                            Modifier.padding(top = 12.dp).fillMaxWidth().height(48.dp).drawBehind {
                                drawRoundRect(dash, cornerRadius = androidx.compose.ui.geometry.CornerRadius(10.dp.toPx()),
                                    style = androidx.compose.ui.graphics.drawscope.Stroke(1.5.dp.toPx(), pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))))
                            }.pressable(label = if (showPhoto) "Hide the photo" else "Show the photo of the spot", scale = 0.98f) { showPhoto = !showPhoto }.padding(horizontal = 14.dp),
                            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            Ic("camera", size = 17.dp, tint = c.ink3)
                            Txt(if (showPhoto) "Hide the photo" else "Photo of the spot", T.row.copy(fontSize = 13.5.sp, fontWeight = FontWeight.SemiBold), c.ink3, maxLines = 1)
                        }
                    }
                    Btn("Walk back with Google Maps", {
                        val url = "https://www.google.com/maps/dir/?api=1&destination=${p.lat},${p.lng}&travelmode=walking"
                        try { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) } catch (e: Exception) { vm.toast("No app can open maps.") }
                    }, Modifier.padding(top = 12.dp).fillMaxWidth(), icon = "map")
                }
            }
            Spacer(Modifier.height(12.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Btn("Park again", { nav.open("parking:new") }, Modifier.weight(1f), kind = BtnKind.SOFT, icon = "pin")
                Btn("Clear", { vm.clearParking(); nav.close() }, Modifier.weight(1f), kind = BtnKind.SOFT, icon = "x")
            }
        }
        "rec-start" -> SheetSpec("Start ride", clip(vehicleTitle(s))) {
            val c = W.c
            // .recw (r35): a soft square with the record dot, the question, one line on what it does.
            Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Box(Modifier.size(48.dp).clip(RoundedCornerShape(12.dp)).background(c.inkA(0.06f)), contentAlignment = Alignment.Center) {
                    Box(Modifier.size(14.dp).clip(CircleShape).background(c.red))
                }
                Txt("Start a ride?", T.body.copy(fontSize = 18.sp, fontWeight = FontWeight(650)), c.ink, Modifier.padding(top = 10.dp))
                Txt("Records your route by GPS and opens the riding screen. It keeps going with the phone locked or Waylink closed, until you stop it. It ends by itself after 3 hours.", T.row.copy(fontSize = 13.5.sp, lineHeight = 19.sp), c.ink3)
            }
            Spacer(Modifier.height(12.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Btn("Not now", { nav.back() }, Modifier.weight(1f), kind = BtnKind.SOFT)
                Btn("Start ride", { nav.close(); host.startRide() }, Modifier.weight(1f), icon = "play")
            }
        }
        "glovebox" -> SheetSpec("Papers", clip(vehicleTitle(s))) { GloveBody(s, vm, nav) }
        "doc" -> SheetSpec(DOC_NAMES[arg.substringAfter(':')] ?: "Document", "Papers") { DocBody(s, arg, vm, nav) }
        "quick" -> SheetSpec("Quick actions", "${clip(vehicleTitle(s))} · ${Fmt(s.country.locale).short(v.odo)} km") { QuickBody(s, live, nav, host) }
        else -> null
    }
}

/** Opens a saved paper in the phone's own viewer. */
private fun openDoc(ctx: android.content.Context, vm: AppViewModel, slot: String, type: String) {
    try {
        val uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".files", vm.docFile(slot))
        ctx.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, type).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
    } catch (e: Exception) { vm.toast("No app can open this file.") }
}

/** Papers (Krishna's pick, 2026-12-13): a paper ending within 30 days, or expired, leads with its own card; the rest follow. */
@Composable
private fun GloveBody(s: AppState, vm: AppViewModel, nav: SheetNav) {
    val c = W.c
    val ctx = LocalContext.current
    val v = s.vehicle
    val title = vehicleTitle(s)
    val now = System.currentTimeMillis()
    val day = 86_400_000L
    val slots = listOf("${v.id}:rc" to title, "${v.id}:insurance" to title, "${v.id}:puc" to title, "rider:licence" to "You", "${v.id}:other" to title)
    val hot = slots.firstOrNull { (slot, _) -> s.glove.firstOrNull { it.slot == slot }?.expiry?.let { it - now < 30 * day } ?: false }
    val rest = slots.filter { sw -> sw.first != hot?.first && s.glove.any { it.slot == sw.first } }
    val missing = slots.firstOrNull { sw -> s.glove.none { it.slot == sw.first } }
    Spacer(Modifier.height(16.dp))
    val hd = hot?.let { h -> s.glove.firstOrNull { it.slot == h.first } }
    val e = hd?.expiry
    if (hot != null && e != null) {
        val days = kotlin.math.ceil((e - now).toDouble() / day).toInt()
        val gone = e < now
        val tone = if (gone) c.red else c.amber
        Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Ic("alert", size = 15.dp, tint = tone)
                Spacer(Modifier.width(6.dp))
                Txt(if (gone) "Expired" else "Needs you", T.rowSub.copy(fontWeight = FontWeight.SemiBold), tone)
            }
            Txt(DOC_NAMES[hot.first.substringAfter(':')] ?: "Document", T.title.copy(fontSize = 24.sp, lineHeight = 30.sp), c.ink, Modifier.padding(top = 8.dp), maxLines = 1)
            Txt(if (gone) "Ended ${dFull(e)}" else "Ends ${dFull(e)} · ${if (days == 1) "1 day" else "$days days"} left", T.rowSub, c.ink3, maxLines = 1)
            val frac = (1 - days.coerceAtLeast(0) / 365f).coerceIn(0.04f, 1f)
            Box(Modifier.padding(top = 12.dp).fillMaxWidth().height(6.dp).clip(CircleShape).background(c.inkA(0.08f))) {
                Box(Modifier.fillMaxWidth(frac).height(6.dp).clip(CircleShape).background(tone))
            }
            Row(Modifier.padding(top = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Btn("Renew", { nav.open("doc:${hot.first}") }, Modifier.weight(1f))
                Btn("View copy", { openDoc(ctx, vm, hot.first, hd?.type ?: "application/pdf") }, Modifier.weight(1f), kind = BtnKind.SOFT)
            }
        }
        Spacer(Modifier.height(12.dp))
    }
    if (rest.isNotEmpty()) Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
        app.waylink.ui.today.CardTitle(if (hot == null) "Your papers" else "All good")
        rest.forEachIndexed { i, (slot, who) ->
            if (i > 0) Hairline()
            val d = s.glove.firstOrNull { it.slot == slot }
            val exp = d?.expiry
            val desc = when {
                d == null -> "Not added · $who"
                exp != null -> (if (exp < now) "Expired " else "Valid till ") + dFull(exp)
                else -> "Added ${dShort(d.added)}"
            }
            val name = DOC_NAMES[slot.substringAfter(':')] ?: "Document"
            Row(Modifier.fillMaxWidth().pressable(label = "$name, $desc", scale = 0.99f) { nav.open("doc:$slot") }.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                app.waylink.ui.components.IconTile("doc", size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON, bg = c.inkA(0.06f), tint = c.ink2)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Txt(name, T.rowTitle, c.ink, maxLines = 1)
                    Txt(desc, T.rowSub, c.ink3, maxLines = 1)
                }
                Ic("chev", size = 15.dp, tint = c.ink4)
            }
        }
    }
    // Papers not added yet: one dashed button (r35).
    if (missing != null) {
        val dash = c.inkA(0.18f)
        Row(
            Modifier.padding(top = 12.dp).fillMaxWidth().height(52.dp).drawBehind {
                drawRoundRect(dash, cornerRadius = androidx.compose.ui.geometry.CornerRadius(11.dp.toPx()),
                    style = androidx.compose.ui.graphics.drawscope.Stroke(1.5.dp.toPx(), pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx()))))
            }.pressable(label = "Add a paper", scale = 0.98f) { nav.open("doc:${missing.first}") },
            horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically,
        ) {
            Ic("plus", size = 16.dp, tint = c.ink3)
            Txt("Add a paper", T.rowTitle.copy(fontSize = 14.5.sp), c.ink3)
        }
    }
    Txt("Offline copies of your papers, for a quick check.", T.note, c.ink3, Modifier.padding(top = 12.dp, start = 16.dp, end = 16.dp))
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
                openDoc(ctx, vm, slot, d.type)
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
    // Krishna's pick (2026-12-13, r35 C): only what Today's tray doesn't already hold (Fuel, Record, Park, Ride),
    // and nothing rare or set once in Settings. Soft tiles three to a row: icon, name, a live line.
    val over = sortedService(v).count { it.st.status == Due.OVERDUE }
    val papers = s.glove.count { it.slot.startsWith(v.id) || it.slot.startsWith("rider:") }
    val wd = (live.weather as? app.waylink.data.Weather.State.Ready)?.data
    val wx = wd?.let { "${kotlin.math.round(it.temp).toInt()}° · ${app.waylink.data.Weather.wmo(it.code, it.day).first.lowercase()}" } ?: "Next hours"
    val avg = fuelStats(v).avg
    val road = listOf(
        QTile("fuel", "Pumps", "Nearest first") { nav.open("nearby:fuel") },
        QTile("wxPart", "Weather", wx) { host.open("weather") },
        QTile("alert", "Speed alert", if (s.settings.speedAlert > 0) "${s.settings.speedAlert} km/h" else "Off") { nav.open("speed") },
        QTile("sos", "SOS", s.country.name) { nav.open("sos") },
        QTile("hospital", "Hospitals", "Nearest first") { nav.open("nearby:hospital") },
        QTile("route", "Plan a ride", if (live.nav != null) "En route" else "Where to?") { host.open("tab:ride") },
    )
    val bike = listOf(
        QTile("wrench", "Add visit", if (over > 0) "$over overdue" else "Service log", dot = over > 0) { nav.open("rec:new") },
        QTile("fuel", "Fuel log", avg?.let { "${f.num(it, 1)} km/L" } ?: "No fills yet") { nav.close(); host.page("fuel") },
        QTile("folder", "Papers", if (papers > 0) "$papers saved" else "RC, insurance") { nav.open("glovebox") },
    )
    Spacer(Modifier.height(18.dp))
    Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
        Txt("On the road", T.rowSub.copy(fontWeight = FontWeight.SemiBold), c.ink3, Modifier.padding(bottom = 8.dp))
        QGrid(road)
        Txt("Bike", T.rowSub.copy(fontWeight = FontWeight.SemiBold), c.ink3, Modifier.padding(top = 16.dp, bottom = 8.dp))
        QGrid(bike)
    }
    Txt("Fuel, Record, Park and Ride mode are on Today.", T.note, c.ink3, Modifier.padding(top = 12.dp, start = 16.dp, end = 16.dp))
    // An ad sits last, well clear of the actions above, so it can't be hit when reaching for one.
    if (app.waylink.ui.components.DummyAds.top(s)) app.waylink.ui.components.AdBanner(4, Modifier.padding(top = 24.dp)) { nav.open(app.waylink.ui.components.DummyAds.REMOVE) }
}

private class QTile(val icon: String, val name: String, val sub: String, val dot: Boolean = false, val go: () -> Unit)

@Composable
private fun QGrid(tiles: List<QTile>) {
    val c = W.c
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        tiles.chunked(3).forEach { row ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                row.forEach { t ->
                    Column(
                        Modifier.weight(1f).heightIn(min = 92.dp).clip(RoundedCornerShape(14.dp)).background(c.inkA(0.05f))
                            .pressable(label = "${t.name}, ${t.sub}", scale = 0.95f, onClick = t.go).padding(12.dp),
                    ) {
                        Box {
                            Ic(t.icon, size = 20.dp, tint = c.ink)
                            if (t.dot) Box(Modifier.align(Alignment.TopEnd).offset(x = 4.dp, y = (-2).dp).size(7.dp).clip(CircleShape).background(c.red))
                        }
                        Spacer(Modifier.height(14.dp))
                        Txt(t.name, T.rowTitle.copy(fontSize = 14.sp, lineHeight = 18.sp), c.ink, maxLines = 1)
                        Txt(t.sub, T.rowSub.copy(fontSize = 12.sp, lineHeight = 16.sp), c.ink3, maxLines = 1)
                    }
                }
                repeat(3 - row.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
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
    var moved by remember { mutableStateOf(false) }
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
    } else {
        ParkMap(here.first, here.second, 170.dp) { la, ln ->
            fix = Triple(la, ln, here.third); moved = true
            vm.streetOf(la, ln) { street = it }
        }
    }
    Spacer(Modifier.height(14.dp))
    Txt(street ?: here?.let { "%.5f, %.5f".format(java.util.Locale.ROOT, it.first, it.second) } ?: "Waiting for a location fix", T.rowTitle, c.ink, maxLines = 2)
    Txt(if (moved) "Pin placed by you. Drag the map to adjust." else here?.third?.let { "Accurate to about ${it.toInt().coerceAtLeast(3)} m. Drag the map to adjust." } ?: "Step outside if it takes long", T.rowSub, c.ink3, Modifier.padding(top = 2.dp))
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

/** A parking map with a round button that grows it to 40% of the screen and back (Krishna, 12-19 / 12-21). */
@Composable
private fun ParkMap(lat: Double, lng: Double, base: androidx.compose.ui.unit.Dp, onMove: ((Double, Double) -> Unit)? = null) {
    val c = W.c
    var tall by remember { mutableStateOf(false) }
    val vh = androidx.compose.ui.platform.LocalConfiguration.current.screenHeightDp
    val mapH by androidx.compose.animation.core.animateDpAsState(if (tall) maxOf(base, (vh * 0.40f).dp) else base, label = "parkMap")
    Box(Modifier.fillMaxWidth().height(mapH)) {
        app.waylink.ui.components.MapPeek(lat, lng, Modifier.fillMaxWidth().height(mapH), onMove = onMove)
        Box(Modifier.padding(10.dp).size(40.dp).clip(CircleShape).background(c.card).pressable(label = if (tall) "Make map smaller" else "Make map bigger") { tall = !tall }, contentAlignment = Alignment.Center) {
            Ic(if (tall) "collapse" else "expand", size = 20.dp, tint = c.ink)
        }
    }
}
