package app.waylink.ui.logbook

import androidx.compose.foundation.border
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.core.AppState
import app.waylink.core.Fmt
import app.waylink.core.dShort
import app.waylink.core.sortedService
import app.waylink.core.vehicleTitle
import app.waylink.core.verdictOf
import app.waylink.ui.components.BigValue
import app.waylink.ui.components.CheckCircle
import app.waylink.ui.components.CircleBtn
import app.waylink.ui.components.Btn
import app.waylink.ui.components.BtnKind
import app.waylink.ui.today.CardTitle
import androidx.compose.ui.draw.drawBehind
import app.waylink.core.plural
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.Hero
import app.waylink.ui.components.Ic
import app.waylink.ui.components.IconTile
import app.waylink.ui.components.LinkText
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.Page
import app.waylink.ui.components.PageHead
import app.waylink.ui.components.ServiceRowItem
import app.waylink.ui.components.Txt
import app.waylink.ui.components.card
import app.waylink.ui.components.pressable
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W

/** What the Logbook can do. Sheet keys follow the web app: "svc:<id>", "svc-edit:new", "rec:<id>", "odo". */
interface LogbookActions {
    fun back()
    fun sheet(key: String)
    fun help(key: String)
    fun toggleCheck(id: String)
    fun deleteCheck(id: String)
    fun addCheck(text: String)
}

