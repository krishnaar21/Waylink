package app.waylink.ui.today

import androidx.compose.ui.draw.shadow
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.gestures.draggable
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.nestedscroll.nestedScroll
import kotlinx.coroutines.launch
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import app.waylink.core.AppState
import app.waylink.core.Finder
import app.waylink.core.Found
import app.waylink.core.NavSource
import app.waylink.data.NavApps
import app.waylink.ui.components.Chip
import app.waylink.ui.components.CircleBtn
import app.waylink.ui.components.Hairline
import app.waylink.ui.components.Ic
import app.waylink.ui.components.ListCard
import app.waylink.ui.components.ListRow
import app.waylink.ui.components.Txt
import app.waylink.ui.components.pressable
import app.waylink.ui.theme.T
import app.waylink.ui.theme.W

@Composable
fun SearchCircle(onOpen: () -> Unit) {
    // The header's round search button, styled like the SOS one beside it.
    val c = W.c
    Box(
        Modifier.size(42.dp)
            .clip(androidx.compose.foundation.shape.CircleShape).background(c.raised)
            .pressable(label = "Search", scale = 0.92f, onClick = onOpen),
        contentAlignment = Alignment.Center,
    ) { Magnifier(c.ink) }
}

/** A round header button like Search, with a red dot when something is new (the Today bell). */
@Composable
fun HeadCircle(icon: String, label: String, pip: Boolean = false, onClick: () -> Unit) {
    val c = W.c
    Box {
        Box(
            Modifier.size(42.dp)
                .clip(androidx.compose.foundation.shape.CircleShape).background(c.raised)
                .pressable(label = label, scale = 0.92f, onClick = onClick),
            contentAlignment = Alignment.Center,
        ) { app.waylink.ui.components.Ic(icon, size = 20.dp, tint = c.ink) }
        if (pip) Box(
            Modifier.align(Alignment.TopEnd).offset(x = (-6).dp, y = 6.dp).size(11.dp).clip(androidx.compose.foundation.shape.CircleShape)
                .background(c.raised).padding(2.dp).clip(androidx.compose.foundation.shape.CircleShape).background(c.red),
        )
    }
}

@Composable
fun SearchLauncher(onOpen: () -> Unit) {
    val c = W.c
    val shape = RoundedCornerShape(16.dp)
    Row(
        Modifier.fillMaxWidth().height(48.dp).clip(shape).background(c.card).border(1.dp, c.line, shape)
            .pressable(label = "Search Waylink", scale = 0.985f, onClick = onOpen).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Magnifier(c.ink3)
        Spacer(Modifier.width(10.dp))
        Txt("Ask or search: service, fuel, papers…", T.input, c.ink4, maxLines = 1)
    }
}

@Composable
internal fun Magnifier(color: androidx.compose.ui.graphics.Color, box: androidx.compose.ui.unit.Dp = 18.dp, line: androidx.compose.ui.unit.Dp = 1.8.dp, glint: Boolean = false) {
    Canvas(Modifier.size(box)) {
        if (glint) {
            // The bar's round button (Krishna, 12-22): a rounder lens with a glint and a short, heavier handle.
            val r = size.minDimension * 0.31f; val cx = size.width * 0.44f; val cy = size.height * 0.44f; val w = line.toPx()
            drawCircle(color, r, Offset(cx, cy), style = Stroke(w))
            drawArc(color.copy(alpha = color.alpha * 0.6f), 200f, 55f, false, Offset(cx - r * 0.58f, cy - r * 0.58f), androidx.compose.ui.geometry.Size(r * 1.16f, r * 1.16f), style = Stroke(w * 0.8f, cap = StrokeCap.Round))
            val k = r / kotlin.math.sqrt(2f) + w * 0.5f
            drawLine(color, Offset(cx + k, cy + k), Offset(size.width * 0.86f, size.height * 0.86f), w * 1.3f, StrokeCap.Round)
            return@Canvas
        }
        val r = size.minDimension * 0.34f; val cx = size.width * 0.42f; val cy = size.height * 0.42f
        drawCircle(color, r, Offset(cx, cy), style = Stroke(line.toPx()))
        drawLine(color, Offset(cx + r * 0.72f, cy + r * 0.72f), Offset(size.width * 0.92f, size.height * 0.92f), line.toPx(), StrokeCap.Round)
    }
}

/**
 * Search as a page of its own. Empty, it offers questions to ask and settings worth a tap; typing shows
 * results grouped by kind, with a direct answer on top when the question has one; nothing found offers
 * words to try. The matching is [Finder], all on the phone. [go] takes the same keys as Quick Actions.
 */
