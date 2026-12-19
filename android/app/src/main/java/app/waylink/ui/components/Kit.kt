package app.waylink.ui.components

import androidx.compose.runtime.getValue
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.layout.offset
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.scale
import android.app.DatePickerDialog
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.core.dFull
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/* Shared pieces for the inner pages and sheets: page scaffold, lists, chips, checks, date fields. */

/**
 * How far a page may run past the screen and still not scroll. The last 90 dp of every page is empty room under
 * the tab bar, so an overflow within ~72 dp only spills blank space (less the tab bar's fade); scrolling it would
 * just collapse the header for nothing.
 */
@Composable
fun nearFitPx(): Int = with(androidx.compose.ui.platform.LocalDensity.current) { 72.dp.roundToPx() }

/** A scrolling page under the status bar with the tab bar's room at the bottom. Its [PageHead] sticks, small, once it scrolls. */
@Composable
fun Page(bottom: Dp, content: @Composable ColumnScope.() -> Unit) {
    val scroll = rememberScrollState()
    val head = remember { StickyHead() }
    Box(Modifier.fillMaxSize()) {
        CompositionLocalProvider(LocalSticky provides head) {
            Column(
                Modifier.fillMaxSize().imePadding().rise().verticalScroll(scroll, enabled = scroll.maxValue > app.waylink.ui.components.nearFitPx())
                    .windowInsetsPadding(WindowInsets.statusBars).windowInsetsPadding(WindowInsets.navigationBars)
                    .padding(start = 16.dp, end = 16.dp, top = 20.dp, bottom = bottom + 40.dp), // room for the tab bar and a little air; more read as empty space (Krishna, 2026-12-12)
                content = content,
            )
        }
        StickyBar(scroll, head)
    }
}

/** What the stuck header shows: the page's title, its back button, its end action and anything pinned below (tabs). */
class StickyHead {
    var title by mutableStateOf<String?>(null)
    var onBack by mutableStateOf<(() -> Unit)?>(null)
    var end by mutableStateOf<(@Composable RowScope.() -> Unit)?>(null)
    var below by mutableStateOf<(@Composable () -> Unit)?>(null)
}

val LocalSticky = staticCompositionLocalOf<StickyHead?> { null }

/** The floating bar shows a back circle on inner pages, so page headers drop their own back button (Krishna, 2026-12-12). */
val LocalBarBack = androidx.compose.runtime.compositionLocalOf { false }

/** Lets a page with its own header fill the stuck header (Today, Alerts). */
@Composable
fun StickyInfo(title: String?, onBack: (() -> Unit)? = null, end: (@Composable RowScope.() -> Unit)? = null, below: (@Composable () -> Unit)? = null) {
    val h = LocalSticky.current ?: return
    SideEffect { h.title = title; h.onBack = onBack; h.end = end; h.below = below }
}

/**
 * .pagehead.stuck: once the page scrolls 6 px, the header sits over it on the page colour with a hairline under it,
 * the title down to 22 and the subtitle gone. The status bar stays readable over a scrolled page.
 */
