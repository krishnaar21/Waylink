package app.waylink.ui.components

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W

/* Building blocks that mirror the web app's shared classes: .card, .btn, .circle, .eyebrow, .big + .unit, .segs. */

/** An icon from the web app's set, by its web name ("wrench", "chev", "bt"…). */
@Composable
fun Ic(name: String, modifier: Modifier = Modifier, size: Dp = 20.dp, tint: Color = W.c.ink2, look: String? = null) {
    val id = (when (look ?: app.waylink.ui.theme.Looks.icons) { "duo" -> IconMap.duo[name]; "fill" -> IconMap.fill[name]; else -> null }) ?: IconMap.byName[name] ?: return
    Image(painterResource(id), contentDescription = null, modifier = modifier.size(size), colorFilter = ColorFilter.tint(tint))
}

/** Plain text with the app's defaults. */
@Composable
fun Txt(
    text: String,
    style: TextStyle,
    color: Color = W.c.ink,
    modifier: Modifier = Modifier,
    maxLines: Int = Int.MAX_VALUE,
) = BasicText(text, modifier, style.css(color), maxLines = maxLines, overflow = TextOverflow.Ellipsis)

@Composable
fun Txt(text: AnnotatedString, style: TextStyle, color: Color = W.c.ink, modifier: Modifier = Modifier, maxLines: Int = Int.MAX_VALUE) =
    BasicText(text, modifier, style.css(color), maxLines = maxLines, overflow = TextOverflow.Ellipsis)

/**
 * CSS keeps half the line-height above and below every line; Compose trims it off the first and last line by
 * default, which made every row a few dp shorter than the web app's. Keep it, unless a style says otherwise.
 */
private val CssLeading = androidx.compose.ui.text.style.LineHeightStyle(
    androidx.compose.ui.text.style.LineHeightStyle.Alignment.Center, androidx.compose.ui.text.style.LineHeightStyle.Trim.None,
)
private fun TextStyle.css(color: Color): TextStyle = readable().copy(color = color, lineHeightStyle = lineHeightStyle ?: CssLeading)

/**
 * Readable sizes (Krishna, 12-13: text read as tiny), as on iOS: body and mono text under 18 grows by up to 1.5 sp,
 * less as it nears 18, so 13 becomes 14.5, 15 becomes 16.5, 16 becomes 17 and 18+ stays.
 */
fun readableSp(size: Float): Float = when {
    size < 10f -> size + 1f
    else -> size + (1.5f - (size - 15f).coerceAtLeast(0f) * 0.5f).coerceIn(0f, 1.5f)
}

private fun TextStyle.readable(): TextStyle {
    // Titles are 18 and up, so the size alone keeps them as they are (the system title face can be the body's).
    if (!fontSize.isSp) return this
    val from = fontSize.value
    val to = readableSp(from)
    if (to == from) return this
    val lh = if (lineHeight.isSp) (lineHeight.value * to / from).sp else lineHeight
    return copy(fontSize = to.sp, lineHeight = lh)
}

/** A big reading with its small unit: "41,520 km". */
@Composable
fun BigValue(value: String, unit: String?, size: Float, color: Color = W.c.ink, modifier: Modifier = Modifier, unitSize: Float = 13f, unitColor: Color = W.c.ink3) {
    val s = buildAnnotatedString {
        append(value)
        if (!unit.isNullOrEmpty()) {
            withStyle(SpanStyle(fontFamily = T.unit.fontFamily, fontSize = unitSize.sp, letterSpacing = T.unit.letterSpacing, color = unitColor, fontWeight = T.unit.fontWeight)) {
                append(" "); append(unit)
            }
        }
    }
    Txt(s, T.big(size), color, modifier, maxLines = 1)
}

/** App-wide corner scale: cards, tiles, buttons and sheets use 80 % of their old radius. */
const val CORNER = 0.8f

