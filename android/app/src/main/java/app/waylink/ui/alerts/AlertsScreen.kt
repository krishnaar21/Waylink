package app.waylink.ui.alerts

import app.waylink.ui.components.swipeSides
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.graphics.graphicsLayer
import app.waylink.ui.components.rowPress
import androidx.compose.foundation.layout.offset
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.graphics.Color
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.core.AppState
import app.waylink.core.Fmt
import app.waylink.core.InboxItem
import app.waylink.core.dShort
import app.waylink.core.inbox
import app.waylink.core.plural
import app.waylink.core.shortName
import app.waylink.core.tShort
import app.waylink.data.LinkState
import app.waylink.data.Live
import app.waylink.ui.components.Btn
import app.waylink.ui.components.BtnKind
import app.waylink.ui.components.Chip
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.Ic
import app.waylink.ui.components.IconTile
import app.waylink.ui.components.Input
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.ListRow
import app.waylink.ui.components.Opill
import app.waylink.ui.components.Page
import app.waylink.ui.components.SectionGap
import app.waylink.ui.components.SectionHead
import app.waylink.ui.components.Switch
import app.waylink.ui.components.Txt
import app.waylink.ui.components.card
import app.waylink.ui.components.pressable
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

interface AlertsActions {
    fun go(target: String)
    fun sheet(key: String)
    fun help(key: String)
    fun toggle(key: String)
    fun relay(kind: String, name: String)
    fun press(kind: String)
    /** Sounds: a click for a tab tap, a swipe for a sideways swipe. */
    fun clickSound() {}
    fun swipeSound(dir: Int) {}
}