@Composable
fun BoxScope.StickyBar(scroll: ScrollState, head: StickyHead) {
    val c = W.c
    val density = LocalDensity.current
    val stuck by remember { derivedStateOf { scroll.value > with(density) { 6.dp.toPx() } } }
    val a by animateFloatAsState(if (stuck) 1f else 0f, tween(250), label = "stuck")
    if (a <= 0f) return
    val bg = c.bg
    // Solid page colour with the same half-point hairline the tab bar has, so the header reads as a bar while scrolling.
    val line = c.inkA(0.09f)
    Column(
        Modifier.align(Alignment.TopStart).fillMaxWidth().graphicsLayer { alpha = a }
            .drawBehind {
                drawRect(bg)
                val w = 0.5.dp.toPx()
                drawRect(line, topLeft = androidx.compose.ui.geometry.Offset(0f, size.height - w), size = androidx.compose.ui.geometry.Size(size.width, w))
            }
            .windowInsetsPadding(WindowInsets.statusBars)
            .padding(start = 20.dp, end = 20.dp, top = 8.dp, bottom = 10.dp),
    ) {
        val back = head.onBack.takeIf { !LocalBarBack.current }
        val title = head.title
        if (back != null) {
            Row(Modifier.fillMaxWidth().height(44.dp), verticalAlignment = Alignment.CenterVertically) {
                CircleBtn("back", "Back", back)
                Spacer(Modifier.weight(1f))
                head.end?.invoke(this)
            }
            if (title != null) { Spacer(Modifier.height(6.dp)); Txt(title, T.title.copy(fontSize = 22.sp, lineHeight = 26.sp), c.ink, Modifier.padding(start = 12.dp), maxLines = 1) }
        } else if (title != null) {
            Row(Modifier.fillMaxWidth().heightIn(min = 44.dp), verticalAlignment = Alignment.CenterVertically) {
                // The stuck title keeps the big title's line: 16 inside the card edge, 32 from the screen (Krishna, 12-19).
                Txt(title, T.title.copy(fontSize = 22.sp, lineHeight = 26.sp), c.ink, Modifier.weight(1f).padding(start = 12.dp), maxLines = 1)
                head.end?.invoke(this)
            }
        }
        head.below?.let { Spacer(Modifier.height(8.dp)); it() }
    }
}

/**
 * .stagger > * { animation: rise .55s var(--spring) }: content settles up 10 dp as a page opens.
 * (The web staggers each block by 35 ms; here the page rises as one, which reads the same at this distance.)
 */
@Composable
fun Modifier.rise(): Modifier {
    val p = androidx.compose.runtime.remember { androidx.compose.animation.core.Animatable(0f) }
    androidx.compose.runtime.LaunchedEffect(Unit) { p.animateTo(1f, androidx.compose.animation.core.tween(550, easing = app.waylink.ui.theme.Spring)) }
    return this.then(Modifier.graphicsLayer { translationY = (1f - p.value) * 10.dp.toPx() })
}