@Composable
fun SearchPage(s: AppState, onClose: () -> Unit, go: (String) -> Unit) {
    val c = W.c
    val ctx = LocalContext.current
    val focus = LocalFocusManager.current
    val keyboard = LocalSoftwareKeyboardController.current
    val ask = remember { FocusRequester() }
    var q by rememberSaveable { mutableStateOf("") }
    var focused by remember { mutableStateOf(false) }
    val groups = remember(q, s) { Finder.search(s, q) }
    val shortcuts = remember(s.settings) { Finder.settingsShortcuts(s) }
    val close = { focus.clearFocus(); onClose() }
    val open = { h: Found ->
        focus.clearFocus()
        if (h.go.startsWith("place-go:")) {
            onClose()
            val p = s.places.firstOrNull { it.id == h.go.substringAfter(':') }
            val src = NavSource.of(s.settings.navSource).let { if (it.readsNotifications) it else NavSource.of("gmaps") }
            if (p != null) NavApps.go(ctx, src, p.address.ifBlank { p.name }, p.lat, p.lng)
        } else go(h.go)
    }
    LaunchedEffect(Unit) { runCatching { ask.requestFocus(); keyboard?.show() } }
    BackHandler { close() }
    // The last 3 searches, kept on the phone (Krishna, 12-22).
    val prefs = remember { ctx.getSharedPreferences("search", android.content.Context.MODE_PRIVATE) }
    var recent by remember { mutableStateOf(prefs.getString("recent", "")!!.split('\n').filter { it.isNotBlank() }.take(3)) }
    val keep = { text: String ->
        val t = text.trim()
        if (t.isNotEmpty()) {
            recent = (listOf(t) + recent.filter { !it.equals(t, ignoreCase = true) }).take(3)
            prefs.edit().putString("recent", recent.joinToString("\n")).apply()
        }
    }
    val forget = { text: String -> recent = recent - text; prefs.edit().putString("recent", recent.joinToString("\n")).apply() }
    // A long swipe down closes search (Krishna, 12-22); short ones spring back. Only from the top of the list.
    val density = androidx.compose.ui.platform.LocalDensity.current
    val far = with(density) { 110.dp.toPx() }
    val pull = remember { androidx.compose.animation.core.Animatable(0f) }
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val scroll = rememberScrollState()
    val drag = remember {
        object : androidx.compose.ui.input.nestedscroll.NestedScrollConnection {
            override fun onPreScroll(available: Offset, source: androidx.compose.ui.input.nestedscroll.NestedScrollSource): Offset {
                if (pull.value > 0f && available.y < 0f) { val used = maxOf(available.y, -pull.value / 0.6f); scope.launch { pull.snapTo(pull.value + used * 0.6f) }; return Offset(0f, used) }
                return Offset.Zero
            }
            override fun onPostScroll(consumed: Offset, available: Offset, source: androidx.compose.ui.input.nestedscroll.NestedScrollSource): Offset {
                if (available.y > 0f && source == androidx.compose.ui.input.nestedscroll.NestedScrollSource.UserInput) {
                    if (pull.value == 0f) focus.clearFocus()
                    scope.launch { pull.snapTo(pull.value + available.y * 0.6f) }; return Offset(0f, available.y)
                }
                return Offset.Zero
            }
            override suspend fun onPreFling(available: androidx.compose.ui.unit.Velocity): androidx.compose.ui.unit.Velocity {
                if (pull.value <= 0f) return androidx.compose.ui.unit.Velocity.Zero
                if (pull.value > far || (pull.value > far / 3 && available.y > 2400f)) close() else pull.animateTo(0f, androidx.compose.animation.core.spring(stiffness = 500f))
                return available
            }
        }
    }
    val shape = RoundedCornerShape(16.dp)
    Column(
        Modifier.fillMaxSize().graphicsLayer { translationY = pull.value }.background(c.bg)
            .nestedScroll(drag).statusBarsPadding().navigationBarsPadding().imePadding(),
    ) {
        // A handle says the page swipes down to close; it drags too.
        Box(
            Modifier.fillMaxWidth().height(17.dp).draggable(
                androidx.compose.foundation.gestures.rememberDraggableState { d -> scope.launch { pull.snapTo(maxOf(0f, pull.value + d * 0.6f)) } },
                androidx.compose.foundation.gestures.Orientation.Vertical,
                onDragStarted = { focus.clearFocus() },
                onDragStopped = { v -> if (pull.value > far || (pull.value > far / 3 && v > 2400f)) close() else pull.animateTo(0f) },
            ),
            contentAlignment = Alignment.BottomCenter,
        ) { Box(Modifier.padding(bottom = 4.dp).size(38.dp, 5.dp).clip(CircleShape).background(c.inkA(0.18f))) }
        Column(Modifier.fillMaxWidth().weight(1f).verticalScroll(scroll).padding(horizontal = 16.dp).padding(bottom = 16.dp)) {
            when {
                q.isBlank() -> {
                    if (recent.isNotEmpty()) {
                        Spacer(Modifier.height(12.dp))
                        ListCard(title = "Recent") {
                            recent.forEachIndexed { i, r ->
                                if (i > 0) Hairline(66.dp)
                                ListRow(r, icon = "clock", chevron = false, onClick = { q = r }, trailing = {
                                    Box(Modifier.size(36.dp).clip(CircleShape).pressable(label = "Remove $r", scale = 0.9f) { forget(r) }, contentAlignment = Alignment.Center) {
                                        Ic("x", size = 15.dp, tint = c.ink4)
                                    }
                                })
                            }
                        }
                        Spacer(Modifier.height(8.dp))
                    }
                    Spacer(Modifier.height(12.dp))
                    ListCard(title = "Try asking") {
                        Finder.SUGGESTIONS.forEachIndexed { i, (text, icon) ->
                            if (i > 0) Hairline(66.dp)
                            ListRow(text, icon = icon, chevron = false, onClick = { q = text })
                        }
                    }
                    Spacer(Modifier.height(20.dp))
                    ListCard(title = "Settings") {
                        shortcuts.forEachIndexed { i, h ->
                            if (i > 0) Hairline(66.dp)
                            ListRow(h.title, h.sub, icon = h.icon, onClick = { open(h) })
                        }
                    }
                }
                groups.isEmpty() -> {
                    Spacer(Modifier.height(12.dp))
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(20.dp)).background(c.card).padding(16.dp)) {
                        Txt("No results for “${q.trim()}”", T.rowTitle, c.ink)
                        Txt("Try a simpler word:", T.rowSub, c.ink3, Modifier.padding(top = 4.dp))
                        Row(Modifier.padding(top = 12.dp).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Finder.TRY.forEach { w -> Chip(w, { q = w }) }
                        }
                    }
                }
                else -> groups.forEachIndexed { gi, g ->
                    Spacer(Modifier.height(if (gi == 0) 12.dp else 20.dp))
                    ListCard(title = g.name) {
                        g.hits.forEachIndexed { i, h ->
                            if (i > 0) Hairline(66.dp)
                            ListRow(h.title, h.sub, icon = h.icon, onClick = { keep(q); open(h) })
                        }
                    }
                }
            }
        }
        // The field sits at the foot, just above the keyboard, where the thumb is (Krishna, 12-22).
        Box(Modifier.fillMaxWidth().height(1.dp).background(c.line.copy(alpha = c.line.alpha * 0.6f)))
        Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            BasicTextField(
                q, { q = it.take(80) }, singleLine = true,
                textStyle = T.input.copy(color = c.ink), cursorBrush = SolidColor(c.accent),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = {
                    keep(q)
                    val first = groups.firstOrNull()?.hits?.firstOrNull()
                    if (first != null) open(first) else focus.clearFocus()
                }),
                modifier = Modifier.weight(1f).height(48.dp).focusRequester(ask).onFocusChanged { focused = it.isFocused }.semantics { contentDescription = "Search Waylink" },
                decorationBox = { inner ->
                    Row(
                        Modifier.fillMaxWidth().height(48.dp).clip(shape).background(c.card)
                            .border(if (focused) 1.5.dp else 1.dp, if (focused) c.ink.copy(alpha = 0.5f) else c.line, shape).padding(start = 14.dp, end = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Magnifier(c.ink3)
                        Spacer(Modifier.width(10.dp))
                        Box(Modifier.weight(1f)) {
                            if (q.isEmpty()) Txt("Ask or search", T.input, c.ink4, maxLines = 1)
                            inner()
                        }
                        if (q.isNotEmpty()) Box(Modifier.size(32.dp).clip(CircleShape).pressable(label = "Clear search", scale = 0.9f) { q = ""; ask.requestFocus() }, contentAlignment = Alignment.Center) {
                            Ic("x", size = 16.dp, tint = c.ink3)
                        }
                    }
                },
            )
            Spacer(Modifier.width(6.dp))
            // A plain word instead of the round x (Krishna, 12-22: the circle looked odd).
            Box(Modifier.height(48.dp).clip(RoundedCornerShape(10.dp)).pressable(label = "Close search", scale = 0.94f, onClick = close).padding(horizontal = 8.dp), contentAlignment = Alignment.Center) {
                Txt("Cancel", T.body.copy(fontWeight = androidx.compose.ui.text.font.FontWeight(560)), c.ink, maxLines = 1)
            }
        }
    }
}