/** The Alerts tab, a port of alerts() in web-v0/js/views.js: Status (what needs you) and Notifications. */
@Composable
fun AlertsScreen(s: AppState, live: Live, act: AlertsActions, bottom: Dp, startTab: String = "needs", onBack: (() -> Unit)? = null) {
    val c = W.c
    val f = remember(s.country.locale) { Fmt(s.country.locale) }
    val needs = remember(s) { inbox(s, f).filter { it.icon != "missed" && it.icon != "chat" } }
    val n = s.alerts.missed.size + s.alerts.wa.size
    val ctx = LocalContext.current
    val zone = ZoneId.systemDefault()
    val today = LocalDate.now(zone)
    fun dayName(ts: Long): String = when (Instant.ofEpochMilli(ts).atZone(zone).toLocalDate()) { today -> "Today"; today.minusDays(1) -> "Yesterday"; else -> dShort(ts) }
    // r35 Alerts: one header (the bar's circle is the way back), then cards with their titles inside.
    Page(bottom) { androidx.compose.runtime.CompositionLocalProvider(app.waylink.ui.components.LocalBigRowIcons provides true) {
        app.waylink.ui.components.PageHead("Alerts", "Calls, chats and texts", onBack = onBack) {
            if (n > 0) app.waylink.ui.components.LinkText("Clear", { act.sheet(if (s.alerts.missed.isEmpty()) "clear:clear-wa" else "clear:clear-missed") })
        }
        if (needs.isNotEmpty()) {
            Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
                app.waylink.ui.today.CardTitle("Needs you") {
                    Box(Modifier.heightIn(min = 20.dp).widthIn(min = 20.dp).clip(CircleShape).background(c.red).padding(horizontal = 7.dp), contentAlignment = Alignment.Center) {
                        Txt("${needs.size}", T.rowSub.copy(fontSize = 11.5.sp, fontWeight = FontWeight.Bold), Color.White)
                    }
                }
                needs.forEachIndexed { i, x ->
                    if (i > 0) Hairline()
                    AlertRow(x.icon, x.title, x.desc, if (x.tone == "red") c.red else c.ink3, { act.go(x.go) }) { Ic("chev", size = 15.dp, tint = c.ink4) }
                }
            }
            Spacer(Modifier.height(12.dp))
        }
        // What reached the bike, newest first.
        val log = s.alerts.log.take(30)
        Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
            app.waylink.ui.today.CardTitle(if (log.isEmpty()) "Recent" else dayName(log[0].ts)) { Txt("${f.short(s.alerts.sent.toDouble())} sent", T.rowSub, c.ink3) }
            s.alerts.missed.lastOrNull()?.let { last ->
                val k = s.alerts.missed.size
                AlertRow("missed", shortName(last.name), "${if (k == 1) "Missed call" else "$k missed calls"} · ${tShort(last.ts)}", c.red, { act.sheet("alert-item:missed|${last.ts}|${last.name}") }) {
                    Box(Modifier.size(38.dp).clip(CircleShape).background(c.inkA(0.06f)).pressable(label = "Open the Phone app", scale = 0.9f) {
                        runCatching { ctx.startActivity(Intent(Intent.ACTION_DIAL)) }
                    }, contentAlignment = Alignment.Center) { Ic("phone", size = 16.dp, tint = c.ink) }
                }
            }
            s.alerts.wa.lastOrNull()?.let { w ->
                if (s.alerts.missed.isNotEmpty()) Hairline()
                val k = s.alerts.wa.size
                val openWa = {
                    // With WhatsApp and WhatsApp Business both on the phone, the first tap asks which one; the answer sticks.
                    if (app.waylink.data.WhatsApps.mustAsk(ctx, s.settings.waApp)) act.sheet("wa-pick")
                    else app.waylink.data.WhatsApps.intent(ctx, s.settings.waApp)?.let { runCatching { ctx.startActivity(it) } }
                    Unit
                }
                AlertRow("chat", shortName(w.name), "${if (k == 1) "WhatsApp message" else "$k WhatsApp messages"} · ${tShort(w.ts)}", c.ink3, openWa) {
                    Box(Modifier.size(38.dp).clip(CircleShape).background(c.inkA(0.06f)).pressable(label = "Open WhatsApp", scale = 0.9f, onClick = openWa), contentAlignment = Alignment.Center) {
                        Ic("chat", size = 16.dp, tint = c.ink)
                    }
                }
            }
            log.forEachIndexed { i, x ->
                if (i > 0 || n > 0) Hairline()
                val (ic, what, _) = NT[x.kind] ?: NT.getValue("call")
                AlertRow(ic, if (x.kind == "button") "Handlebar" else shortName(x.name), "$what · ${if (dayName(x.ts) == "Today") tShort(x.ts) else dShort(x.ts)}", c.ink3, { act.sheet("alert-item:${x.kind}|${x.ts}|${x.name}") }) {}
            }
            if (log.isEmpty() && n == 0) Txt("Nothing has reached your bike yet.", T.rowSub, c.ink3, Modifier.padding(vertical = 6.dp))
        }

        if (!s.vehicle.display) {
            Spacer(Modifier.height(12.dp))
            Txt("${app.waylink.core.vehicleTitle(s)} has no Bluetooth display. Turn it on in Garage if it has one.",
                T.rowSub.copy(fontSize = 14.sp, lineHeight = 21.sp), c.ink3, Modifier.fillMaxWidth().card(20.dp).padding(16.dp))
        } else {
            val a = s.settings.alerts
            // Calls and WhatsApp are read from the phone's notifications, the same access live turns use.
            if (app.waylink.core.Platform.caps.readNavApps) {
                val tick = app.waylink.ui.route.rememberResumeTick()
                val allowed = remember(tick) { app.waylink.data.NavFeed.allowed(ctx) }
                if (!allowed) {
                    Spacer(Modifier.height(12.dp))
                    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(c.tintAmber).pressable(label = "Allow notification access") { act.sheet("navaccess") }
                        .padding(horizontal = 16.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Ic("bell", size = 18.dp, tint = c.ink2)
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Txt("Calls, chats and texts need notification access", T.row.copy(fontWeight = FontWeight.SemiBold), c.ink)
                            Txt("Waylink reads only the caller or sender name. Tap to allow.", T.rowSub, c.ink2)
                        }
                        Ic("chev", size = 15.dp, tint = c.ink3)
                    }
                }
            }
            Spacer(Modifier.height(20.dp))
            Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
                app.waylink.ui.today.CardTitle("Show on the bike") {
                    Box(Modifier.size(22.dp).pressable(label = "About showing alerts") { act.help("showbike") }, contentAlignment = Alignment.Center) { Ic("info", size = 15.dp, tint = c.ink3) }
                }
                AlertRow("phone", "Phone calls", "Caller name and missed calls", c.ink3, { act.toggle("calls") }) { Switch(a.calls, "Phone calls", { act.toggle("calls") }) }
                Hairline()
                AlertRow("waCall", "WhatsApp calls", "Caller name while ringing", c.ink3, { act.toggle("waCalls") }) { Switch(a.waCalls, "WhatsApp calls", { act.toggle("waCalls") }) }
                Hairline()
                AlertRow("chat", "WhatsApp messages", "Sender name and count", c.ink3, { act.toggle("waMsgs") }) { Switch(a.waMsgs, "WhatsApp messages", { act.toggle("waMsgs") }) }
                Hairline()
                AlertRow("mail", "Text messages", "Sender name, never the text", c.ink3, { act.toggle("sms") }) { Switch(a.sms, "Text messages", { act.toggle("sms") }) }
            }
            Spacer(Modifier.height(20.dp))
            Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
                app.waylink.ui.today.CardTitle("Handlebar")
                AlertRow("hand", s.model.connect?.button ?: "Mode (M) button", "Answers and declines calls", c.ink3, { act.sheet("handlebar") }) { Ic("chev", size = 15.dp, tint = c.ink4) }
            }
            Spacer(Modifier.height(12.dp))
            var name by rememberSaveable { mutableStateOf("Rohan") }
            Column(Modifier.fillMaxWidth().card(20.dp).padding(16.dp)) {
                app.waylink.ui.today.CardTitle("Test the display") { Txt(if (live.link == LinkState.CONNECTED) "Linked" else "Not linked", T.rowSub, c.ink3) }
                Input(name, { name = it }, placeholder = "Rohan", label = "Name", maxLength = 32)
                Spacer(Modifier.height(12.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Btn("Ring", { act.relay("ring", name) }, Modifier.weight(1f), kind = BtnKind.SOFT, small = true)
                    Btn("Missed", { act.relay("missed", name) }, Modifier.weight(1f), kind = BtnKind.SOFT, small = true)
                    Btn("Chat", { act.relay("wa", name) }, Modifier.weight(1f), kind = BtnKind.SOFT, small = true)
                }
            }
        }
    } }
}