/** .pagehead: optional back and action circles, then the title and its grey subtitle. */
@Composable
fun PageHead(title: String, sub: String?, onBack: (() -> Unit)? = null, action: (@Composable RowScope.() -> Unit)? = null) {
    val c = W.c
    @Suppress("NAME_SHADOWING") val onBack = onBack.takeIf { !LocalBarBack.current }
    StickyInfo(title, onBack, action)
    // Widgets header (r35, Krishna 2026-12-13): a small grey line over the title, the page's one action on the right.
    if (onBack != null) {
        CircleBtn("back", "Back", onBack)
        Spacer(Modifier.height(14.dp))
    }
    // Title starts where card content starts, 16 inside the card edge; no grey line over it (Krishna, 12-13).
    // The row is as tall as the title, so a round action never pushes the cards down: every page has the same title-to-card gap (Krishna, 12-13).
    Row(Modifier.fillMaxWidth().height(31.dp).padding(start = 16.dp, end = 6.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Column(Modifier.weight(1f)) {
            Txt(title, T.title.copy(fontSize = 26.sp, lineHeight = 31.sp), c.ink, Modifier.semantics { heading() })
        }
        if (action != null) Row(Modifier.wrapContentHeight(unbounded = true), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) { action() }
    }
    Spacer(Modifier.height(20.dp))
}

/** Space between page sections (.section margin-top: 30px). */
@Composable
fun SectionGap() = Spacer(Modifier.height(30.dp))

/** A hairline divider, inset from the left like .row + .row::before. */
@Composable
fun Hairline(start: Dp = 0.dp) {
    // Dashed and lighter inside cards (Krishna, 2026-12-13).
    val line = W.c.line.copy(alpha = W.c.line.alpha * 0.75f)
    val wRows = LocalWRows.current
    androidx.compose.foundation.Canvas(Modifier.fillMaxWidth().padding(start = if (wRows) 0.dp else start).height(1.dp)) {
        drawLine(line, androidx.compose.ui.geometry.Offset(0f, size.height / 2), androidx.compose.ui.geometry.Offset(size.width, size.height / 2),
            strokeWidth = 1.dp.toPx(), pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
    }
}

/** .list / .rows: a card whose children are separated by inset hairlines. */
@Composable
fun ListCard(modifier: Modifier = Modifier, flat: Boolean = false, rows: Boolean = false, title: String? = null, content: @Composable ColumnScope.() -> Unit) {
    if (rows || title != null) {
        // r35 widget card (.w + .w-rows): 16 inside, an optional grey title, rows flush with full-width dashed lines.
        Column(modifier.fillMaxWidth().card(if (flat) 16.dp else 20.dp).padding(start = 16.dp, end = 16.dp, top = if (title != null) 16.dp else 5.dp, bottom = 5.dp)) {
            // The title's 10 below plus a row's 11 on top would be 21; the mock has 10.
            if (title != null) Box(Modifier.layout { m, k -> val pl = m.measure(k); layout(pl.width, (pl.height - 11.dp.roundToPx()).coerceAtLeast(0)) { pl.place(0, 0) } }) {
                app.waylink.ui.today.CardTitle(title)
            }
            androidx.compose.runtime.CompositionLocalProvider(LocalWRows provides true) { content() }
        }
    } else {
        Column(modifier.fillMaxWidth().card(if (flat) 16.dp else 20.dp), content = content)
    }
}

/** .li: icon tile, title and description, and an end value with a chevron. */
@Composable
fun ListRow(
    title: String,
    desc: String? = null,
    icon: String? = null,
    end: String? = null,
    danger: Boolean = false,
    chevron: Boolean = true,
    onClick: (() -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
    /** One type step down, for long option lists in a sheet. */
    compact: Boolean = false,
    /** A colour for the icon tile (tinted fill, coloured icon), like iPhone Settings. */
    tone: Color? = null,
) {
    val c = W.c
    if (LocalWRows.current) {
        // Widget rows: the same tile, type and spacing as the classic rows, so every list card reads alike (Krishna,
        // 12-13: the Recent card looked odd beside the card above it); only the card's own side padding differs.
        Row(
            Modifier.fillMaxWidth().then(if (onClick != null) Modifier.rowPress(label = title, onClick = onClick) else Modifier)
                .padding(vertical = 12.dp).heightIn(min = 36.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (icon != null) {
                IconTile(icon, size = TILE, radius = TILE_R, iconSize = TILE_ICON, bg = if (danger) c.tintRed else c.inkA(0.06f), tint = if (danger) c.red else c.ink2)
                Spacer(Modifier.width(14.dp))
            }
            Column(Modifier.weight(1f)) {
                Txt(title, T.body.copy(lineHeight = 22.4.sp), if (danger) c.red else c.ink, maxLines = 2)
                if (desc != null) Txt(desc, T.row.copy(lineHeight = 20.3.sp), c.ink3, Modifier.padding(top = 3.dp), maxLines = 2)
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                if (end != null) Txt(end, T.row.copy(fontSize = 15.sp), c.ink3, Modifier.padding(start = 8.dp), maxLines = 1)
                trailing?.invoke()
                if (onClick != null && chevron) Ic("chev", size = 15.dp, tint = c.ink3)
            }
        }
        return
    }
    Row(
        Modifier.fillMaxWidth().then(if (onClick != null) Modifier.rowPress(label = title, onClick = onClick) else Modifier)
            .padding(horizontal = 16.dp, vertical = 13.dp).heightIn(min = 36.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            // With a second line, the tile is as tall as the two lines of text, so the row looks balanced (Krishna, 2026-12-12).
            IconTile(
                icon, size = TILE, radius = TILE_R, iconSize = TILE_ICON,
                bg = if (danger) c.tintRed else c.inkA(0.06f), tint = if (danger) c.red else c.ink2, // grey icons on cards (Krishna, 2026-12-13)
            )
            Spacer(Modifier.width(14.dp))
        }
        Column(Modifier.weight(1f)) {
            Txt(title, if (compact) T.body.copy(fontSize = 15.sp, lineHeight = 21.sp) else T.body.copy(lineHeight = 22.4.sp), if (danger) c.red else c.ink, maxLines = 2)
            if (desc != null) Txt(desc, if (compact) T.row.copy(fontSize = 13.sp, lineHeight = 18.5.sp) else T.row.copy(lineHeight = 20.3.sp), c.ink3, Modifier.padding(top = 3.dp), maxLines = 2)
        }
        if (end != null) Txt(end, T.row.copy(fontSize = 15.sp), c.ink3, Modifier.padding(start = 8.dp), maxLines = 1)
        trailing?.invoke()
        if (onClick != null && chevron) {
            Spacer(Modifier.width(6.dp))
            Ic("chev", size = 15.dp, tint = c.ink3)
        }
    }
}

/** One icon tile size across the app (Krishna, 12-13): every row's grey tile is 44 with a 21 icon. */
val TILE = 44.dp
val TILE_R = 13.dp
val TILE_ICON = 21.dp

/** .chip: a 38 tall pill. [on] fills it with ink. */
@Composable
fun Chip(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, icon: String? = null, on: Boolean = false) {
    val c = W.c
    val shape = RoundedCornerShape(999.dp)
    Row(
        modifier.height(38.dp).clip(shape).background(if (on) c.ink else c.raised)
            .then(if (on) Modifier else Modifier.border(1.dp, c.line, shape))
            .pressable(label = text, scale = 0.95f, onClick = onClick).padding(horizontal = 15.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (icon != null) Ic(icon, size = 14.dp, tint = if (on) c.bg else c.ink)
        Txt(text, T.row.copy(fontSize = 14.5.sp), if (on) c.bg else c.ink, maxLines = 1)
    }
}

/** .opill: the small red "Overdue" tag. */
@Composable
fun Opill(text: String = "Overdue") {
    val c = W.c
    Txt(text, T.chip.copy(fontSize = 11.5.sp, lineHeight = 17.sp), c.red, Modifier.clip(RoundedCornerShape(999.dp)).background(c.tintRed).padding(horizontal = 7.dp, vertical = 1.dp))
}

/** .check: a round tick box. */
@Composable
fun CheckCircle(on: Boolean, label: String, onClick: () -> Unit) {
    val c = W.c
    Box(
        Modifier.size(24.dp).clip(CircleShape).then(if (on) Modifier.background(c.ink) else Modifier.border(1.5.dp, c.ink4, CircleShape))
            .semantics { stateDescription = if (on) "Done" else "Not done" }
            .pressable(label = label, role = Role.Checkbox, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { if (on) Ic("check", size = 13.dp, tint = c.bg) }
}

/** .switch: 46 × 28 track with a sliding knob. */
@Composable
fun Switch(on: Boolean, label: String, onToggle: () -> Unit, enabled: Boolean = true) {
    // .switch: 50 × 30 at 95 %, radius 10; a white 24 dp thumb with radius 8 slides 20 dp.
    // Off, the thumb carries a small grey ring; on, a short accent bar.
    val c = W.c
    val x by androidx.compose.animation.core.animateDpAsState(if (on) 20.dp else 0.dp, androidx.compose.animation.core.tween(320, easing = app.waylink.ui.theme.Spring), label = "sw")
    val bg by androidx.compose.animation.animateColorAsState(if (on) c.accent else c.segOff, androidx.compose.animation.core.tween(250), label = "swbg")
    val shape = RoundedCornerShape(10.dp)
    Box(
        Modifier.scale(0.95f).width(50.dp).height(30.dp).clip(shape).background(bg)
            .semantics { stateDescription = if (on) "On" else "Off" }
            .pressable(enabled = enabled, label = label, role = Role.Switch, onClick = onToggle)
            .then(if (enabled) Modifier else Modifier.alpha(0.4f)),
    ) {
        Box(
            Modifier.offset(x = 3.dp + x, y = 3.dp).size(24.dp)
                .shadow(1.5.dp, RoundedCornerShape(8.dp)).clip(RoundedCornerShape(8.dp)).background(Color.White),
            contentAlignment = Alignment.Center,
        ) {
            if (on) Box(Modifier.width(2.5.dp).height(9.dp).clip(RoundedCornerShape(2.dp)).background(c.accent))
            else Box(Modifier.size(8.dp).border(2.dp, Color(0xFFA29C92), CircleShape))
        }
    }
}

/** Two fields side by side (.two). */
@Composable
fun Two(left: @Composable (Modifier) -> Unit, right: @Composable (Modifier) -> Unit) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        left(Modifier.weight(1f))
        right(Modifier.weight(1f))
    }
}

/** A labelled field with the web's spacing (.field margin-top: 18px). */
@Composable
fun FormField(label: String, modifier: Modifier = Modifier, content: @Composable () -> Unit) =
    Field(label, modifier.padding(top = 18.dp), content)

/** .hint: small grey help under a field. */
@Composable
fun Hint(text: String) = Txt(text, T.row.copy(fontSize = 13.5.sp, lineHeight = 21.sp), W.c.ink3, Modifier.padding(top = 10.dp, start = 16.dp, end = 16.dp))

/** A date input: looks like the other inputs and opens the system date picker. */
@Composable
fun DateField(value: Long, onChange: (Long) -> Unit, modifier: Modifier = Modifier, label: String = "Date", max: Long? = null) {
    val ctx = LocalContext.current
    val zone = ZoneId.systemDefault()
    Select(dFull(value), {
        val d = Instant.ofEpochMilli(value).atZone(zone).toLocalDate()
        DatePickerDialog(ctx, { _, y, m, day ->
            // Keep the time of day; only the date changes.
            val t = Instant.ofEpochMilli(value).atZone(zone).toLocalTime()
            onChange(LocalDate.of(y, m + 1, day).atTime(t).atZone(zone).toInstant().toEpochMilli())
        }, d.year, d.monthValue - 1, d.dayOfMonth).apply { if (max != null) datePicker.maxDate = max }.show()
    }, modifier, label = "$label, ${dFull(value)}", icon = "cal")
}

/** Parses a number typed by hand; commas and spaces are ignored. */
fun parseNum(s: String): Double? = s.replace(",", "").replace(" ", "").toDoubleOrNull()?.takeIf { it.isFinite() }

/** A whole number for an input, without ".0". */
fun numText(n: Double?): String = when {
    n == null -> ""
    n == Math.floor(n) && kotlin.math.abs(n) < 1e15 -> n.toLong().toString()
    else -> n.toString()
}

/** A date-and-time input (datetime-local): picks the date, then the time. */
@Composable
fun DateTimeField(value: Long, onChange: (Long) -> Unit, modifier: Modifier = Modifier, label: String = "Date and time", max: Long? = null) {
    val ctx = LocalContext.current
    val zone = ZoneId.systemDefault()
    val at = Instant.ofEpochMilli(value).atZone(zone)
    val text = "${dFull(value)}, ${String.format(java.util.Locale.ENGLISH, "%d:%02d %s", (at.hour + 11) % 12 + 1, at.minute, if (at.hour < 12) "am" else "pm")}"
    Select(text, {
        val d = at.toLocalDate()
        DatePickerDialog(ctx, { _, y, m, day ->
            android.app.TimePickerDialog(ctx, { _, h, min ->
                onChange(LocalDate.of(y, m + 1, day).atTime(h, min).atZone(zone).toInstant().toEpochMilli())
            }, at.hour, at.minute, android.text.format.DateFormat.is24HourFormat(ctx)).show()
        }, d.year, d.monthValue - 1, d.dayOfMonth).apply { if (max != null) datePicker.maxDate = max }.show()
    }, modifier, label = "$label, $text", icon = "cal")
}