/** The web app's Paper card: card colour, hairline ring, faint glow. */
fun Modifier.paperCard(radius: Dp = 20.dp, color: Color, line: Color, dark: Boolean): Modifier {
    // Every card's corners are 20 % tighter than the number asked for (Krishna, 2026-12-12: too rounded).
    val shape = RoundedCornerShape(radius * CORNER)
    return this
        .then(if (dark) Modifier else Modifier.shadow(3.dp, shape, ambientColor = Color(0x403C2D14), spotColor = Color(0x203C2D14)))
        .clip(shape)
        .background(color)
        .border(1.dp, line, shape)
}

@Composable
fun Modifier.card(radius: Dp = 20.dp, color: Color = W.c.card, empty: Boolean = false): Modifier {
    if (empty) {
        // Empty states (Krishna, 12-13): no fill or shadow, a dashed outline.
        val line = W.c.inkA(0.18f)
        val r = radius * CORNER
        return this.drawBehind {
            val st = androidx.compose.ui.graphics.drawscope.Stroke(1.2.dp.toPx(), pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(5.dp.toPx(), 4.dp.toPx())))
            val inset = st.width / 2
            drawRoundRect(line, topLeft = androidx.compose.ui.geometry.Offset(inset, inset),
                size = androidx.compose.ui.geometry.Size(size.width - st.width, size.height - st.width),
                cornerRadius = androidx.compose.ui.geometry.CornerRadius(r.toPx()), style = st)
        }
    }
    // Widgets look (Krishna, 2026-12-13): a raised card on the page or sheet, no outline, and a soft low shadow in
    // light themes only. A card given its own colour (a tinted hero) keeps that fill.
    val c = W.c
    val shape = RoundedCornerShape(radius * CORNER)
    val fill = if (color != c.card) color else if (c.dark) c.card else c.raised
    return this
        .then(if (c.dark) Modifier else Modifier.shadow(12.dp, shape, ambientColor = Color(0x0A3C2814), spotColor = Color(0x103C2814))) // wide and faint (2026-12-13)
        .clip(shape).background(fill)
}

