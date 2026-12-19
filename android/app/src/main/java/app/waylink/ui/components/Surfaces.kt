package app.waylink.ui.components

import androidx.compose.ui.semantics.heading
import android.graphics.Bitmap
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import app.waylink.R
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W
import kotlin.math.roundToInt

/**
 * Paper grain over the whole app, like the web app's body::after overlay: a 160 px noise tile,
 * as is on Paper, inverted at 45% on Paper dark.
 */
@Composable
fun Modifier.grain(): Modifier {
    val c = W.c
    val density = LocalDensity.current
    val src = grainBitmap()
    val tile = remember(src, density) {
        val px = with(density) { 160.dp.roundToPx() }
        Bitmap.createScaledBitmap(src.asAndroidBitmap(), px, px, true).asImageBitmap()
    }
    val brush = remember(tile) { ShaderBrush(ImageShader(tile, TileMode.Repeated, TileMode.Repeated)) }
    val invert = remember {
        ColorFilter.colorMatrix(ColorMatrix(floatArrayOf(-1f, 0f, 0f, 0f, 255f, 0f, -1f, 0f, 0f, 255f, 0f, 0f, -1f, 0f, 255f, 0f, 0f, 0f, 1f, 0f)))
    }
    return drawWithContent {
        drawContent()
        if (c.dark) drawRect(brush, alpha = 0.45f, colorFilter = invert) else drawRect(brush)
    }
}

@Composable
private fun grainBitmap() = androidx.compose.ui.graphics.ImageBitmap.imageResource(R.drawable.grain)

/**
 * A bottom sheet in the web app's style: scrim, 28 dp top corners, grab handle, title row with a round close.
 * Drag the handle or title down, tap the scrim, or press back to close.
 */