/** The Logbook page, a port of logbook() in web-v0/js/views.js. */
@Composable
fun LogbookScreen(s: AppState, act: LogbookActions, bottom: Dp) {
    val c = W.c
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    val v = s.vehicle
    val list = remember(v) { sortedService(v) }
    val verdict = remember(list) { verdictOf(list) }
    val cur = s.country.cur

    Page(bottom) {
        // r35 Logbook: odometer card, reminders with progress, visits with a spend sentence, the mechanic's list.
        // The floating bar's round button carries + on this page; other bar styles keep it here.
        val barBack = app.waylink.ui.components.LocalBarBack.current
        val plus: (@Composable androidx.compose.foundation.layout.RowScope.() -> Unit)? =
            if (barBack) null else { { CircleBtn("plus", "Add reminder", { act.sheet("svc-edit:new") }) } }
        PageHead("Logbook", "Service", onBack = act::back, action = plus)
        Row(Modifier.fillMaxWidth().card(20.dp).padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                BigValue(f.num(Math.floor(v.odo)), "km", 30f)
                Txt("Odometer now", T.rowSub, c.ink3)
            }
            Btn("Edit", { act.sheet("odo") }, kind = BtnKind.SOFT, icon = "edit", small = true, compact = true)
        }
        if (app.waylink.ui.components.DummyAds.top(s)) app.waylink.ui.components.AdBanner(2, Modifier.padding(top = 12.dp)) { act.sheet(app.waylink.ui.components.DummyAds.REMOVE) }

        Spacer(Modifier.height(20.dp))
        Column(Modifier.fillMaxWidth().card(20.dp, empty = list.isEmpty()).padding(16.dp)) {
            CardTitle("Reminders · most urgent first") { app.waylink.ui.today.HeadNote("Add", icon = "plus") { act.sheet("svc-edit:new") } }
            if (list.isEmpty()) Empty("No reminders yet. Tap + to add one.")
            list.forEachIndexed { i, r ->
                if (i > 0) Box(Modifier.padding(vertical = 12.dp)) { Hairline() }
                val (value, unit) = app.waylink.ui.shell.dueText(r.st, f)
                val tone = when (r.st.status) { app.waylink.core.Due.OVERDUE -> c.red; app.waylink.core.Due.SOON -> c.amber; else -> c.ink }
                Column(Modifier.fillMaxWidth().pressable(label = r.item.name, scale = 0.99f) { act.sheet("svc:${r.item.id}") }) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Txt(r.item.name, T.rowTitle, c.ink, Modifier.weight(1f), maxLines = 1)
                        Spacer(Modifier.width(8.dp))
                        Txt(if (r.st.status == app.waylink.core.Due.OVERDUE) "$value $unit" else "in $value $unit", T.rowSub.copy(fontWeight = FontWeight.Medium), if (tone == c.ink) c.ink3 else tone, maxLines = 1)
                    }
                    Box(Modifier.padding(top = 8.dp).fillMaxWidth().height(6.dp).clip(CircleShape).background(c.inkA(0.08f))) {
                        Box(Modifier.fillMaxWidth(r.st.frac.toFloat().coerceIn(0.03f, 1f)).height(6.dp).clip(CircleShape).background(tone))
                    }
                    Txt(if (r.item.everyKm > 0) "Every ${f.num(r.item.everyKm)} km" else if (r.item.everyDays > 0) "Every ${r.item.everyDays} days" else "Once",
                        T.rowSub.copy(fontSize = 12.5.sp), c.ink3, Modifier.padding(top = 8.dp))
                }
            }
        }

        Spacer(Modifier.height(12.dp))
        val recs = v.records.sortedByDescending { it.date }
        val ads = app.waylink.ui.components.DummyAds.lists(s)
        Column(Modifier.fillMaxWidth().card(20.dp, empty = recs.isEmpty())) {
            Column(Modifier.padding(16.dp)) {
                CardTitle("Workshop visits") { app.waylink.ui.today.HeadNote("Add", icon = "plus") { act.sheet("rec:new") } }
                if (recs.isEmpty()) Empty("Log each visit. A full history helps at resale.")
                recs.forEachIndexed { i, r ->
                    if (ads && i == 3) { Hairline(); app.waylink.ui.components.AdRow(2, start = 0.dp) }
                    if (i > 0) Hairline()
                    Row(
                        Modifier.fillMaxWidth().pressable(label = r.title, scale = 0.99f) { act.sheet("rec:${r.id}") }.padding(vertical = 9.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        IconTile("wrench", size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON)
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                            Txt(r.title, T.rowTitle, c.ink, maxLines = 1)
                            Txt((listOf(r.workshop.substringBefore(",")).filter { it.isNotBlank() } + listOf(dShort(r.date), "${f.short(r.odo)} km")).joinToString(" · "),
                                T.rowSub.copy(fontSize = 12.5.sp), c.ink3, maxLines = 1)
                        }
                        if (r.cost > 0) Txt(cur + f.num(r.cost), T.rowTitle, c.ink, maxLines = 1)
                    }
                }
                app.waylink.core.serviceSpend(v.records)?.let { sp -> SpendChart(sp, cur, f) }
            }
            if (recs.isNotEmpty()) {
                val yr = java.time.LocalDate.now().year
                val thisYear = recs.filter { java.time.Instant.ofEpochMilli(it.date).atZone(java.time.ZoneId.systemDefault()).year == yr }
                val parts = if (thisYear.isEmpty())
                    listOf("$cur${f.num(recs.sumOf { it.cost })}" to true, " spent on service over " to false, plural(recs.size, "workshop visit", "workshop visits") to true, "." to false)
                else listOf("$cur${f.num(thisYear.sumOf { it.cost })}" to true, " spent on service this year over " to false, plural(thisYear.size, "workshop visit", "workshop visits") to true, "." to false)
                val line = c.inkA(0.07f)
                androidx.compose.foundation.text.BasicText(
                    app.waylink.ui.today.sentence(parts, c.ink, c.ink3),
                    Modifier.fillMaxWidth().background(c.inkA(0.045f)).drawBehind {
                        drawLine(line, androidx.compose.ui.geometry.Offset(0f, 0f), androidx.compose.ui.geometry.Offset(size.width, 0f), 1.dp.toPx(),
                            pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
                    }.padding(16.dp),
                    style = T.body.copy(fontSize = 15.sp, lineHeight = 22.sp),
                )
            }
        }

        Spacer(Modifier.height(20.dp))
        Column(Modifier.fillMaxWidth().card(20.dp).padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 2.dp)) {
            CardTitle("For the mechanic") { app.waylink.ui.today.HeadNote("${v.checklist.count { !it.done }} open") }
            v.checklist.forEachIndexed { i, x ->
                if (i > 0) Hairline()
                Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    CheckCircle(x.done, x.text) { act.toggleCheck(x.id) }
                    Txt(
                        x.text, T.body.copy(fontSize = 15.sp, lineHeight = 21.sp, textDecoration = if (x.done) TextDecoration.LineThrough else null),
                        if (x.done) c.ink3 else c.ink, Modifier.weight(1f),
                    )
                    CircleBtn("x", "Remove ${x.text}", { act.deleteCheck(x.id) }, size = 32.dp, flat = true, tint = c.ink2)
                }
            }
            if (v.checklist.isNotEmpty()) Hairline()
            AddCheck(act::addCheck, inset = 0.dp)
        }
    }
}