/** An empty state on its own: a dashed outline, a grey title and lighter text, centred. */
@Composable
fun EmptyCard(text: String, title: String? = null) {
    val c = W.c
    Column(Modifier.fillMaxWidth().card(20.dp, empty = true).padding(horizontal = 22.dp, vertical = 28.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        if (title != null) { Txt(title, T.rowTitle.copy(fontSize = 16.sp), c.ink3); Spacer(Modifier.height(4.dp)) }
        Txt(text, T.row.copy(textAlign = androidx.compose.ui.text.style.TextAlign.Center), c.ink3.copy(alpha = 0.8f))
    }
}

/** What a card sits on: the page, or the sheet when inside one. */
val LocalCardBase = androidx.compose.runtime.staticCompositionLocalOf<Color?> { null }

/** A card's fill: a step from what's behind it toward the card colour, so it nearly blends in. */
@Composable
fun cardFill(): Color = androidx.compose.ui.graphics.lerp(LocalCardBase.current ?: W.c.bg, W.c.card, 0.35f)

/** .li:active: list rows don't shrink, they tint (background: ink 3 %). */
@Composable
fun Modifier.rowPress(enabled: Boolean = true, label: String? = null, role: Role = Role.Button, onClick: () -> Unit): Modifier {
    val src = remember { MutableInteractionSource() }
    val pressed by src.collectIsPressedAsState()
    // The pressed row: a soft rounded tint with even gaps (Krishna, 12-19: it ran edge to edge, or hugged the text).
    // It sits 8 inside the card's edges: rows with their own 16 padding pull it in by 8; flush rows in an r35 rows card
    // (whose card holds the 16) push it out by 8. A little in from the top and bottom, clear of the dashed lines.
    val a by androidx.compose.animation.core.animateFloatAsState(if (pressed) 1f else 0f,
        androidx.compose.animation.core.tween(if (pressed) 50 else 200), label = "rowPress")
    val tint = W.c.inkA(0.05f)
    val out = LocalWRows.current
    return this
        .drawBehind {
            if (a > 0f) {
                val dx = (if (out) -8 else 8).dp.toPx(); val dy = 3.dp.toPx(); val r = 12.dp.toPx()
                drawRoundRect(tint.copy(alpha = tint.alpha * a), topLeft = androidx.compose.ui.geometry.Offset(dx, dy),
                    size = androidx.compose.ui.geometry.Size(size.width - 2 * dx, size.height - 2 * dy),
                    cornerRadius = androidx.compose.ui.geometry.CornerRadius(r, r))
            }
        }
        .clickable(src, indication = null, enabled = enabled, role = role, onClick = onClick)
        .then(if (label != null) Modifier.semantics { contentDescription = label } else Modifier)
}

/** Settings and Alerts draw their list icons larger: 44 dp tiles, radius 13, 24 dp glyphs. */
val LocalBigRowIcons = androidx.compose.runtime.staticCompositionLocalOf { false }
/** Inside an r35 rows card: rows lose their side padding and lines run the full width. */
val LocalWRows = androidx.compose.runtime.staticCompositionLocalOf { false }

/** Press feedback used everywhere instead of ripples: a slight shrink, like the web app's :active scale. */
@Composable
fun Modifier.pressable(enabled: Boolean = true, label: String? = null, role: Role = Role.Button, scale: Float = 0.975f, onClick: () -> Unit): Modifier {
    val src = remember { MutableInteractionSource() }
    val pressed by src.collectIsPressedAsState()
    // :active { transform: scale(…) } with transition .18s var(--spring)
    val k = androidx.compose.animation.core.animateFloatAsState(if (pressed) scale else 1f, androidx.compose.animation.core.tween(180, easing = app.waylink.ui.theme.Spring), label = "press")
    // The scale is read in the layer block, so a press only redraws the layer and never re-records its content.
    return this
        .graphicsLayer { val v = k.value; scaleX = v; scaleY = v }
        .clickable(src, indication = null, enabled = enabled, role = role, onClick = onClick)
        .then(if (label != null) Modifier.semantics { contentDescription = label } else Modifier)
}

enum class BtnKind { INK, LINE, ACCENT, GHOST, DANGER, SOFT }

/** .btn: 52 tall, 16 radius. Small (.btn.sm): 40 tall, 12 radius. Compact (.cc-act): 34 tall. */
@Composable
fun Btn(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    kind: BtnKind = BtnKind.INK,
    icon: String? = null,
    small: Boolean = false,
    compact: Boolean = false,
) {
    val c = W.c
    val (bg, fg) = when (kind) {
        BtnKind.INK -> c.ink to c.bg
        BtnKind.ACCENT -> c.accent to c.onAccent
        BtnKind.LINE -> c.raised to c.ink
        BtnKind.GHOST -> c.raised to c.ink
        BtnKind.DANGER -> c.tintRed to c.red
        // r35 secondary: a soft ink tint, no outline (Pumps nearby, View copy, Save GPX).
        BtnKind.SOFT -> c.inkA(if (c.dark) 0.10f else 0.06f) to c.ink
    }
    val shape = RoundedCornerShape(if (small) 10.dp else 13.dp)
    Row(
        modifier
            .height(if (compact) 34.dp else if (small) 40.dp else 52.dp)
            .then(if (kind == BtnKind.LINE) Modifier.border(1.dp, c.line, shape) else Modifier)
            // .btn.ghost: raised paper with --shadow-btn.
            .then(if (kind == BtnKind.GHOST) Modifier.shadow(4.dp, shape, ambientColor = Color(0x12281E0F), spotColor = Color(0x38281E0F)) else Modifier)
            .clip(shape)
            .background(bg)
            .pressable(onClick = onClick)
            .padding(horizontal = if (small) 14.dp else 20.dp),
        horizontalArrangement = Arrangement.spacedBy(if (compact) 6.dp else 9.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) Ic(icon, size = if (compact) 16.dp else 18.dp, tint = fg)
        Txt(text, if (compact) T.buttonSm.copy(fontSize = 14.sp) else if (small) T.buttonSm else T.button, fg, maxLines = 1)
    }
}

/** .circle: 42 round, raised, soft shadow. Used for back, SOS and sheet close. */
@Composable
fun CircleBtn(icon: String, label: String, onClick: () -> Unit, modifier: Modifier = Modifier, tint: Color = W.c.ink, size: Dp = 42.dp, flat: Boolean = false, iconSize: Dp? = null) {
    val c = W.c
    Box(
        modifier
            .size(size)
            // No shadow on the round buttons (Krishna, 12-13).
            .clip(CircleShape)
            .background(if (flat) c.inkA(0.07f) else c.raised)
            .pressable(label = label, scale = 0.92f, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { Ic(icon, size = iconSize ?: if (flat) 18.dp else 20.dp, tint = tint) }
}

/**
 * Section header: "Readings" on the left, an optional link or tag on the right.
 * Inset 16 on both sides so the title starts where the card's rounded corner ends, and 10 extra on top
 * so sections breathe on every page (Krishna, 2026-12-12).
 */
@Composable
fun SectionHead(title: String, modifier: Modifier = Modifier, help: (() -> Unit)? = null, right: @Composable RowScope.() -> Unit = {}) {
    Row(modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 14.dp), verticalAlignment = Alignment.CenterVertically) {
        Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
            Txt(title, T.section, W.c.ink, Modifier.weight(1f, fill = false), maxLines = 1)
            if (help != null) {
                Spacer(Modifier.width(4.dp))
                Box(Modifier.size(26.dp).clip(CircleShape).pressable(label = "About $title", onClick = help), contentAlignment = Alignment.Center) {
                    Ic("info", size = 15.dp, tint = W.c.ink4)
                }
            }
        }
        right()
    }
}

@Composable
fun LinkText(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, style: TextStyle = T.link, color: Color = W.c.ink2) =
    Txt(text, style, color, modifier.pressable(onClick = onClick).padding(vertical = 4.dp))

/** A status tone shared by service jobs, fuel and alerts. */
enum class Tone { OK, SOON, BAD, NEUTRAL }

/** .segs: a row of short bars. [tones] gives each bar's tone; null means empty. */
@Composable
fun Segs(tones: List<Tone?>, modifier: Modifier = Modifier, height: Dp = 4.dp, gap: Dp = 3.dp) {
    val c = W.c
    Row(modifier.fillMaxWidth().height(height), horizontalArrangement = Arrangement.spacedBy(gap)) {
        tones.forEach { t ->
            val m = Modifier.weight(1f).fillMaxSize().clip(RoundedCornerShape(2.dp))
            when (t) {
                Tone.BAD -> Box(m.drawBehind { drawRect(stripes(c.red, 6.dp.toPx())) })
                Tone.SOON -> Box(m.background(c.amber))
                Tone.OK -> Box(m.background(c.inkA(0.3f)))
                Tone.NEUTRAL -> Box(m.background(c.inkA(0.24f)))
                null -> Box(m.background(c.segOff))
            }
        }
    }
}

/** repeating-linear-gradient(135deg, red 0 3px, red/55% 3px 6px) */
fun stripes(red: Color, period: Float): Brush = Brush.linearGradient(
    0f to red, 0.5f to red, 0.5f to red.copy(alpha = 0.55f), 1f to red.copy(alpha = 0.55f),
    start = Offset(0f, 0f), end = Offset(period * 0.7071f, period * 0.7071f), tileMode = TileMode.Repeated,
)

/** The fuel gauge as six rising bars, like the cluster. */
@Composable
fun FuelBars(bars: Int?, low: Boolean, modifier: Modifier = Modifier, height: Dp = 22.dp) {
    val c = W.c
    Row(modifier.height(height), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
        for (i in 0 until 6) {
            val on = bars != null && i < bars
            Box(
                Modifier.width(7.dp).fillMaxHeight(0.45f + i * 0.11f).clip(RoundedCornerShape(2.dp))
                    .background(if (on) (if (low) c.red else c.ink) else c.segOff),
            )
        }
        Spacer(Modifier.width(6.dp))
        Txt(if (bars != null) "$bars/6" else "—", T.rowSub, c.ink3, Modifier.align(Alignment.CenterVertically))
    }
}

/** Parallelogram segments for service progress (the web .fgauge.sm). */
@Composable
fun ServiceGauge(fresh: Int, total: Int = 8, modifier: Modifier = Modifier, height: Dp = 4.dp, onColor: Color? = null, offColor: Color? = null) {
    val c = W.c
    val on = onColor ?: c.inkA(0.42f)
    Box(
        modifier.fillMaxWidth().height(height).drawBehind {
            val gap = 2.dp.toPx()
            val w = (size.width - gap * (total - 1)) / total
            for (i in 0 until total) {
                val x = i * (w + gap)
                val l = if (i == 0) 0f else w * 0.22f
                val r = if (i == total - 1) 0f else w * 0.22f
                val p = Path().apply {
                    moveTo(x + l, 0f); lineTo(x + w, 0f); lineTo(x + w - r, size.height); lineTo(x, size.height); close()
                }
                clipPath(p) { drawRect(if (i < fresh) on else offColor ?: c.segOff) }
            }
        },
    )
}

/** A small round status dot. */
@Composable
fun Dot(color: Color, modifier: Modifier = Modifier, size: Dp = 7.dp) = Box(modifier.size(size).clip(CircleShape).background(color))

/** A rounded tinted square holding an icon (.row-ic, .tile-ic, .cc-ic). */
@Composable
fun IconTile(icon: String, modifier: Modifier = Modifier, size: Dp = 38.dp, radius: Dp = 12.dp, iconSize: Dp = 19.dp, bg: Color = W.c.inkA(0.06f), tint: Color = W.c.ink2, content: @Composable BoxScope.() -> Unit = {}) {
    Box(modifier.size(size)) {
        Box(Modifier.fillMaxSize().clip(RoundedCornerShape(radius * CORNER)).background(bg), contentAlignment = Alignment.Center) { Ic(icon, size = iconSize, tint = tint) }
        content()
    }
}

fun shapeOf(radius: Dp): Shape = RoundedCornerShape(radius)

/**
 * A sideways swipe anywhere on this element, without taking the touch from taps or scrolling inside it:
 * [onSwipe] gets 1 for a swipe to the left (next) and -1 to the right (previous). Web: Alerts tabs and the tab bar.
 */
fun Modifier.swipeSides(minDx: Dp, ratio: Float = 1.3f, maxMs: Long = Long.MAX_VALUE, blockTaps: Boolean = false, onSwipe: (Int) -> Unit): Modifier = pointerInput(blockTaps) {
    awaitEachGesture {
        val down = awaitFirstDown(requireUnconsumed = false, pass = androidx.compose.ui.input.pointer.PointerEventPass.Initial)
        val t0 = down.uptimeMillis
        var last = down.position
        var lastT = t0
        while (true) {
            val ev = awaitPointerEvent(androidx.compose.ui.input.pointer.PointerEventPass.Initial)
            val ch = ev.changes.firstOrNull { it.id == down.id } ?: break
            last = ch.position; lastT = ch.uptimeMillis
            if (!ch.pressed) {
                // Tab bars: a finger that slid sideways past the touch slop was a swipe, never a tap, even a short one.
                // Eating the lift here stops the tab under it from firing (Krishna, 2026-12-12).
                val mx = kotlin.math.abs(last.x - down.position.x); val my = kotlin.math.abs(last.y - down.position.y)
                if (blockTaps && mx > viewConfiguration.touchSlop && mx >= my) ch.consume()
                break
            }
        }
        val dx = last.x - down.position.x; val dy = last.y - down.position.y
        if (kotlin.math.abs(dx) >= minDx.toPx() && kotlin.math.abs(dx) >= kotlin.math.abs(dy) * ratio && lastT - t0 <= maxMs) onSwipe(if (dx < 0) 1 else -1)
    }
}

/** Scrolls sideways only when the row is wider than its room: a row that fits never drags or stretches. */
@Composable
fun Modifier.fitScrollX(): Modifier { val s = androidx.compose.foundation.rememberScrollState(); return this.horizontalScroll(s, enabled = s.maxValue > 0) }

/** Scrolls only when the content is taller than its room: a page that fits never drags or stretches. */
@Composable
fun Modifier.fitScrollY(): Modifier { val s = androidx.compose.foundation.rememberScrollState(); return this.verticalScroll(s, enabled = s.maxValue > 0) }