@Composable
fun Sheet(
    visible: Boolean,
    onClose: () -> Unit,
    title: String,
    sub: String? = null,
    onBack: (() -> Unit)? = null,
    /** Which sheet is on top, and its floor: a list sheet grows up as results come in but never drops back while it's
     *  open, so it doesn't jump (Krishna, 12-19). */
    key: String = "",
    minHeight: androidx.compose.ui.unit.Dp = androidx.compose.ui.unit.Dp.Unspecified,
    content: @Composable ColumnScope.() -> Unit,
) {
    val c = W.c
    AnimatedVisibility(visible, enter = fadeIn(tween(300)), exit = fadeOut(tween(250))) {
        Box(
            Modifier.fillMaxSize().background(c.backdrop)
                .clickable(remember { MutableInteractionSource() }, indication = null, onClick = onClose)
                .semantics { contentDescription = "Close" },
        )
    }
    if (visible) BackHandler(onBack = onBack ?: onClose)
    Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.statusBars).imePadding(), contentAlignment = Alignment.BottomCenter) {
        AnimatedVisibility(
            visible,
            // sheetUp .5s var(--spring); sheetDown .3s cubic-bezier(.4,0,1,1)
            enter = slideInVertically(tween(500, easing = app.waylink.ui.theme.Spring)) { it },
            exit = slideOutVertically(tween(300, easing = app.waylink.ui.theme.EaseIn)) { it },
        ) {
            var drag by remember { mutableFloatStateOf(0f) }
            val dragState = rememberDraggableState { d -> drag = (drag + d).coerceAtLeast(0f) }
            val density = LocalDensity.current
            Column(
                Modifier
                    .offset { IntOffset(0, drag.roundToInt()) }
                    .fillMaxWidth()
                    .heightIn(max = 760.dp)
                    .shadow(24.dp, RoundedCornerShape(topStart = 22.dp, topEnd = 22.dp), ambientColor = Color(0x59000000), spotColor = Color(0x59000000))
                    .clip(RoundedCornerShape(topStart = 22.dp, topEnd = 22.dp))
                    .background(if (c.dark) c.sheet else c.bg)
                    .clickable(remember { MutableInteractionSource() }, indication = null) {}
                    .windowInsetsPadding(WindowInsets.navigationBars)
                    .padding(bottom = 8.dp),
            ) { androidx.compose.runtime.CompositionLocalProvider(LocalCardBase provides (if (c.dark) c.sheet else c.bg)) {
                // The grab handle, title and sub stay put as one header block; only the content scrolls under it.
                // Drag the header down to close. A hairline appears under it once the content has scrolled.
                val scroll = rememberScrollState()
                Column(
                    Modifier.fillMaxWidth().draggable(
                        dragState, Orientation.Vertical,
                        onDragStopped = { if (drag > with(density) { 120.dp.toPx() }) onClose(); drag = 0f },
                    ),
                ) {
                    Box(Modifier.fillMaxWidth().padding(top = 10.dp, bottom = 12.dp), contentAlignment = Alignment.Center) { // more room under the handle (Krishna, 12-13)
                        Box(Modifier.width(36.dp).height(5.dp).clip(RoundedCornerShape(3.dp)).background(c.segOff))
                    }
                    // Title starts where card content starts (24 sheet inset + 16 inside the card corner), Krishna 2026-12-12.
                    // .sheet-head: min 42 tall, padding 2 16 8 24 (16 with a back button), 10 apart; title 24/1.1; sub 15 ink-3 right under it
                    Row(
                        // One header row edge to edge with the cards (Krishna, 12-13, round 2), a smaller gap under it.
                        Modifier.fillMaxWidth().padding(start = 22.dp, end = 22.dp, bottom = 6.dp).heightIn(min = 42.dp), // round buttons on the card edges (Krishna, 12-13)
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        if (onBack != null) {
                            CircleBtn("back", "Back", onBack, size = 40.dp, flat = true, iconSize = 20.dp)
                            Spacer(Modifier.width(12.dp))
                        }
                        // Without a back button the title starts where card content starts (22 + 16).
                        Column(Modifier.weight(1f).padding(start = if (onBack == null) 16.dp else 0.dp).semantics(mergeDescendants = true) { heading() }) {
                            Txt(title, T.sheetTitle.copy(lineHeight = 26.4.sp), c.ink, maxLines = 2)
                            if (sub != null) Txt(sub, T.subtitle.copy(fontSize = 14.sp, lineHeight = 19.sp), c.ink3, Modifier.padding(top = 2.dp), maxLines = 2)
                        }
                        Spacer(Modifier.width(12.dp))
                        CircleBtn("x", "Close", onClose, size = 40.dp, flat = true, iconSize = 20.dp)
                    }
                    Box(Modifier.fillMaxWidth().height(1.dp).background(if (scroll.value > 0) c.line else Color.Transparent))
                }
                var floor by remember(key) { mutableFloatStateOf(0f) }
                val list = minHeight != androidx.compose.ui.unit.Dp.Unspecified
                val minH = if (list) maxOf(minHeight, with(density) { floor.toDp() }) else 0.dp
                Column(
                    Modifier.weight(1f, fill = false).heightIn(min = minH)
                        .then(if (list) Modifier.onSizeChanged { if (it.height > floor) floor = it.height.toFloat() } else Modifier)
                        .verticalScroll(scroll, enabled = scroll.maxValue > 0).padding(start = 22.dp, end = 22.dp, bottom = 8.dp),
                    content = content,
                )
            } }
        }
    }
}