@Composable
private fun Empty(text: String) =
    Txt(text, T.row.copy(fontSize = 14.5.sp, lineHeight = 21.75.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center), W.c.ink3.copy(alpha = 0.8f), Modifier.fillMaxWidth().padding(horizontal = 22.dp, vertical = 30.dp))

/** The last checklist row: a faint tick and an inline field. Return adds the note and keeps focus. */
@Composable
private fun AddCheck(onAdd: (String) -> Unit, inset: androidx.compose.ui.unit.Dp = 16.dp) {
    val c = W.c
    var text by rememberSaveable { mutableStateOf("") }
    val focus = remember { FocusRequester() }
    Row(Modifier.fillMaxWidth().padding(horizontal = inset, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
        CheckCircleFaint()
        Spacer(Modifier.width(14.dp))
        Box(Modifier.weight(1f)) {
            if (text.isEmpty()) Txt("A rattle, a squeak, a part to fix…", T.body.copy(fontSize = 15.5.sp), c.ink4, maxLines = 1)
            BasicTextField(
                value = text, onValueChange = { text = it.take(80) }, singleLine = true,
                textStyle = T.body.copy(fontSize = 15.5.sp, color = c.ink), cursorBrush = SolidColor(c.accent),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { if (text.isNotBlank()) { onAdd(text); text = "" } }),
                modifier = Modifier.fillMaxWidth().focusRequester(focus).semantics { contentDescription = "Add a note for the mechanic" },
            )
        }
    }
}

@Composable
private fun CheckCircleFaint() =
    Box(Modifier.size(24.dp).border(1.5.dp, W.c.ink4.copy(alpha = 0.6f), CircleShape))

private fun clip(t: String, n: Int) = if (t.length > n) t.take(n - 1).trimEnd() + "…" else t


/** Service spend as bars (by month or year), with the total and cost per km. */
@Composable
private fun SpendChart(sp: app.waylink.core.Spend, cur: String, f: app.waylink.core.Fmt) {
    val c = W.c
    val max = sp.buckets.maxOf { it.second }.coerceAtLeast(1.0)
    val accent = c.accent; val track = c.inkA(0.06f)
    Column(Modifier.padding(top = 12.dp).fillMaxWidth().clip(androidx.compose.foundation.shape.RoundedCornerShape(20.dp)).background(c.card).padding(16.dp)) {
        Row(verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f)) {
                Txt(if (sp.monthly) "Spend by month" else "Spend by year", T.eyebrow, c.ink3)
                Txt(cur + f.num(sp.total), T.big(28f), c.ink)
            }
            sp.perKm?.let { Txt("$cur${f.num(it, 2)} per km", T.rowSub, c.ink3) }
        }
        Spacer(Modifier.height(14.dp))
        Row(Modifier.fillMaxWidth().height(110.dp), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.Bottom) {
            sp.buckets.forEach { (_, v) ->
                androidx.compose.foundation.Canvas(Modifier.weight(1f).fillMaxHeight().semantics { contentDescription = cur + f.num(v) }) {
                    val r = androidx.compose.ui.geometry.CornerRadius(6.dp.toPx())
                    drawRoundRect(track, cornerRadius = r)
                    val h = (size.height * (v / max)).toFloat()
                    if (v > 0) drawRoundRect(accent, topLeft = androidx.compose.ui.geometry.Offset(0f, size.height - h), size = androidx.compose.ui.geometry.Size(size.width, h), cornerRadius = r)
                }
            }
        }
        Spacer(Modifier.height(6.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            sp.buckets.forEach { (k, _) -> Txt(k, T.rowSub.copy(fontSize = 10.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center), c.ink3, Modifier.weight(1f), maxLines = 1) }
        }
    }
}