/** An r35 alert row: grey icon tile, name and a line under it, one control on the right. */
@Composable
private fun AlertRow(icon: String, title: String, sub: String, subColor: Color, onClick: () -> Unit, trailing: @Composable () -> Unit) {
    val c = W.c
    Row(
        Modifier.fillMaxWidth().pressable(label = "$title, $sub", scale = 0.99f, onClick = onClick).padding(vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        IconTile(icon, size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            Txt(title, T.rowTitle, c.ink, maxLines = 1)
            Txt(sub, T.rowSub.copy(fontSize = 12.5.sp), subColor, maxLines = 1)
        }
        trailing()
    }
}

@Composable
private fun LTab(label: String, count: Int, on: Boolean, onClick: () -> Unit) {
    val c = W.c
    Column(Modifier.width(IntrinsicSize.Max).semantics { selected = on }.pressable(label = label, role = Role.Tab, onClick = onClick), horizontalAlignment = Alignment.Start) {
        Row(Modifier.padding(top = 10.dp, bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Txt(label, T.body.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, lineHeight = 15.sp), if (on) c.ink else c.ink3)
            if (count > 0) {
                Spacer(Modifier.width(6.dp))
                Box(Modifier.height(18.dp).widthIn(min = 18.dp).clip(RoundedCornerShape(9.dp)).background(c.red).padding(horizontal = 5.dp), contentAlignment = Alignment.Center) {
                    Txt("$count", T.chip.copy(fontSize = 11.sp, lineHeight = 11.sp), if (c.dark) c.bg else androidx.compose.ui.graphics.Color.White)
                }
            }
        }
        Box(Modifier.height(2.5.dp).then(if (on) Modifier.fillMaxWidth().clip(RoundedCornerShape(2.dp)).background(c.ink) else Modifier))
    }
}

@Composable
private fun NeedRow(x: InboxItem, onClick: () -> Unit) {
    val c = W.c
    val hot = x.tone == "red"
    Row(Modifier.fillMaxWidth().rowPress(label = x.title, onClick = onClick).padding(horizontal = 16.dp, vertical = 13.dp), verticalAlignment = Alignment.CenterVertically) {
        IconTile(x.icon, size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON, bg = c.inkA(0.06f), tint = c.ink2) // neutral tiles; the Overdue pill carries the colour
        Spacer(Modifier.width(14.dp))
        Column(Modifier.weight(1f)) {
            Txt(x.title, T.body.copy(lineHeight = 22.4.sp), c.ink, maxLines = 2)
            Row(Modifier.padding(top = 3.dp), verticalAlignment = Alignment.CenterVertically) {
                val late = hot && x.desc.endsWith(" overdue")
                if (late) { Opill(); Spacer(Modifier.width(6.dp)) }
                Txt(if (late) x.desc.removeSuffix(" overdue") + " late" else x.desc, T.row.copy(lineHeight = 20.3.sp), c.ink3, maxLines = 1)
            }
        }
        Ic("chev", size = 15.dp, tint = c.ink3)
    }
}

@Composable
private fun CountRow(icon: String, label: String, n: Int, f: Fmt, clearKey: String, act: AlertsActions, openLabel: String, openIcon: String, open: (android.content.Context) -> Intent?) {
    val c = W.c
    val ctx = LocalContext.current
    ListRow(label, if (n > 0) "${f.short(n.toDouble())} on your bike" else "None waiting", icon, chevron = false, trailing = {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (n > 0) Txt("Clear", T.buttonSm, c.ink2,
                Modifier.clip(RoundedCornerShape(12.dp)).pressable(label = "Clear $label") { act.sheet(clearKey) }.padding(horizontal = 10.dp, vertical = 8.dp))
            Box(
                Modifier.size(40.dp).clip(CircleShape).background(c.raised).border(1.dp, c.line, CircleShape)
                    .pressable(label = openLabel) { open(ctx)?.let { runCatching { ctx.startActivity(it) } } },
                contentAlignment = Alignment.Center,
            ) { Ic(openIcon, size = 16.dp, tint = c.ink) }
        }
    })
}