/** The one Waylink bike picture, or the rider's own photo or sticker. Sits on --bg with a soft ground shadow. */
@Composable
fun BikeArt(modifier: Modifier, radius: androidx.compose.ui.unit.Dp, colour: String? = null, photo: String? = null, bare: Boolean = false) {
    val c = W.c
    // No page-colour box behind the bike on the Today and Bike cards (2026-12-13).
    val back = if (bare) Color.Transparent else c.bg
    // A rider's own photo wins over the drawing (web vehicleArt).
    val pic = rememberPhoto(photo)
    if (pic != null) {
        // A sticker shows whole, border and shadow included; a plain photo fills the frame.
        if (app.waylink.data.StickerMaker.isSticker(photo))
            Image(pic, null, modifier.clip(RoundedCornerShape(radius)).background(back).padding(4.dp), contentScale = ContentScale.Fit)
        else Image(pic, null, modifier.clip(RoundedCornerShape(radius)).background(back), contentScale = ContentScale.Crop)
        return
    }
    // The bike's body (tank and tail) takes the vehicle's colour: a shading layer tinted by it, then the highlights.
    val paint = colour?.let { runCatching { Color(android.graphics.Color.parseColor(it)) }.getOrNull() }
    val tint by androidx.compose.animation.animateColorAsState(paint ?: Color(0xFFB3261E), androidx.compose.animation.core.tween(250), label = "paint")
    Box(modifier.clip(RoundedCornerShape(radius)).background(back), contentAlignment = Alignment.Center) {
        Box(
            Modifier.fillMaxWidth(0.64f).height(6.dp).align(Alignment.BottomCenter).offset(y = (-8).dp)
                .background(
                    androidx.compose.ui.graphics.Brush.radialGradient(listOf(Color.Black.copy(alpha = if (c.dark) 0.35f else 0.22f), Color.Transparent)),
                    RoundedCornerShape(50),
                ),
        )
        val m = Modifier.fillMaxSize().padding(start = 6.dp, end = 6.dp, top = 8.dp, bottom = 10.dp)
        Image(painterResource(R.drawable.rider_street), null, m, contentScale = ContentScale.Fit, alignment = Alignment.BottomCenter)
        if (paint != null) {
            Image(painterResource(R.drawable.rider_paint), null, m, contentScale = ContentScale.Fit, alignment = Alignment.BottomCenter,
                colorFilter = androidx.compose.ui.graphics.ColorFilter.tint(tint, androidx.compose.ui.graphics.BlendMode.Modulate))
            Image(painterResource(R.drawable.rider_paint_hi), null, m, contentScale = ContentScale.Fit, alignment = Alignment.BottomCenter)
        }
    }
}

private val AVATARS = listOf(
    R.drawable.avatar_a1, R.drawable.avatar_a2, R.drawable.avatar_a3, R.drawable.avatar_a4, R.drawable.avatar_a5, R.drawable.avatar_a6,
    R.drawable.avatar_a7, R.drawable.avatar_a8, R.drawable.avatar_a9, R.drawable.avatar_a10, R.drawable.avatar_a11,
)

/** a1..a11 → drawable. */
fun avatarRes(key: String): Int = AVATARS[((key.removePrefix("a").toIntOrNull() ?: 1) - 1).coerceIn(0, AVATARS.lastIndex)]

@Composable
fun Avatar(key: String, modifier: Modifier = Modifier, size: androidx.compose.ui.unit.Dp = 52.dp, photo: String? = null) {
    val pic = rememberPhoto(photo)
    Box(modifier.size(size).clip(CircleShape).background(Color.White)) {
        if (pic != null) Image(pic, null, Modifier.fillMaxSize(), contentScale = androidx.compose.ui.layout.ContentScale.Crop)
        else Image(painterResource(avatarRes(key)), null, Modifier.fillMaxSize())
    }
}

/** The rider's photo from app storage, decoded once per path; null when there's none or it can't be read. */
@Composable
fun rememberPhoto(path: String?): androidx.compose.ui.graphics.ImageBitmap? = androidx.compose.runtime.remember(path) {
    path?.let { runCatching { android.graphics.BitmapFactory.decodeFile(it)?.asImageBitmap() }.getOrNull() }
}

@Composable
fun Gap(h: Int) = Spacer(Modifier.height(h.dp))

@Composable
fun Stack(modifier: Modifier = Modifier, gap: Int = 0, content: @Composable ColumnScope.() -> Unit) =
    Column(modifier, verticalArrangement = Arrangement.spacedBy(gap.dp), content = content)
