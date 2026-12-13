package app.waylink.ui.shell

import androidx.compose.foundation.background
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.draw.drawBehind
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.core.AppState
import app.waylink.core.Fmt
import app.waylink.core.dFull
import app.waylink.core.dMonthYear
import app.waylink.core.shortName
import app.waylink.ui.components.Avatar
import app.waylink.ui.components.CircleBtn
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.Ic
import app.waylink.ui.components.Page
import app.waylink.ui.components.SectionGap
import app.waylink.ui.components.SectionHead
import app.waylink.ui.components.Txt
import app.waylink.ui.components.card
import app.waylink.ui.components.pressable
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W

/** The Profile page, a port of profile() in web-v0/js/views.js. */
@Composable
fun ProfileScreen(s: AppState, back: () -> Unit, sheet: (String) -> Unit, help: (String) -> Unit, bottom: Dp) {
    val c = W.c
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    val p = s.profile
    val totalKm = s.vehicles.sumOf { it.odo }
    val rides = s.vehicles.sumOf { it.trips.size }
    val now = System.currentTimeMillis()
    Page(bottom) {
        // r35 Profile: header with Edit, a card with you and one sentence, then grouped rows with grey icons.
        app.waylink.ui.components.PageHead("Your profile", "About you", onBack = back) {
            app.waylink.ui.components.LinkText("Edit", { sheet("prof:about") })
        }
        Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.pressable(label = "Change picture") { sheet("avatar") }) { Avatar(p.avatar, size = 56.dp, photo = p.photo) }
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Txt(shortName(p.name).ifEmpty { "Add your name" }, T.rowTitle.copy(fontSize = 18.sp, lineHeight = 24.sp), c.ink, Modifier.semantics { heading() }, maxLines = 1)
                    Txt(listOf(p.city, "Rider since ${dMonthYear(if (p.since > 0) p.since else now)}").filter { it.isNotBlank() }.joinToString(" · "), T.rowSub, c.ink3, maxLines = 1)
                }
            }
            Box(Modifier.padding(vertical = 14.dp)) { Hairline() }
            androidx.compose.foundation.text.BasicText(
                app.waylink.ui.today.sentence(listOf(
                    "${f.num(totalKm)} km" to true, " in " to false, (if (rides == 1) "1 ride" else "${f.num(rides.toDouble())} rides") to true, " on " to false,
                    (if (s.vehicles.size == 1) "1 bike" else "${s.vehicles.size} bikes") to true, "." to false,
                ), c.ink, c.ink3),
                Modifier.fillMaxWidth(), style = T.body.copy(fontSize = 17.sp, lineHeight = 25.sp),
            )
        }
        Spacer(Modifier.height(12.dp))
        ProfRows("About you", null, listOf(
            Row4("user", "Name", p.name, "prof:about"), Row4("phone", "Phone", maskPhone(p.phone), "prof:about"),
            Row4("mail", "Email", p.email, "prof:about"), Row4("home", "City", p.city, "prof:about"),
        ), sheet)
        Spacer(Modifier.height(12.dp))
        ProfRows("Medical ID", { help("medical") }, listOf(
            Row4("drop", "Blood group", p.blood, "prof:medical"), Row4("heart", "Allergies & notes", p.medical.ifBlank { "None" }, "prof:medical"),
            Row4("phone", "Emergency contact", p.iceName.ifBlank { p.icePhone }, "prof:medical"),
        ), sheet)
        Spacer(Modifier.height(12.dp))
        Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
            app.waylink.ui.today.CardTitle("Driving licence")
            Row(Modifier.fillMaxWidth().pressable(label = "Driving licence", scale = 0.99f) { sheet("prof:licence") }, verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                app.waylink.ui.components.IconTile("doc", size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                    Txt(p.licenceNo.ifBlank { "Add your licence" }, T.rowTitle, if (p.licenceNo.isBlank()) c.ink3 else c.ink, maxLines = 1)
                    val exp = p.licenceExpiry
                    if (exp != null) Txt((if (exp < now) "Expired " else "Valid till ") + dFull(exp), T.rowSub, if (exp - now < 60L * 86_400_000) c.red else c.ink3, maxLines = 1)
                }
                Ic("chev", size = 15.dp, tint = c.ink4)
            }
        }
    }
}

private data class Row4(val icon: String, val label: String, val value: String, val go: String)

private fun maskPhone(n: String): String {
    val d = n.filter { !it.isWhitespace() }
    return if (d.length <= 6) n else d.take(5) + "•• ••••" + d.takeLast(2)
}

/** A titled card of profile rows: grey icon, label, the value on the right, and a chevron (r35). */
@Composable
private fun ProfRows(title: String, help: (() -> Unit)?, rows: List<Row4>, sheet: (String) -> Unit) {
    val c = W.c
    Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
        app.waylink.ui.today.CardTitle(title) {
            if (help != null) Box(Modifier.size(22.dp).pressable(label = "About $title", onClick = help), contentAlignment = Alignment.Center) { Ic("info", size = 15.dp, tint = c.ink3) }
        }
        rows.forEachIndexed { i, r ->
            if (i > 0) Hairline()
            Row(
                Modifier.fillMaxWidth().pressable(label = "${r.label}, ${r.value.ifBlank { "add" }}", scale = 0.99f) { sheet(r.go) }.padding(vertical = 9.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                app.waylink.ui.components.IconTile(r.icon, size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON)
                Txt(r.label, T.rowTitle, c.ink, maxLines = 1)
                Txt(r.value.ifBlank { "Add" }, T.rowSub.copy(fontSize = 14.sp, textAlign = TextAlign.End), if (r.value.isBlank()) c.ink4 else c.ink3, Modifier.weight(1f), maxLines = 1)
                Ic("chev", size = 15.dp, tint = c.ink4)
            }
        }
    }
}

/** A dashed outline like CSS `border: 1.5px dashed`, radius 20. */
private fun Modifier.dashedBorder(color: Color, radius: Dp = 20.dp, width: Dp = 1.5.dp): Modifier = drawBehind {
    val w = width.toPx()
    drawRoundRect(
        color, topLeft = androidx.compose.ui.geometry.Offset(w / 2, w / 2),
        size = androidx.compose.ui.geometry.Size(size.width - w, size.height - w),
        cornerRadius = androidx.compose.ui.geometry.CornerRadius(radius.toPx()),
        style = androidx.compose.ui.graphics.drawscope.Stroke(w, pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(w * 3, w * 3))),
    )
}