internal val NT = mapOf(
    "wa" to Triple("chat", "WhatsApp message", "Shown on your bike"),
    "missed" to Triple("missed", "Missed call", "Count sent to your bike"),
    "call" to Triple("phone", "Incoming call", "Name shown on your bike"),
    "button" to Triple("hand", "Handlebar button", "Pressed on the bike"),
    "sms" to Triple("mail", "Text message", "Shown on your bike"),
    "reply" to Triple("chat", "Auto-reply sent", "You were riding"),
)

/** What reached the bike, newest first, grouped by day. */
@Composable
private fun Feed(s: AppState) {
    val c = W.c
    val log = s.alerts.log.take(30)
    if (log.isEmpty()) {
        app.waylink.ui.components.EmptyCard("No notifications yet.")
        return
    }
    val zone = ZoneId.systemDefault()
    val today = LocalDate.now(zone)
    var lastDay = ""
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        log.forEach { x ->
            val d = Instant.ofEpochMilli(x.ts).atZone(zone).toLocalDate()
            val day = when (d) { today -> "Today"; today.minusDays(1) -> "Yesterday"; else -> dShort(x.ts) }
            if (day != lastDay) {
                Txt(day, T.rowSub.copy(fontWeight = FontWeight.SemiBold), c.ink3, Modifier.padding(start = 4.dp, end = 4.dp, top = if (lastDay.isEmpty()) 0.dp else 8.dp))
                lastDay = day
            }
            val (ic, what, sub) = NT[x.kind] ?: NT.getValue("call")
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(c.card).border(1.dp, c.line, RoundedCornerShape(20.dp)).padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.Top,
            ) {
                IconTile(ic, size = app.waylink.ui.components.TILE, radius = app.waylink.ui.components.TILE_R, iconSize = app.waylink.ui.components.TILE_ICON)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Row {
                        Txt(if (x.kind == "button") "Handlebar" else shortName(x.name), T.body.copy(fontSize = 15.sp, fontWeight = FontWeight.SemiBold, lineHeight = 22.sp), c.ink, Modifier.weight(1f), maxLines = 1)
                        Txt(tShort(x.ts), T.rowSub.copy(fontSize = 12.5.sp), c.ink3)
                    }
                    Txt("$what · $sub", T.row.copy(fontSize = 13.5.sp), c.ink3, Modifier.padding(top = 2.dp), maxLines = 1)
                }
            }
        }
    }
}
